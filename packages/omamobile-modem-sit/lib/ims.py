# SPDX-License-Identifier: MIT
"""Minimal cellular IMS registration using an already owned IMS bearer.

Wire fields follow the stock IMS stack's registration adaptor, hidden-menu
builder and ADD_PDN_INFO request. No host SIM authentication or APDUs: the
modem's own IMS stack registers. This announces ordinary voice/SMS
capability; it does not originate a call.
"""
import re
import json
import struct
import time

from data_call import (active_addresses, entries, ims_capable, modem_owned_ids, paths,
                       private_write, summary, usable_pcscf)
from paths import RUN

REGISTRATION = RUN / 'ims-registration.json'

# IND_AIMS_REGISTRATION's state byte and status code, as the stock IMS
# service names them (RilIndRegistration.RegState, RegistrationReason's CP
# reason). Status 5 is a permanent failure: stock tears the IMS PDN down
# after it (isNeedPdnDeactivationReason) and doesn't retry on that PDN.
REG_STATES = {1: 'VoLTE not registered', 2: 'VoLTE registered', 3: 'VoLTE limited',
              4: 'E911 not registered', 5: 'E911 registered', 6: 'RCS not registered',
              7: 'RCS registered', 8: 'E911 pseudo-registered'}
REG_STATUS = {0: 'success', 1: 'feature mismatch', 2: 'network-triggered deregistration',
              3: 'no response from the network', 4: 'internal deregistration',
              5: 'registration failed', 6: 'failed with 500', 7: 'failed with 403',
              8: 'failed, CP retrying', 9: 'limited registration', 10: 'failed, retry after cell change',
              11: 'PLMN barred', 12: 'fresh registration starting', 13: 'deregistration failed, call ongoing',
              14: 'failed, start timer', 15: 'failed, retry after Wi-Fi reassociation',
              16: 'failed, retry after RAT change', 18: 'failed, silent retry for a call',
              254: 'no valid SIM', 255: 'unspecified', 512: 'retry after PLMN change'}


def record_registration(packet):
    if len(packet) < 20:
        raise ValueError('short IMS registration indication')
    state, features, mask, status, uri_len, reason_len = struct.unpack_from('<BBIHHH', packet, 8)
    if uri_len > 1000 or reason_len > 256 or len(packet) < 20 + uri_len + reason_len:
        raise ValueError('truncated IMS registration indication')
    # The reason is the IMS stack's own words (a SIP or stack failure); the
    # URI before it is the subscriber's identity and is never logged.
    reason = packet[20 + uri_len:20 + uri_len + reason_len].decode('ascii', 'replace').strip('\0 ')
    reason = re.sub(r'\d{7,}', '<n>', re.sub(r'(sip|tel):\S+', '<uri>', reason))
    print(f'IMS registration indication: state {state} ({REG_STATES.get(state, "unknown")}), '
          f'features {features}, status {status} ({REG_STATUS.get(status, "unknown")})'
          + (f', reason "{reason}"' if reason else ''), flush=True)
    if REGISTRATION.exists():
        private_write(REGISTRATION, json.dumps({'state': state, 'features': features,
                      'feature_mask': mask, 'status': status}).encode())
    return state, features, mask, status


def require_sms_registration():
    registration = json.loads(REGISTRATION.read_text())
    if registration.get('state') != 2 or not registration.get('features', 0) & 2:
        raise RuntimeError('ordinary IMS SMS registration has not been observed')


def hidden_menu():
    # One complete segment. Keep CP's existing carrier/audio defaults;
    # video/RCS and device identifiers are not part of this configuration.
    items = b''.join(struct.pack('<HI', tag, 30) for tag in (523, 527, 529, 531, 533))
    for tag, value in ((772, 'Google'), (773, 'Pixel 7 Pro'),
                       (775, 'Omarchy Mobile'), (776, 'Linux'),
                       (519, 'Google Pixel 7 Pro / Omarchy Mobile')):
        items += struct.pack('<H', tag) + value.encode('ascii') + b'##'
    return struct.pack('<BH', 0, len(items)) + items


