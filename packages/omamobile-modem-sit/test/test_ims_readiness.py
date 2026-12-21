# SPDX-License-Identifier: MIT
"""Synthetic registration and bearer events. No call, message or modem transport."""
import env  # isolate all paths before importing the service
import ipaddress
import json
from pathlib import Path
import struct
import tempfile
import unittest
from unittest.mock import Mock, patch

import data_call
import ims
import paths
import service


def listing(*items):
    return bytes([len(items)]) + b''.join(items)


def bearer(cid, active=2, status=0, *, pdp=2, v4=None, v6=None):
    item = bytearray(132)
    struct.pack_into('<HBBB', item, 0, status, cid, active, pdp)
    if v4 is not None:
        item[5:9] = ipaddress.ip_address(f'192.0.2.{v4}').packed
    if v6 is not None:
        item[9:25] = ipaddress.ip_address(f'2001:db8::{v6}').packed
    return bytes(item)


class ServiceCase(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.root = Path(tmp.name)
        self.marker = self.root / 'ims-registration.json'
        for mod, name, value in ((paths, 'RUN', self.root), (service, 'REGISTRATION', self.marker),
                                 (ims, 'REGISTRATION', self.marker), (data_call, 'STATE', self.root / 'data.json'),
                                 (data_call, 'RESPONSE', self.root / 'data.bin'),
                                 (data_call, 'MODEM_OWNED', self.root / 'modem-owned.json'),
                                 (service, 'EMERGENCY', ()), (service, 'EMERGENCY_NO_SIM', ())):
            p = patch.object(mod, name, value)
            p.start()
            self.addCleanup(p.stop)
        self.db = service.database(':memory:')
        self.addCleanup(self.db.close)
        commands = patch.object(service.subprocess, 'run', side_effect=AssertionError('external command'))
        commands.start()
        self.addCleanup(commands.stop)
        self.client = Mock(spec=[])
        self.svc = service.Service(self.client, self.db)
        self.svc.current_stage = 'running'
        self.svc.radio = 'on'
        self.svc.ims_state = 'registered'
        self.svc.ims_cid = 2
        self.marker.write_text('{"outcome":"pending"}')
        self.report()

    def event(self, ident, body):
        with patch('builtins.print'):
            self.svc.event(struct.pack('<BBHHxx', 2, 0, ident, len(body) + 8) + body)

    def report(self, state=2, features=3):
        self.event(0x0d05, struct.pack('<BBIHHH', state, features, 3, 0, 0, 0))

    def check(self, voice, sms):
        # The public file must already reflect the change, before another poll.
        public = json.loads((self.root / 'state.json').read_text())['modem']
        allowed = []
        for feature in (1, 2):
            try:
                self.svc.ready(feature)
            except RuntimeError:
                allowed.append(False)
            else:
                allowed.append(True)
        self.assertEqual(allowed, [voice, sms])
        for m in (public, self.svc.status(public=True)['modem'], self.svc.status()['modem']):
            self.assertEqual((m['voice'], m['sms'], m['ready']), (voice, sms, voice))
            self.assertEqual(m['ims'] == 'registered', voice or sms)
        self.assertTrue(self.marker.exists())  # ADD_PDN remains single-attempt
        self.assertFalse(self.client.mock_calls)


class Readiness(ServiceCase):
    def test_old_record_cannot_authorize_a_new_service(self):
        self.check(True, True)
        old = self.marker.read_bytes()
        self.svc = service.Service(self.client, self.db)
        self.svc.publish()
        self.check(False, False)
        self.assertEqual(self.marker.read_bytes(), old)

    def test_deregistration_then_partial_recovery(self):
        for state, features, voice, sms in ((1, 3, False, False), (3, 3, False, False),
                                             (2, 0, False, False), (2, 1, True, False),
                                             (2, 2, False, True), (2, 3, True, True)):
            with self.subTest(state=state, features=features):
                self.report(state, features)
                self.check(voice, sms)

    def test_ims_gone_while_internet_stays_up(self):
        internet = bearer(data_call.INTERNET_CID)
        data_call.RESPONSE.write_bytes(internet)
        data_call.STATE.write_text('{}')
        self.svc.internet_setup = dict(apn='test')
        self.event(0x0604, listing(internet))
        self.check(False, False)
        self.assertIsNone(self.svc.reconnect_at)
        self.assertTrue(self.svc.status(public=True)['modem']['data'])
        self.assertEqual(data_call.RESPONSE.read_bytes(), internet)
        self.report()  # delayed report while CID 2 is still absent
        self.check(False, False)
        self.event(0x0604, listing(internet, bearer(2)))
        self.check(False, False)
        self.report()
        self.check(True, True)

    def test_attach_cid_is_not_necessarily_two(self):
        self.svc.ims_cid = 4
        self.report()
        self.event(0x0604, listing(bearer(4, active=1)))
        self.check(True, True)
        self.event(0x0604, listing(bearer(2)))
        self.check(False, False)

    def test_inactive_or_failed(self):
        for item in (bearer(2, active=0), bearer(2, status=1)):
            with self.subTest(status=item[0], active=item[3]):
                self.event(0x0604, listing(bearer(2)))
                self.report()
                self.event(0x0604, listing(item))
                self.check(False, False)

    def test_unknown_layout_is_not_evidence_of_loss(self):
        for payload in (b'', b'\x01', b'\x00\x00', listing(bearer(1), bearer(1)),
                        listing(bearer(2, active=1))):
            self.event(0x0604, payload)
            self.check(True, True)

    def test_empty_list_preserves_attempt_and_bearer_ownership(self):
        state, response = data_call.paths(2)
        state.write_text('{"cid":2,"session":0}')
        response.write_bytes(bearer(2))
        self.event(0x0604, listing())
        self.check(False, False)
        self.assertTrue(state.exists() and response.exists())

    def test_radio_off_and_on_needs_a_new_report(self):
        for value in (3, 2, 4, 10):
            self.event(0x0802, struct.pack('<I', value))
            self.check(False, False)
            if value in (3, 4):
                self.report()
                self.check(False, False)
        self.report()
        self.check(True, True)

    def test_radio_off_seen_by_poll(self):
        client = Mock(spec=['request'])
        replies = {0x0200: bytes(3), 0x0801: struct.pack('<I', 3), 0x0701: bytes(4)}
        client.request.side_effect = lambda ident, **kw: replies[ident]
        with patch.object(self.svc, 'client', client), patch('builtins.print'):
            self.svc.poll()
        self.assertEqual([c.args[0] for c in client.request.call_args_list], list(replies))
        self.check(False, False)

    def test_internet_back_already_but_ims_missing(self):
        # No unsolicited list. Reconnect reads a list and returns early.
        internet = bearer(data_call.INTERNET_CID)
        data_call.RESPONSE.write_bytes(internet)
        self.svc.internet_setup = dict(apn='test')
        self.svc.reconnect_at = 0
        client = Mock(spec=['request'])
        replies = {0x0701: bytes([1, 0, 0, 14]), 0x0602: listing(internet)}
        client.request.side_effect = lambda ident, **kw: replies[ident]
        with patch.object(self.svc, 'client', client), patch('builtins.print'):
            self.svc.reconnect()
        self.assertEqual([c.args[0] for c in client.request.call_args_list], list(replies))
        self.assertIsNone(self.svc.reconnect_at)
        self.check(False, False)

    def test_late_report_after_timeout(self):
        self.svc.ims_state = 'failed'
        self.report(state=1)
        self.check(False, False)
        self.report()
        self.check(True, True)

    def test_changed_marker_cannot_grant_a_feature(self):
        self.report(features=1)
        self.check(True, False)
        self.marker.write_text('{"state":2,"features":3}')
        self.svc.publish()
        self.check(False, False)

    def test_missing_record_cannot_be_replayed(self):
        saved = self.marker.read_bytes()
        self.marker.unlink()
        self.svc.publish()
        self.marker.write_bytes(saved)
        self.check(False, False)
        self.report()
        self.check(True, True)


class BearerChange(ServiceCase):
    def exercise_first_list(self, cid, *, timeout=False):
        self.marker.unlink()
        self.svc = service.Service(self.client, self.db)
        self.svc.radio = 'on'
        initial = bytearray(bearer(cid, pdp=3, v4=2, v6=2))
        initial[0x42] = 2
        initial[0x4f:0x5f] = ipaddress.ip_address('2001:db8::10').packed
        initial = bytes(initial)
        attach = None
        if cid == 2:
            state, response = data_call.paths(2)
            state.write_text('{"cid":2,"session":0}')
            response.write_bytes(initial)
        else:
            attach = initial
            data_call.MODEM_OWNED.write_text(json.dumps({'modem-owned': [cid]}))

        def request(ident, *args, **kwargs):
            if ident == 0x0602:
                return listing(initial)
            if ident == 0x0d08 and timeout:
                raise TimeoutError('simulated ADD_PDN timeout')
            return b''

        modem = Mock(spec=['request'])
        modem.request.side_effect = request
        with patch('builtins.print'), patch.object(ims.time, 'sleep'):
            if timeout:
                with self.assertRaises(TimeoutError):
                    ims.register(modem, attach=attach, on_bearer=self.svc.track_ims_bearer)
            else:
                ims.register(modem, attach=attach, on_bearer=self.svc.track_ims_bearer)
        self.assertEqual(self.svc.ims_cid, cid)
        self.report()
        self.check(True, True)
        self.event(0x0604, listing(bearer(cid, pdp=3, v4=3, v6=2)))
        self.check(False, False)
        self.assertEqual([c.args[0] for c in modem.request.call_args_list],
                         [0x0602, 0x0d07, 0x0d07, 0x0d08])
        for path in (self.root / 'state.json', self.marker):
            self.assertNotIn('192.0.2.', path.read_text())
            self.assertNotIn('2001:db8', path.read_text())

    def test_first_list_after_own_pdn(self):
        self.exercise_first_list(2)

    def test_first_list_after_late_registration_on_modem_attach(self):
        self.exercise_first_list(5, timeout=True)

    def test_same_cid_new_address_needs_fresh_registration(self):
        for cid, family in ((2, 'v4'), (2, 'v6'), (5, 'v4'), (5, 'v6')):
            with self.subTest(cid=cid, family=family):
                self.svc.ims_cid = cid
                self.event(0x0604, listing(bearer(cid, pdp=3, v4=2, v6=2)))
                self.report()
                self.check(True, True)
                marker = self.marker.read_bytes()
                moved = bearer(cid, pdp=3, v4=3 if family == 'v4' else 2,
                               v6=3 if family == 'v6' else 2)
                self.event(0x0604, listing(moved))
                self.check(False, False)
                self.assertEqual(self.marker.read_bytes(), marker)
                self.event(0x0604, listing(moved))
                self.check(False, False)
                self.report(features=2)
                self.check(False, True)
                self.event(0x0604, listing(moved))
                self.check(False, True)

    def test_incomplete_list_does_not_erase_last_known_address(self):
        self.event(0x0604, listing(bearer(2, pdp=3, v4=2, v6=2)))
        for partial in (bearer(2), bearer(2, pdp=3, v6=2), bearer(2, pdp=1, v4=2)):
            self.event(0x0604, listing(partial))
            self.check(True, True)
        self.event(0x0604, listing(bearer(2, v6=3)))
        self.check(False, False)

    def test_return_after_loss_does_not_inherit_old_addresses(self):
        self.event(0x0604, listing(bearer(2, v6=2)))
        self.event(0x0604, listing())
        self.report()
        self.check(False, False)
        self.event(0x0604, listing(bearer(2)))
        self.check(False, False)
        self.report()
        self.event(0x0604, listing(bearer(2, v6=3)))
        self.check(True, True)

    def test_new_registration_after_radio_off_starts_with_new_addresses(self):
        self.event(0x0604, listing(bearer(2, v6=2)))
        self.event(0x0802, struct.pack('<I', 3))
        self.event(0x0802, struct.pack('<I', 2))
        self.check(False, False)
        self.report()
        self.event(0x0604, listing(bearer(2, v6=3)))
        self.check(True, True)
        self.event(0x0604, listing(bearer(2, v6=4)))
        self.check(False, False)

    def test_dormant_dns_unused_fields_and_new_family_are_not_loss(self):
        self.event(0x0604, listing(bearer(2, v6=2)))
        dormant = bytearray(bearer(2, active=1, v4=4, v6=2))
        dormant[0x1e:0x2e] = ipaddress.ip_address('2001:db8::53').packed
        self.event(0x0604, listing(bearer(1, v6=3), bytes(dormant)))
        self.check(True, True)
        self.event(0x0604, listing(bearer(2, pdp=3, v4=2, v6=2), bearer(1, v6=4)))
        self.check(True, True)
        self.event(0x0604, listing(bearer(2, pdp=3, v4=3, v6=2)))
        self.check(False, False)

    def test_reconnect_detects_changed_ims_while_internet_is_present(self):
        internet = bearer(data_call.INTERNET_CID)
        data_call.RESPONSE.write_bytes(internet)
        self.event(0x0604, listing(internet, bearer(2, v6=2)))
        self.svc.internet_setup = dict(apn='test')
        self.svc.reconnect_at = 0
        client = Mock(spec=['request'])
        replies = {0x0701: bytes([1, 0, 0, 14]), 0x0602: listing(internet, bearer(2, v6=3))}
        client.request.side_effect = lambda ident, **kw: replies[ident]
        with patch.object(self.svc, 'client', client), patch('builtins.print'):
            self.svc.reconnect()
        self.assertEqual([c.args[0] for c in client.request.call_args_list], list(replies))
        self.assertEqual(data_call.RESPONSE.read_bytes(), internet)
        self.check(False, False)


if __name__ == '__main__':
    unittest.main()
