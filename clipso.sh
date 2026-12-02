#!/usr/bin/env bash
# clipso -- copy local files, remote files, or stdin to clipboard.
# Thin composition root: parse args, source modules, orchestrate.

set -Eeuo pipefail

CLIPSO_DIR="$(realpath "${BASH_SOURCE[0]}")"
CLIPSO_DIR="${CLIPSO_DIR%/*}"

# ── guard ────────────────────────────────────────────────────────────────────
if (( BASH_VERSINFO[0] < 3 )) || { (( BASH_VERSINFO[0] == 3 )) && (( BASH_VERSINFO[1] < 2 )); }; then
    printf '[ERROR] bash 3.2+ required (found %s)\n' "$BASH_VERSION" >&2
    exit 1
fi

# ── modules ──────────────────────────────────────────────────────────────────
source "$CLIPSO_DIR/lib/core.sh"
source "$CLIPSO_DIR/lib/config.sh"
source "$CLIPSO_DIR/lib/input.sh"
source "$CLIPSO_DIR/lib/clipboard.sh"
source "$CLIPSO_DIR/lib/remote.sh"
source "$CLIPSO_DIR/lib/usage.sh"
source "$CLIPSO_DIR/lib/commands.sh"

# play-confirm is a standalone optional dependency. Without it, clipboard
# operations still work and simply skip the confirmation sound.
PLAY_CONFIRM_SCRIPT="${PLAY_CONFIRM_SCRIPT:-}"
if [ -z "$PLAY_CONFIRM_SCRIPT" ]; then
    PLAY_CONFIRM_SCRIPT="$(command -v play-confirm.sh 2>/dev/null || command -v play-confirm 2>/dev/null || true)"
fi
if [ -n "$PLAY_CONFIRM_SCRIPT" ] && [ -f "$PLAY_CONFIRM_SCRIPT" ]; then
    source "$PLAY_CONFIRM_SCRIPT"
else
    _play_confirm() { :; }
fi

# ── subcommands ──────────────────────────────────────────────────────────────
case "${1:-}" in
    --paste|-P)   cmd_paste ;;
    target)       shift; cmd_target "$@" ;;
    reset)        cmd_reset ;;
    --toggle-numbers) cmd_toggle_numbers ;;
    --help|-h)    usage; exit 0 ;;
esac
# ── --to (one-shot remote) ──────────────────────────────────────────────────
CLIPSO_TO_EXPLICIT=0
if [ "${1:-}" = "--to" ]; then
    [ -n "${2:-}" ] || die "--to requires an alias"
    CLIPSO_TO="$2"
    CLIPSO_TO_EXPLICIT=1
    shift 2
fi

TARGET="${1:-}"
TMP="$(mktemp "${TMPDIR:-/tmp}/clipso.XXXXXX")"
TMPERR=
trap 'rm -f "$TMP" "$TMPERR"' EXIT INT TERM
TMPERR="$(mktemp "${TMPDIR:-/tmp}/clipso-err.XXXXXX")"

# Nested invocations use the same temporary files and backend cleanup.
if [ "${CLIPSO_NESTED:-0}" = "1" ]; then
    input_read "" "$TMP" 2>/dev/null || { cat > "$TMP"; }
    detect_env
    BYTES="$(wc -c < "$TMP")"
    do_copy "$BYTES"
    exit $?
fi
export CLIPSO_NESTED=1

# -- main flow ---------------------------------------------------------------
input_read "$TARGET" "$TMP"
[ -s "$TMP" ] || printf "VOID" > "$TMP"

counts="$(wc -lc < "$TMP")"
IFS=' ' read -r lines BYTES <<< "$counts"
detect_env

# Display + summary
printf "\n"
display_payload "$TMP" "$CLIPSO_NUMBERS"
printf "\n"
if [ "$lines" -gt 3000 ]; then
    warn "payload is large: ${lines} lines, ${BYTES} bytes -- copied as-is"
fi
fmt_size size "$BYTES"
if [ "${IS_STDIN:-false}" = "true" ] || [ -z "${TARGET:-}" ]; then
    src_label="stdin"
else
    src_label="$(basename "$TARGET")"
fi
node_alias_local node_alias

BD=$'\033[1;2m' DIM=$'\033[2m'

if [ "${CLIPSO_STRIP_ANSI:-1}" = "1" ] && LC_ALL=C grep -q $'\033' "$TMP"; then
    strip_control "$TMP"
    BYTES="$(wc -c < "$TMP")"
fi
do_copy "$BYTES"
if [ -n "${CLIPSO_TO:-}" ]; then
    send_to_remotes
    remotes_rendered="$(remote_targets_rendered)"
    ok "${CYAN}[${node_alias}]${RESET} > [${remotes_rendered}]  --  ${BD}${src_label}${RESET}  --  ${DIM}${lines} lines - ${size}${RESET}"
else
    ok "${CYAN}[${node_alias}]${RESET}  --  ${BD}${src_label}${RESET}  --  ${DIM}${lines} lines - ${size}${RESET}"
fi
_play_confirm
