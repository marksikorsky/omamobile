#!/bin/bash
# SPDX-License-Identifier: MIT
# eSIM profiles for the Settings app's eSIM page. Prints one line of JSON.
#   esim.sh get              the last profile list (/run/omamobile-esim/state.json), or
#                            {"available":false} on a phone without lpac and an eSIM modem
#   esim.sh list             read the chip again
#   esim.sh enable ICCID     switch to that profile
#   esim.sh disable ICCID    switch it off
#   esim.sh delete ICCID     delete it for good (the page asks first)
#   esim.sh download TOKEN   download a profile: TOKEN is the activation code, a newline and
#                            the optional confirmation code, in unpadded base64url
# Every action but get starts omamobile-esim@ACTION.service (root, through the polkit rule
# 50-omamobile-esim.rules) and wait for it; the mobile network restarts meanwhile.
set -euo pipefail
set +x
verb=${1:-}; iccid=${2:-}
state=/run/omamobile-esim/state.json
fail() { printf '{"available":true,"error":"%s"}\n' "$1"; exit 2; }
show() {
  if [[ -r $state ]]; then cat "$state"; echo
  else printf '{"available":true,"profiles":null}\n'; fi
}
[[ -x /usr/bin/lpac && -x /usr/bin/omamobile-esim && -e /usr/lib/omamobile-vendor/modem/root ]] ||
  { printf '{"available":false}\n'; exit 0; }
case $verb in
get) show ;;
list) systemctl start --no-ask-password omamobile-esim@list.service >/dev/null 2>&1 || true; show ;;
enable|disable|delete)
  [[ $iccid =~ ^[0-9]{18,22}$ ]] || fail "bad profile"
  systemctl start --no-ask-password "omamobile-esim@$verb-$iccid.service" >/dev/null 2>&1 || true
  show ;;
download)
  [[ $iccid =~ ^[A-Za-z0-9_-]{8,224}$ ]] || fail "bad activation code"
  systemctl start --no-ask-password "omamobile-esim@download-$iccid.service" >/dev/null 2>&1 || true
  show ;;
*) fail "usage: get|list|enable|disable|delete|download" ;;
esac
