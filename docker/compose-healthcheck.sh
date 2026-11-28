#!/bin/bash
set -euo pipefail

cookie_file=/var/lib/tor/.tor/control_auth_cookie
if [[ ! -s "$cookie_file" ]]; then
    echo "Файл аутентификации ControlPort ещё недоступен"
    exit 1
fi
cookie=$(od -An -v -tx1 "$cookie_file" | tr -d '[:space:]')
if ! { exec 3<>/dev/tcp/127.0.0.1/9051; } 2>/dev/null; then
    echo "Не удалось подключиться к ControlPort Tor"
    exit 1
fi
{
    printf 'AUTHENTICATE %s\r\nGETINFO status/bootstrap-phase\r\n' "$cookie"
    if [[ "$ROLE" == da ]]; then
        printf 'GETINFO dir/status-vote/current/consensus\r\n'
    fi
    printf 'QUIT\r\n'
} >&3
reply=$(tr -d '\r' <&3)

progress=$(sed -nE 's|^250-status/bootstrap-phase=.* PROGRESS=([0-9]+)([[:space:]].*)?$|\1|p' <<< "$reply")
if [[ -z "$progress" ]]; then
    echo "Не удалось получить состояние загрузки Tor"
    exit 1
fi
if [[ "$progress" != 100 ]]; then
    printf 'Начальная загрузка Tor: %s%%\n' "$progress"
    exit 1
fi
if [[ "$ROLE" != da ]]; then
    exit 0
fi

valid_after=$(awk '$1 == "valid-after" { print $2, $3 }' <<< "$reply")
valid_until=$(awk '$1 == "valid-until" { print $2, $3 }' <<< "$reply")
if [[ -z "$valid_after" || -z "$valid_until" ]]; then
    echo "Ожидаем консенсус Tor"
    exit 1
fi
valid_after=$(date -ud "$valid_after" +%s)
valid_until=$(date -ud "$valid_until" +%s)
now=$(date +%s)
started_at=$(cat /run/tor-started-at)
if (( valid_after < started_at || valid_after > now || valid_until <= now )); then
    echo "Ожидаем действующий консенсус, опубликованный после запуска Tor"
    exit 1
fi

awk '
    BEGIN {
        split("auth1 auth2 auth3", authorities)
        split("auth1 auth2 auth3 relay1 relay2 relay3 relay4 relay5 relay6 relay7 exit1 exit2", nodes)
    }
    $1 == "dir-source" { voted[$2] = 1 }
    $1 == "r" { node = $2 }
    $1 == "s" {
        flags = $0 " "
        if (flags ~ / Running / && flags ~ / Valid /) ready[node] = 1
        if (flags ~ / Authority /) authority[node] = 1
    }
    END {
        for (i in authorities) {
            name = authorities[i]
            if (!voted[name] || !authority[name]) {
                print "Ожидаем появления авторитета " name " в консенсусе"
                failed = 1
            }
        }
        for (i in nodes) {
            if (!ready[nodes[i]]) {
                print "Ожидаем флаги Running и Valid у узла " nodes[i]
                failed = 1
            }
        }
        exit failed
    }
' <<< "$reply"

while read -r node address or_port; do
    if ! timeout 2 bash -c ': < "/dev/tcp/$1/$2"' -- "$address" "$or_port" 2>/dev/null; then
        echo "ORPort узла $node недоступен по адресу $address:$or_port"
        exit 1
    fi
done < <(awk '$1 == "r" { print $2, $7, $8 }' <<< "$reply")
