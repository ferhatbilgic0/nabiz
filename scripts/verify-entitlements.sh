#!/bin/bash
# Fails if the app bundle gains any entitlement beyond the reviewed allow-list,
# so a network or file-access entitlement can never slip in unnoticed.
set -euo pipefail
APP="${1:?usage: verify-entitlements.sh path/to/Nabiz.app}"

ENT="$(codesign -d --entitlements :- "$APP" 2>/dev/null)"
KEYS="$(echo "$ENT" | plutil -convert json -o - - | /usr/bin/python3 -I -c 'import json,sys; print("\n".join(sorted(json.load(sys.stdin))))')"
ALLOWED="com.apple.security.app-sandbox
com.apple.security.files.user-selected.read-write
com.apple.security.temporary-exception.iokit-user-client-class"

if [ "$KEYS" != "$ALLOWED" ]; then
  echo "Unexpected entitlements:"; echo "$KEYS"; exit 1
fi
SANDBOX="$(echo "$ENT" | plutil -convert json -o - - | /usr/bin/python3 -I -c 'import json,sys; print(json.load(sys.stdin).get("com.apple.security.app-sandbox") is True)')"
[ "$SANDBOX" = "True" ] || { echo "Sandbox is off"; exit 1; }
# Capture first: piping straight into `grep -q` can SIGPIPE codesign under pipefail.
SIGINFO="$(codesign -dv "$APP" 2>&1)"
[[ "$SIGINFO" == *"flags="*"runtime"* ]] || { echo "Hardened runtime is off"; exit 1; }
echo "Entitlements OK: sandbox on, hardened runtime on, no network."
