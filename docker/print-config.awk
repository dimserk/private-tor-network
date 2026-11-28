BEGIN {
    count = split("auth1 auth2 auth3", names)
    block_format = "    {\n" \
                   "        nickname = \"%s\"\n" \
                   "        orPort = %s\n" \
                   "        v3Ident = \"%s\"\n" \
                   "        dirPort = %s\n" \
                   "        relayFingerprint = \"%s\"\n" \
                   "        address = \"%s\"\n" \
                   "    }"
}

$1 == "DirAuthority" && $2 ~ /^auth[123]$/ {
    name = $2
    if (name in records && records[name] != $0) {
        printf "Противоречивые записи об авторитете %s\n", name > "/dev/stderr"
        invalid = 1
        next
    }
    if (NF != 7 || $3 !~ /^orport=[0-9]+$/ ||
        $5 !~ /^v3ident=[[:xdigit:]]+$/ || $NF !~ /^[[:xdigit:]]+$/ ||
        $6 !~ /^[0-9.]+:[0-9]+$/) {
        printf "Некорректная запись об авторитете %s\n", name > "/dev/stderr"
        invalid = 1
        next
    }
    records[name] = $0
    split($6, endpoint, ":")
    blocks[name] = sprintf(block_format, name, substr($3, 8), substr($5, 9),
                           endpoint[2], $NF, endpoint[1])
}

END {
    if (invalid) exit 1
    for (i = 1; i <= count; i++) {
        if (!(names[i] in blocks)) {
            printf "Отсутствует запись об авторитете %s\n", names[i] > "/dev/stderr"
            exit 1
        }
    }

    print "directoryAuthorities = ["
    for (i = 1; i <= count; i++) {
        printf "%s%s\n", blocks[names[i]], (i < count ? "," : "")
    }
    print "]"
}
