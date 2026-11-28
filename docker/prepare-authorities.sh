#!/bin/bash
set -euo pipefail

exec 9>/status/.prepare-authorities.lock
flock 9
authority_list=$(mktemp /status/.authorities.XXXXXXXX)
trap 'rm -f "$authority_list"' EXIT

for nickname in auth1 auth2 auth3; do
    address=${!nickname}
    data_dir=/authorities/$nickname
    keys_dir=$data_dir/keys
    install -d -m 0700 -o debian-tor -g debian-tor "$data_dir" "$keys_dir"

    if [[ ! -s "$keys_dir/authority_certificate" ]]; then
        pending=$keys_dir/.authority-pending
        if [[ ! -s "$pending/authority_certificate" ]]; then
            if [[ -e "$keys_dir/authority_identity_key" || -e "$keys_dir/authority_signing_key" ]]; then
                echo "У $nickname есть ключи авторитета, но отсутствует сертификат" >&2
                exit 1
            fi
            install -d -m 0700 -o debian-tor -g debian-tor "$pending"
            rm -f "$pending"/authority_{identity_key,signing_key,certificate}
            passphrase=$(od -An -v -N 16 -tx1 /dev/urandom | tr -d '[:space:]')
            printf '%s\n' "$passphrase" |
                runuser -u debian-tor -- tor-gencert --create-identity-key -m 12 -a "$address:80" --passphrase-fd 0 \
                    -i "$pending/authority_identity_key" -s "$pending/authority_signing_key" -c "$pending/authority_certificate"
        fi
        for key in authority_identity_key authority_signing_key authority_certificate; do
            install -m 0600 -o debian-tor -g debian-tor "$pending/$key" "$keys_dir/.$key"
            mv -f "$keys_dir/.$key" "$keys_dir/$key"
        done
        rm -r "$pending"
    fi
    test -s "$keys_dir/authority_signing_key"

    if [[ ! -s "$data_dir/fingerprint" ]]; then
        runuser -u debian-tor -- tor --list-fingerprint -f /opt/torrc.base --DataDirectory "$data_dir" \
            --Nickname "$nickname" --Address "$address" --ORPort 9001 --SocksPort 0 --ContactInfo "$nickname" \
            --DirAuthority 'placeholder 127.0.0.1:80 0000000000000000000000000000000000000000'
    fi

    cert_id=$(awk '$1 == "fingerprint" { print $2 }' "$keys_dir/authority_certificate")
    relay_id=$(awk 'NR == 1 { print $2 }' "$data_dir/fingerprint")
    if [[ ! "$cert_id" =~ ^[[:xdigit:]]{40}$ || ! "$relay_id" =~ ^[[:xdigit:]]{40}$ ]]; then
        echo "У $nickname некорректный отпечаток авторитета или реле" >&2
        exit 1
    fi
    printf 'DirAuthority %s orport=9001 no-v2 v3ident=%s %s:80 %s\n' \
        "$nickname" "$cert_id" "$address" "$relay_id" >> "$authority_list"
done

chmod 0644 "$authority_list"
mv -f "$authority_list" /status/dir-authorities