def oma_dm_menu():
    """Stock's OMA-DM hidden menu (RegistrationAdaptor.sendHiddenMenuOmaDm),
    sent once before the first ADD_PDN_INFO after the SIM loads, on every
    carrier: tag 777 (is-OMA-DM-update) = 1, then the provisioned SVCCFG
    values (tags 778-788). With nothing provisioned the integers are -1 and
    skipped, and the domain's default "IMS" is skipped too; stock's empty
    AMR mode sets (tags 782, 783) are left out here, so the CP keeps its own."""
    items = struct.pack('<HI', 777, 1)
    return struct.pack('<BH', 0, len(items)) + items


def _bearer_addresses(response, cid):
    """The active addresses ADD_PDN_INFO can use, ignoring unused PDP fields."""
    if len(response) < 132:
        raise ValueError('short IMS bearer response')
    addresses = active_addresses(response)
    if response[2] != cid or not any(addresses):
        raise ValueError('active IMS bearer with an address required')
    return addresses


def add_pdn_payload(response, *, pcscf_required=True, fallback=(), cid=2):
    """cid: the bearer's CID, 2 for sitd's own IMS bearer, else the CID of the
    modem-owned attach bearer it announces."""
    addresses = _bearer_addresses(response, cid)
    v4_addr, v6_addr = addresses
    # Stock's ApnEntity.getIpType: IPv4 (1) and IPv6 (2) bits for the
    # addresses the bearer has, so an IPv4v6 bearer can announce both.
    ip_type = (1 if v4_addr else 0) | (2 if v6_addr else 0)
    # Include proxies from the extension, announcing up to three per family
    # as before (stock allows eight).
    pcscf4, pcscf6 = (lst[:3] for lst in usable_pcscf(response, addresses))
    # None in the PCO: the ISIM's EF_PCSCF (IPv6, resolved), as stock's
    # addPcscfFromSim. Only used when the PCO has none.
    if not pcscf4 and not pcscf6 and ip_type & 2:
        pcscf6 = [bytes(a) for a in dict.fromkeys(fallback) if len(a) == 16 and any(a)][:3]
    # Stock never sends ADD_PDN for IMS without a P-CSCF: ApnEntity's
    # handleNetworkAvailable stops the registration ("stop registration for
    # invalid pcscf", NO_PCSCF) whatever BLOCK_PDN_BY_INVALID_PCSCF says (that
    # key only decides whether the PDN is also blocked). Sent with an empty
    # list (pcscf_required = no), cheetah's CP answered at once with state 1,
    # status 5 (2026-11-02). Kept as an explicit opt-in for experiments.
    if not pcscf4 and not pcscf6 and pcscf_required:
        raise ValueError('missing P-CSCF')
    # PDN category IMS=2, then the IP type and the bearer's own addresses.
    body = bytes([2, ip_type]) + (v4_addr or bytes(4)) + (v6_addr or bytes(16))
    # hdInternet=17, operator automatic=0, normal registration=0, new PDN=1,
    # no auto-configuration; voice|SMS|mobile offering=35.
    body += struct.pack('<6BH3B', 17, 0, 0, 1, 0, 0, 35, 0, 0, 1)
    body += bytes(6) + bytes([len(pcscf4)]) + b''.join(pcscf4)
    body += bytes([len(pcscf6)]) + b''.join(pcscf6)
    # Primary then secondary DNS, each IPv4 then IPv6 (base item: IPv4 at
    # 0x1a and 0x2e, IPv6 at 0x1e and 0x32), only for the families in use.
    for v4_at, v6_at in ((0x1a, 0x1e), (0x2e, 0x32)):
        body += bytes(response[v4_at:v4_at + 4]) if ip_type & 1 else bytes(4)
        body += bytes(response[v6_at:v6_at + 16]) if ip_type & 2 else bytes(16)
    # Wi-Fi-only location fields and emergency timer stay zero on cellular.
    body += bytes(23 + 4 + 10 + 4 + 2 + 4 + 1 + 32)
    # The stock encoder always appends a fixed 500-byte extension buffer.
    body += struct.pack('<H', 12) + struct.pack('<HHQ', 1, 8, 0) + bytes(488)
    return body


def start_stack(client):
    # Stock stack control: physical slot 0 -> stack 1, SIM ready -> 1.
    client.request(0x0d39, b'\x01\x01', timeout=30)


