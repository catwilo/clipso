#!/usr/bin/env bash
# commands.sh -- clipso subcommands. Each cmd_* exits when done; they never
# fall through to the main copy flow.

cmd_paste() {
    _cache="${XDG_CACHE_HOME:-$HOME/.cache}/clipso/last"
    [ -f "$_cache" ] || die "no clipboard cache found -- nothing copied yet via clipso"
    cat "$_cache"; exit 0
}


cmd_target() {
    sub="${1:-status}"
    case "$sub" in
        set)
            [ -n "${2:-}" ] || die "target set requires an alias"
            cfg_write CLIPSO_TO "$2"; cfg_write CLIPSO_ENABLED 1
            ok "target set to: $2 (enabled)"; exit 0 ;;
        off)  cfg_write CLIPSO_ENABLED 0; ok "remote send disabled (alias preserved)"; exit 0 ;;
        on)   cfg_write CLIPSO_ENABLED 1; ok "remote send enabled"; exit 0 ;;
        status)
            if [ -z "${CLIPSO_TO:-}" ]; then ok "target: (none)"
            elif [ "$CLIPSO_ENABLED" = "0" ]; then ok "target: ${CLIPSO_TO}  (disabled)"
            else ok "target: ${CLIPSO_TO}  (enabled)"; fi
            exit 0 ;;
        *) die "unknown target subcommand: $sub" ;;
    esac
}

cmd_reset() {
    printf '\033[?1049l\033[?25h'
    stty sane 2>/dev/null || true
    command -v tput >/dev/null 2>&1 && tput rmcup 2>/dev/null || true
    command -v play-confirm >/dev/null 2>&1 && play-confirm reset || true
    # Sweep orphan temp files from interrupted runs. Only files older than
    # 5 minutes are touched -- a live clipso run in a parent shell keeps its
    # own log for seconds, and must never be deleted from under it.
    _swept=0
    for _f in $(find "${TMPDIR:-/tmp}" -maxdepth 1 -mmin +5 \
                 \( -name 'clipso.??????' \
                 -o -name 'clipso-err.??????' \
                 -o -name 'clipso-cmd.??????' \
                 -o -name 'clipso-kb.??????' \) 2>/dev/null); do
        rm -f "$_f" && _swept=$((_swept + 1))
    done
    ok "reset: ${_swept} orphan temp file(s) swept"
    exit 0
}
cmd_toggle_numbers() {
    if [ "$CLIPSO_NUMBERS" = "1" ]; then CLIPSO_NUMBERS=0; msg="line numbers OFF"
    else CLIPSO_NUMBERS=1; msg="line numbers ON"; fi
    cfg_write CLIPSO_NUMBERS "$CLIPSO_NUMBERS"
    ok "saved: $msg ($CLIPSO_CFG)"; exit 0
}
