#!/usr/bin/env bash
# remote.sh -- one-shot clipboard push to remote aliases over TCP (nc).
# Uses env: CLIPSO_TO, CLIPSO_ENABLED, CLIPSO_TO_EXPLICIT, TMP.

_should_send_remote() {
    [ -n "${CLIPSO_TO:-}" ] || return 1
    [ "${CLIPSO_TO_EXPLICIT:-0}" = "1" ] && return 0
    [ "${CLIPSO_ENABLED:-1}" = "0" ] && return 1
    return 0
}

# remote_tcp_port -- TCP port of the remote listener (nya clip serve).
remote_tcp_port() {
    printf '%s\n' "${CLIPSO_TCP_PORT:-9988}"
}

# _remote_clean <src> <dst> -- copy src to dst keeping printable + tab.
_remote_clean() {
    LC_ALL=C sed 's/[^[:print:]\t]//g' "$1" > "$2"
}

send_to_remotes() {
    _should_send_remote || return 0
    local to_alias snap port
    port="$(remote_tcp_port)"
    for to_alias in $(printf '%s' "$CLIPSO_TO" | tr ',' ' '); do
        snap="$(mktemp "${TMPDIR:-/tmp}/clipso-snap.XXXXXX")"
        _remote_clean "$TMP" "${snap}.clean" && mv "${snap}.clean" "$snap" || continue
        ( nc -w5 "$to_alias" "$port" < "$snap" >/dev/null 2>&1; rm -f "$snap" ) &
    done
    return 0
}

# remote_targets_rendered -- comma-joined alias list for the summary line
remote_targets_rendered() {
    printf '%s' "$(printf '%s' "$CLIPSO_TO" | tr ',' ' ' | sed 's/ / - /g')"
}
