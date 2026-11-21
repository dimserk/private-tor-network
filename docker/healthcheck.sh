#!/bin/bash

case "${ROLE:-}" in
da)
    # A DA is ready only after it can serve a usable consensus.
    curl -fsS --max-time 3 http://127.0.0.1/tor/status-vote/current/consensus >/dev/null
    ;;
relay | exit)
    if [[ ! -f /bootstrapped ]]; then
        exit 1
    fi

    # Opening the ORPort verifies that Tor is running without sending application data.
    exec 3<>/dev/tcp/127.0.0.1/9001
    ;;
*)
    echo "Unsupported role for healthcheck: ${ROLE:-unset}" >&2
    exit 1
    ;;
esac
