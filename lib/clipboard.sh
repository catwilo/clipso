#!/usr/bin/env bash
# clipboard.sh -- environment detection and clipboard backends
# envs: termux | wayland | x11 | pbcopy | osc52
# sets CLIP_ENV, CLIP_BACKEND. do_copy reads from $TMP.

# _x11_display <var> sets the configured display or the first local X11 socket.
_x11_display() {
    local socket
    if [ -n "${DISPLAY:-}" ]; then
        printf -v "$1" '%s' "$DISPLAY"
        return 0
    fi
    for socket in /tmp/.X11-unix/X*; do
        [ -S "$socket" ] || continue
        printf -v "$1" ':%s' "${socket##*/X}"
        return 0
    done
    return 1
}

detect_env() {
    local display
    if [ -n "${PREFIX:-}" ] && [ -d "${PREFIX}/bin" ]; then
        if has_cmd termux-clipboard-set; then
            CLIP_ENV=termux; return
        else
            warn "Termux detected but termux-api missing -- fix: pkg install termux-api"
            CLIP_ENV=osc52; return
        fi
    fi
    [ -n "${WAYLAND_DISPLAY:-}" ] && { CLIP_ENV=wayland; return; }
    if [ -n "${DISPLAY:-}" ] || { has_cmd xclip && _x11_display display; }; then
        CLIP_ENV=x11; return
    fi
    has_cmd pbcopy && { CLIP_ENV=pbcopy; return; }
    CLIP_ENV=osc52
}

# termux_set_retry <file> -- send <file> to the Android clipboard; on
# failure retry every 1s until it works or Ctrl-C.
termux_set_retry() {
    local _src="$1" _old_int _warned=0
    _old_int="$(trap -p INT)"
    trap 'exit 130' INT
    until safe_timeout 5s termux-clipboard-set < "$_src" 2>/dev/null; do
        if [ "$_warned" -eq 0 ]; then
            warn "termux-clipboard-set failed -- retrying every 1s (Ctrl-C to abort)"
            _warned=1
        fi
        sleep 1
    done
    if [ -n "$_old_int" ]; then eval "$_old_int"; else trap - INT; fi
}

copy_termux() {
    require_cmd termux-clipboard-set
    termux_set_retry "$TMP"
    CLIP_BACKEND="Android clipboard"
}

_copy_or_fallback() {
    local label="$1" limit="$2" status=0
    shift 2
    # Clipboard owners can fork and keep running after the launcher exits.
    # Keep their output off the caller's pipes and replay startup diagnostics.
    safe_timeout "$limit" "$@" < "$TMP" 3>"$TMPERR" 1>&3 2>&3 3>&- || status=$?
    if [ -s "$TMPERR" ]; then
        cat "$TMPERR" >&2
    fi
    if [ "$status" -eq 0 ]; then
        CLIP_BACKEND="$label"
        return 0
    fi
    if [ "$status" -eq 124 ]; then
        warn "$1 timed out after $limit -- falling back to OSC52"
    else
        warn "$1 failed (exit $status) -- falling back to OSC52"
    fi
    copy_osc52
}

copy_wayland() {
    require_cmd wl-copy
    _copy_or_fallback "Wayland clipboard" 5s wl-copy
}

copy_x11() {
    require_cmd xclip
    local display
    if ! _x11_display display; then
        warn "no X11 display found -- falling back to OSC52"
        copy_osc52
        return
    fi
    _copy_or_fallback "X11 clipboard" 3s xclip -display "$display" -selection clipboard
}
copy_pbcopy() {
    if safe_timeout 5s pbcopy < "$TMP" 2>/dev/null; then
        CLIP_BACKEND="macOS pbcopy"
    else
        die "pbcopy failed"
    fi
}

copy_osc52() {
    local bytes="${1:-$(wc -c < "$TMP")}"
    if [ -n "${SSH_CONNECTION:-}${SSH_TTY:-}" ] && (( bytes > 20000 )); then
        CLIP_BACKEND="cache-only"; return 0
    fi
    local passthrough= tty encoded
    if [ -n "${TMUX:-}" ]; then
        passthrough="$(tmux show-options -gv allow-passthrough || true)"
        case "$passthrough" in
            on|all) ;;
            *)
                warn "OSC52 unavailable: tmux passthrough is disabled or inaccessible; use clipso --paste"
                CLIP_BACKEND="cache-only"
                return 0
                ;;
        esac
    fi
    encoded="$(base64 -w0 < "$TMP" 2>/dev/null || base64 < "$TMP" | tr -d '\n')"
    if (( bytes > 1000000 )); then
        warn "large OSC52 payload (${bytes} bytes) -- some terminals may truncate"
    fi
    { true >/dev/tty; } 2>/dev/null && tty=/dev/tty || tty=/dev/stderr
    if [ -n "$passthrough" ]; then
        printf '\033Ptmux;\033\033]52;c;%s\a\033\\' "$encoded" > "$tty"
    elif [ -n "${STY:-}" ]; then
        printf '\033P\033]52;c;%s\a\033\\' "$encoded" > "$tty"
    else
        printf '\033]52;c;%s\a' "$encoded" > "$tty"
    fi
    CLIP_BACKEND="OSC52"
}

# _copy_backend <bytes> -- send $TMP to the backend of $CLIP_ENV (no cache).
_copy_backend() {
    local bytes="${1:-0}"
    case "$CLIP_ENV" in
        termux)  copy_termux  ;;
        wayland) copy_wayland ;;
        x11)     copy_x11     ;;
        pbcopy)  copy_pbcopy  ;;
        osc52)   copy_osc52 "$bytes" ;;
        *)       die "unrecognized clipboard environment: $CLIP_ENV" ;;
    esac
}

# do_copy <bytes> -- send $TMP to the clipboard; also cache for paste-back.
do_copy() {
    local bytes="${1:-0}"
    _copy_backend "$bytes"
    local cache_dir="${XDG_CACHE_HOME:-$HOME/.cache}/clipso"
    [ -d "$cache_dir" ] || mkdir -p "$cache_dir"
    cp "$TMP" "$cache_dir/last"
}
