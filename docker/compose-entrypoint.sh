#!/bin/bash
set -euo pipefail

case "${ROLE:?Задайте переменную ROLE}" in
    da|relay|exit) ;;
    *) echo "Неподдерживаемая роль узла: $ROLE" >&2; exit 1 ;;
esac

data_dir=/var/lib/tor/.tor
install -d -m 0700 -o debian-tor -g debian-tor "$data_dir"
if [[ "$ROLE" == da ]]; then
    touch "$data_dir"/{approved-routers,sr-state}
    chown debian-tor:debian-tor "$data_dir"/{approved-routers,sr-state}
fi

address=$(hostname -i)
torrc=$(mktemp /etc/tor/.torrc.XXXXXXXX)
trap 'rm -f "$torrc"' EXIT
{
    cat /opt/torrc.base "/opt/torrc.$ROLE"
    if [[ "$ROLE" == da ]]; then
        # Compose напрямую проверяет доступность ORPort.
        printf '\nAuthDirTestReachability 0\n'
    fi
    printf '\nUseMicrodescriptors 0\nDataDirectory %s\nNickname %s\nAddress %s\nContactInfo %s < %s AT localhost >\n' \
        "$data_dir" "${NICK:?Задайте переменную NICK}" "$address" "$NICK" "$NICK"
    cat /status/dir-authorities
} > "$torrc"
chmod 0644 "$torrc"
mv -f "$torrc" /etc/tor/torrc

date +%s > /run/tor-started-at
exec tor -f /etc/tor/torrc --User debian-tor
