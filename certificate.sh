#!/bin/bash
# Makes Onset's own signing certificate, once. It's free and stays on this Mac.
# macOS remembers permissions by who signed an app. With the same certificate every time, an update counts as the same Onset, so nothing has to be allowed again.
# It does not replace Apple's paid check: a copy downloaded in a browser still needs approval once. install.sh avoids that.
#
#   bash certificate.sh                  makes the certificate and offers a backup
#   bash certificate.sh restore <file>   brings a backup back, for example on a new Mac
set -euo pipefail
NAME="Onset Signing"; KC=${ONSET_KEYCHAIN:-$HOME/Library/Keychains/login.keychain-db}; umask 077
have() { security find-identity -p codesigning "$KC" 2>/dev/null | grep -q "\"$NAME\""; }
# Only codesign may use the key without being asked about.
add() { security import "$1" -k "$KC" -f pkcs12 -P "$2" -T /usr/bin/codesign >/dev/null; }
if [ "${1:-}" = restore ]; then
  [ -f "${2:-}" ] || { echo "Which file? bash certificate.sh restore \"Onset signing backup.p12\""; exit 1; }
  if have; then echo "This Mac already has \"$NAME\"."; exit 0; fi
  read -rsp "Password of the backup: " P; echo; add "$2" "$P"; echo "Restored. build.sh uses it from now on."; exit 0
fi
if have; then echo "\"$NAME\" is already here. build.sh uses it."; exit 0; fi
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
cat > "$T/c.cnf" <<C
[req]
distinguished_name = n
x509_extensions = x
prompt = no
[n]
CN = $NAME
[x]
basicConstraints = critical, CA:false
keyUsage = critical, digitalSignature
extendedKeyUsage = critical, codeSigning
C
/usr/bin/openssl req -x509 -newkey rsa:3072 -sha256 -nodes -days 7300 -config "$T/c.cnf" -keyout "$T/k.pem" -out "$T/c.pem" 2>/dev/null
P=$(/usr/bin/openssl rand -hex 24); /usr/bin/openssl pkcs12 -export -inkey "$T/k.pem" -in "$T/c.pem" -name "$NAME" -out "$T/k.p12" -passout "pass:$P"
add "$T/k.p12" "$P"; have || { echo "The certificate could not be added to the keychain."; exit 1; }
echo "Made \"$NAME\". It lasts 20 years, and build.sh uses it from now on."
echo "The first time you build, macOS asks whether codesign may use it. Enter your Mac's password and choose Always Allow."
if [ -t 0 ]; then
  echo; echo "Keep a backup. Without this certificate, everyone would have to allow Onset again and update by hand."
  read -rsp "Choose a password for the backup (or press Return to skip): " B; echo
  if [ -n "$B" ]; then
    read -rsp "Once more: " C; echo; [ "$B" = "$C" ] || { echo "Those don't match, so no backup was made. Delete \"$NAME\" in Keychain Access and run this again."; exit 1; }
    F="$HOME/Documents/Onset signing backup.p12"; [ ! -e "$F" ] || F="$HOME/Documents/Onset signing backup $(date +%Y-%m-%d-%H%M%S).p12"
    B="$B" /usr/bin/openssl pkcs12 -export -inkey "$T/k.pem" -in "$T/c.pem" -name "$NAME" -out "$F" -passout env:B
    echo "Saved \"$F\". Never put it on GitHub, or anyone could sign as you."
  fi
fi
