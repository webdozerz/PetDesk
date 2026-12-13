#!/bin/bash
# Creates the self-signed certificate CI signs releases with, when there is no Developer ID.
#
# macOS keeps a privacy permission (Input Monitoring, Calendar) for the app's designated requirement.
# An ad-hoc signature pins it to the hash of one build, so every update loses the permission. With this
# certificate the requirement is "identifier app.petdesk.mvp, signed by this certificate", the same for
# every release, and the permission survives updates.
#
# Usage: tools/make-signing-cert.sh <output dir>
# Writes signing.p12 and its password (signing.password), and prints how to set the repository secrets
# from them. Keep both files somewhere safe and never change the certificate: a release signed with another
# one loses the permission once more on every Mac that updates to it.
set -euo pipefail
OUT="${1:?usage: make-signing-cert.sh <output dir>}"
NAME="PetDesk Release Signing"
mkdir -p "$OUT"
WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT

cat > "$WORK/cert.cnf" <<EOF
[req]
distinguished_name = dn
x509_extensions = ext
prompt = no
[dn]
CN = $NAME
[ext]
basicConstraints = critical, CA:false
keyUsage = critical, digitalSignature
extendedKeyUsage = critical, codeSigning
EOF
openssl req -x509 -newkey rsa:2048 -sha256 -days 7300 -nodes \
    -config "$WORK/cert.cnf" -keyout "$WORK/key.pem" -out "$WORK/cert.pem" 2>/dev/null
PASSWORD=$(openssl rand -base64 24)
# -legacy: the keychain's `security import` does not read the newer PKCS#12 encryption of OpenSSL 3.
LEGACY=()
openssl pkcs12 -help 2>&1 | grep -q -- -legacy && LEGACY=(-legacy)
openssl pkcs12 -export ${LEGACY[@]+"${LEGACY[@]}"} -inkey "$WORK/key.pem" -in "$WORK/cert.pem" \
    -name "$NAME" -passout "pass:$PASSWORD" -out "$OUT/signing.p12"

(umask 077; printf '%s' "$PASSWORD" > "$OUT/signing.password")

echo "Wrote $OUT/signing.p12 and $OUT/signing.password (certificate \"$NAME\", valid for 20 years)."
echo "Set the repository secrets:"
echo "  base64 -i \"$OUT/signing.p12\" | gh secret set SIGNING_CERT_P12"
echo "  gh secret set SIGNING_CERT_PASSWORD < \"$OUT/signing.password\""
