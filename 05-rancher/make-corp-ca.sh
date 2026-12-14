#!/usr/bin/env bash
# Simulates the "corporate CA": a private root CA and a wildcard cert for *.k3s.corp.example.com.
# Keys stay in ~/corp-ca-training (OUTSIDE the repo). Never commit them.
# Run: bash ~/work/onprem-k3s-training/05-rancher/make-corp-ca.sh
set -euo pipefail
D=${CORP_CA_DIR:-$HOME/corp-ca-training}; DOMAIN=k3s.corp.example.com
mkdir -p "$D"; chmod 700 "$D"; cd "$D"
[ -f ca.key ] && { echo "already exists in $D (delete the directory to recreate)"; exit 0; }
openssl ecparam -name prime256v1 -genkey -noout -out ca.key
openssl req -x509 -new -key ca.key -sha256 -days 3650 -subj "/O=Corp Training/CN=Corp Training Root CA" \
  -addext "basicConstraints=critical,CA:TRUE" -addext "keyUsage=critical,keyCertSign,cRLSign" -out ca.crt
openssl ecparam -name prime256v1 -genkey -noout -out wildcard.key
openssl req -new -key wildcard.key -subj "/CN=*.$DOMAIN" -out wildcard.csr
printf "subjectAltName=DNS:*.%s,DNS:%s\nbasicConstraints=CA:FALSE\nkeyUsage=digitalSignature\nextendedKeyUsage=serverAuth\n" "$DOMAIN" "$DOMAIN" > ext.cnf
openssl x509 -req -in wildcard.csr -CA ca.crt -CAkey ca.key -CAcreateserial -days 397 -sha256 -extfile ext.cnf -out wildcard.crt
openssl verify -CAfile ca.crt wildcard.crt
openssl x509 -in wildcard.crt -noout -subject -issuer -enddate -ext subjectAltName
echo "CA (public part, safe to distribute): $D/ca.crt"
