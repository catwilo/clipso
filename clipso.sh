#!/usr/bin/env bash
# clipso -- copy local files, remote files, or stdin to clipboard.
# Thin composition root: parse args, source modules, orchestrate.

set -Eeuo pipefail

CLIPSO_DIR="$(cd "$(dirname "$(realpath "${BASH_SOURCE[0]}")")" && pwd)"

# ── guard ────────────────────────────────────────────────────────────────────
if (( BASH_VERSINFO[0] < 3 )) || { (( BASH_VERSINFO[0] == 3 )) && (( BASH_VERSINFO[1] < 2 )); }; then
    printf '[ERROR] bash 3.2+ required (found %s)\n' "$BASH_VERSION" >&2
    exit 1
fi

# ── modules ──────────────────────────────────────────────────────────────────
source "$CLIPSO_DIR/lib/core.sh"
source "$CLIPSO_DIR/lib/config.sh"
source "$CLIPSO_DIR/lib/input.sh"
source "$CLIPSO_DIR/lib/privacy.sh"
source "$CLIPSO_DIR/lib/clipboard.sh"
source "$CLIPSO_DIR/lib/remote.sh"
source "$CLIPSO_DIR/lib/paginate.sh"
source "$CLIPSO_DIR/lib/history.sh"
source "$CLIPSO_DIR/lib/usage.sh"
source "$CLIPSO_DIR/lib/commands.sh"

# play-confirm.sh — mandatory dependency (confirmation sound)
[ -f "$CLIPSO_DIR/play-confirm.sh" ] || die "missing dependency: play-confirm.sh"
source "$CLIPSO_DIR/play-confirm.sh"

# ── subcommands ──────────────────────────────────────────────────────────────
# ── repeat mode flag (used by pty_run.sh when a command repeats) ─────────────
CLIPSO_REPEAT_MODE=0
if [ "${1:-}" = "--repeat" ]; then
    CLIPSO_REPEAT_MODE=1
    shift
fi

case "${1:-}" in
    --paste|-P)   cmd_paste ;;
    show)         cmd_show "${2:-}" ;;
    send-payload) cmd_send_payload "${2:-}" ;;
    history)      cmd_history "${2:-}" ;;
    target)       shift; cmd_target "$@" ;;
    reset)        cmd_reset ;;
    run)          shift; cmd_run "$@" ;;
    --toggle-numbers) cmd_toggle_numbers ;;
    --help)       set -- -h "${@:2}" ;;
esac

# ── --to (one-shot remote) ──────────────────────────────────────────────────
# MUST run before `getopts`: getopts sees the leading `--` as end-of-options,
# consumes it, and leaves `to` as a positional arg -- the --to branch would
# never fire. Parsing it here keeps the flag usable.
CLIPSO_TO_EXPLICIT=0
if [ "${1:-}" = "--to" ]; then
    [ -n "${2:-}" ] || die "--to requires an alias"
    CLIPSO_TO="$2"
    CLIPSO_TO_EXPLICIT=1
    shift 2
fi

# ── flags ────────────────────────────────────────────────────────────────────
SSH_PORT=22
while getopts ":p:h" opt; do
    case "$opt" in
        p) SSH_PORT="$OPTARG" ;;
        h) usage; exit 0 ;;
        :) die "option -p requires a port number" ;;
        *) die "unknown option: -$OPTARG" ;;
    esac
done
shift $((OPTIND - 1))

TARGET="${1:-}"

# ── nesting guard (pty-run -> clipso -> clipso) ─────────────────────────────
if [ "${CLIPSO_NESTED:-0}" = "1" ]; then
    TMP="$(mktemp "${TMPDIR:-/tmp}/clipso.XXXXXX")"
    trap 'rm -f "$TMP"' EXIT INT TERM
    input_read "" "$TMP" 2>/dev/null || { cat > "$TMP"; }
    CLIP_ENV="$(detect_env)"
    do_copy "$(wc -c < "$TMP" | tr -d ' ')"
    exit $?
fi
export CLIPSO_NESTED=1

# ── tmp files ────────────────────────────────────────────────────────────────
TMP="$(mktemp "${TMPDIR:-/tmp}/clipso.XXXXXX")"
TMPERR="$(mktemp "${TMPDIR:-/tmp}/clipso-err.XXXXXX")"
trap 'rm -f "$TMP" "$TMPERR"; [ -n "${PRIVACY_INFO_FILE:-}" ] && rm -f "$PRIVACY_INFO_FILE"' EXIT INT TERM

# ── main flow ───────────────────────────────────────────────────────────────
input_read "$TARGET" "$TMP"
[ -s "$TMP" ] || printf "VOID" > "$TMP"

privacy_scan "$TMP"

BYTES="$(wc -c < "$TMP" | tr -d ' ')"
MAX_BYTES=$((10 * 1024 * 1024))
PAGER_LIMIT=$((900 * 1024))
(( BYTES > MAX_BYTES )) && die "payload too large: ${BYTES} bytes (limit: 10 MB)"

CLIP_ENV="$(detect_env)"

if (( BYTES > PAGER_LIMIT )); then
    paginate
    exit 0
fi

# Display + summary
printf "\n"
privacy_display "$TMP" "$CLIPSO_NUMBERS"
printf "\n"
[ "${PRIVACY_HITS:-0}" -gt 0 ] && warn "privacy: ${PRIVACY_HITS} line(s) detected -- see red above"

lines="$(wc -l < "$TMP" | tr -d ' ')"
size="$(fmt_size "$BYTES")"
if [ "${IS_STDIN:-false}" = "true" ] || [ -z "${TARGET:-}" ]; then
    src_label="stdin"
else
    src_label="$(basename "$TARGET")"
fi
platform="$(platform_label)"
node_alias="$(node_alias_local)"

BD=$'\033[1;2m' DIM=$'\033[2m'

if [ "${CLIPSO_STRIP_ANSI:-1}" = "1" ]; then
    strip_control "$TMP"
    BYTES="$(wc -c < "$TMP" | tr -d ' ')"
fi
do_copy "$BYTES"
if [ -n "${CLIPSO_TO:-}" ]; then
    send_to_remotes
    remotes_rendered="$(remote_targets_rendered)"
    ok "${CYAN}[${node_alias}]${RESET} > [${remotes_rendered}]  --  ${BD}${src_label}${RESET}  --  ${DIM}${lines} lines - ${size}${RESET}"
else
    ok "${CYAN}[${node_alias}]${RESET}  --  ${BD}${src_label}${RESET}  --  ${DIM}${lines} lines - ${size}${RESET}"
fi
if [ "$CLIPSO_REPEAT_MODE" = "1" ]; then
    _play_special repeated
else
    _play_confirm
fi
