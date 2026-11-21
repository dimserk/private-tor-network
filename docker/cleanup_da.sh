#!/bin/bash

set -e

TOR_DIR=/var/lib/tor/.tor
DIR_AUTHORITIES_FILE=/status/dir-authorities
DIR_AUTHORITIES_LOCK=${DIR_AUTHORITIES_FILE}.lock

FINGERPRINT=$(cat "${TOR_DIR}/fingerprint" | cut -d " " -f 2)

exec 9>"${DIR_AUTHORITIES_LOCK}"
flock 9

if [[ ! -f "${DIR_AUTHORITIES_FILE}" ]]; then
    exit 0
fi

# Remove the DA's fingerprint from the status file without exposing partial writes.
awk -v fingerprint="${FINGERPRINT}" '$NF != fingerprint { print }' "${DIR_AUTHORITIES_FILE}" >"${DIR_AUTHORITIES_FILE}.tmp"
mv "${DIR_AUTHORITIES_FILE}.tmp" "${DIR_AUTHORITIES_FILE}"
