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
    or_port[name] = substr($3, 8)
    dir_port[name] = endpoint[2]
    address[name] = endpoint[1]
    v3ident[name] = substr($5, 9)
    fingerprint[name] = $NF
}

$1 == "HostPorts" && published && $2 ~ /^auth[123]$/ {
    name = $2
    if (NF != 4 || $3 !~ /^[0-9.]+:[0-9]+$/ || $4 !~ /^[0-9.]+:[0-9]+$/) {
        printf "Некорректный проброс портов для %s\n", name > "/dev/stderr"
        invalid = 1
        next
    }
    split($3, or_endpoint, ":")
    split($4, dir_endpoint, ":")
    if (or_endpoint[1] != dir_endpoint[1]) {
        printf "ORPort и DirPort узла %s опубликованы на разных адресах\n", name > "/dev/stderr"
        invalid = 1
        next
    }
    host_address[name] = (or_endpoint[1] == "0.0.0.0" ? "127.0.0.1" : or_endpoint[1])
    host_or_port[name] = or_endpoint[2]
    host_dir_port[name] = dir_endpoint[2]
}

END {
    if (invalid) exit 1
    for (i = 1; i <= count; i++) {
        name = names[i]
        if (!(name in records)) {
            printf "Отсутствует запись об авторитете %s\n", name > "/dev/stderr"
            exit 1
        }
        if (published && !(name in host_address)) {
            printf "Отсутствует проброс портов для %s\n", name > "/dev/stderr"
            exit 1
        }
        if (published) {
            address[name] = host_address[name]
            or_port[name] = host_or_port[name]
            dir_port[name] = host_dir_port[name]
        }
        blocks[name] = sprintf(block_format, name, or_port[name], v3ident[name],
                               dir_port[name], fingerprint[name], address[name])
    }

    print "directoryAuthorities = ["
    for (i = 1; i <= count; i++) {
        printf "%s%s\n", blocks[names[i]], (i < count ? "," : "")
    }
    print "]"
}