def attach_bearer_item(client, found):
    """The modem-owned attach bearer found by start-up, checked against the
    data-call list right before ADD_PDN_INFO. Reuse an indication's P-CSCF
    only if the same active addresses are still listed and the list lacks
    a usable proxy. Nothing about the bearer is claimed."""
    if not ims_capable(found):
        raise RuntimeError('invalid modem-owned IMS attach bearer')
    cid = found[2]
    if cid not in modem_owned_ids():
        raise RuntimeError('the attach bearer is not recorded as modem-owned')
    item = next((i for i in entries(client.request(0x0602)) if i[2] == cid), None)
    if item is None or active_addresses(item) != active_addresses(found):
        raise RuntimeError('the modem-owned attach bearer is no longer listed as found')
    return item if ims_capable(item) else found


def register(client, *, pcscf_required=True, pcscf_fallback=None, attach=None, on_bearer=None):
    """pcscf_fallback(bearer response) -> IPv6 P-CSCF addresses, called only
    for sitd's IPv6-capable bearer when neither setup nor the current list
    has a usable P-CSCF (isim.ipv6_pcscf).

    attach: the data-call item of the modem-owned attach bearer
    (bringup.find_attach_bearer), announced instead of sitd's own CID 2, as
    stock's IMS service announced the attach bearer the carrier profile
    brought up. It is checked against the data-call list first.

    on_bearer(cid, addresses) tracks exactly the bearer sent to ADD_PDN_INFO."""
    if attach is not None:
        response = attach_bearer_item(client, attach)
        cid = response[2]
        need_fallback = False  # An attach candidate already has a usable P-CSCF.
        print('IMS on the modem-owned attach bearer CID', cid, flush=True)
    else:
        state_path, response_path = paths(2)
        owned = json.loads(state_path.read_text())
        if owned.get('cid') != 2 or not 0 <= owned.get('session', -1) <= 15:
            raise RuntimeError('IMS bearer ownership missing')
        item = next((i for i in entries(client.request(0x0602)) if i[2] == 2), None)
        if item is None:
            raise RuntimeError('IMS bearer no longer listed')
        response, cid = response_path.read_bytes(), 2
        # A CID can be reused. Check both active addresses even if setup
        # supplied the P-CSCF. Two empty IPv6 slots say nothing about IPv4.
        addresses = _bearer_addresses(response, cid)
        if _bearer_addresses(item, cid) != addresses:
            raise RuntimeError('IMS bearer addresses changed since setup')
        proxies = usable_pcscf(response, addresses)
        if not any(proxies):
            # Setup can omit the PCO for an existing PDN. Stock also looks
            # for the P-CSCF in the data-call list.
            print('IMS bearer in the data-call list:', summary(item), flush=True)
            proxies = usable_pcscf(item, addresses)
            if any(proxies):
                response = item
        need_fallback = bool(addresses[1]) and not any(proxies)
    fallback = ()
    if pcscf_fallback is not None and need_fallback:
        print('IMS bearer has no usable P-CSCF; reading the ISIM\'s EF_PCSCF', flush=True)
        try:
            fallback = pcscf_fallback(response)
        except (RuntimeError, TimeoutError, ValueError) as error:
            # ModemError is a RuntimeError: a card that refuses the read.
            print('P-CSCF from ISIM unavailable:', type(error).__name__, error, flush=True)
    body = add_pdn_payload(response, pcscf_required=pcscf_required, fallback=fallback, cid=cid)
    if REGISTRATION.exists():
        raise RuntimeError('IMS registration already attempted; inspect before retry')
    client.request(0x0d07, hidden_menu(), timeout=30)
    time.sleep(0.05)
    # Stock: the OMA-DM menu right before the first ADD_PDN after SIM load.
    client.request(0x0d07, oma_dm_menu(), timeout=30)
    private_write(REGISTRATION, b'{"outcome":"pending or unknown"}')
    if on_bearer is not None:
        on_bearer(cid, active_addresses(response))
    client.request(0x0d08, body, timeout=30)
    private_write(REGISTRATION, b'{"outcome":"ADD_PDN accepted; awaiting registration"}')
    print('IMS PDN information accepted; awaiting registration indication', flush=True)


def unregister(client):
    if not REGISTRATION.exists():
        raise RuntimeError('no owned IMS registration attempt')
    # Stock DelPdnInfo: cellular transport=1, IMS category=2, reason=0.
    client.request(0x0d38, bytes([1, 2, 0]), timeout=30)
    REGISTRATION.unlink()
    print('IMS PDN notification removed; bearer remains owned', flush=True)
