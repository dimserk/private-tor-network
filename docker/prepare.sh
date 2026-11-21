#!/bin/bash

set -e

STATUS_FILE=/status/dir-authorities
STATUS_LOCK=${STATUS_FILE}.lock

exec 9>"${STATUS_LOCK}"
flock 9
touch "${STATUS_FILE}"

for nick in auth1 auth2 auth3; do
    fingerprint_file="/${nick}/fingerprint"
    fingerprint=""
    if [[ -f "${fingerprint_file}" ]]; then
        fingerprint=$(cut -d " " -f 2 "${fingerprint_file}")
    fi

    # Without persisted keys, all records for this Compose nickname are stale.
    awk -v nick="${nick}" -v fingerprint="${fingerprint}" '
        $2 == nick && (fingerprint == "" || $NF != fingerprint) { next }
        { print }
    ' "${STATUS_FILE}" >"${STATUS_FILE}.tmp"
    mv "${STATUS_FILE}.tmp" "${STATUS_FILE}"
done
