#!/usr/bin/env bash
# clipboard.sh -- environment detection and clipboard backends
# envs: termux | wayland | x11 | pbcopy | osc52
# sets CLIP_ENV, CLIP_BACKEND. do_copy reads from $TMP.

detect_env() {
    if [ -n "${PREFIX:-}" ] && [ -d "${PREFIX}/bin" ]; then
        if has_cmd termux-clipboard-set; then
            echo "termux"; return
        else
            warn "Termux detected but termux-api missing -- fix: pkg install termux-api"
            echo "osc52"; return
        fi
    fi
    [ -n "${WAYLAND_DISPLAY:-}" ] && { echo "wayland"; return; }
    [ -n "${DISPLAY:-}" ] && { echo "x11"; return; }
    if has_cmd xclip; then
        for _xs in /tmp/.X11-unix/X*; do
            [ -S "$_xs" ] || continue
            export DISPLAY=":${_xs##*/X}"
            echo "x11"; return
        done
    fi
    has_cmd pbcopy && { echo "pbcopy"; return; }
    echo "osc52"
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
    local label="$1" cmd="$2"
    if safe_timeout 1s $cmd < "$TMP"; then
        CLIP_BACKEND="$label"
    else
        if [ -z "${SSH_CONNECTION:-}${SSH_TTY:-}" ]; then
            warn "${cmd%% *} failed -- falling back to OSC52"
            copy_osc52
        fi
    fi
}

copy_wayland() {
    require_cmd wl-copy
    _copy_or_fallback "Wayland clipboard" "wl-copy"
}

copy_x11() {
    require_cmd xclip
    _copy_or_fallback "X11 clipboard" "xclip -selection clipboard"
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
    local encoded
    encoded="$(base64 -w0 < "$TMP" 2>/dev/null || base64 < "$TMP" | tr -d '\n')"
    if (( bytes > 1000000 )); then
        warn "large OSC52 payload (${bytes} bytes) -- some terminals may truncate"
    fi
    local tty
    { true >/dev/tty; } 2>/dev/null && tty=/dev/tty || tty=/dev/stderr
    if [ -n "${TMUX:-}" ]; then
        _pt="$(tmux show-options -gv allow-passthrough 2>/dev/null || true)"
        [ "$_pt" = "on" ] || { CLIP_BACKEND="OSC52-skipped"; return 0; }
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
    mkdir -p "$cache_dir"
    cp "$TMP" "$cache_dir/last"
}

# platform_label -- human-readable platform for the OK summary line
platform_label() {
    if [ -r /etc/os-release ]; then
        local id
        id="$(sed -n 's/^ID=//p' /etc/os-release | tr -d '"' | head -n1)"
        case "$id" in
            debian|ubuntu|linuxmint|pop) printf '%s\n' "Debian"; return 0 ;;
            arch|manjaro|endeavouros)     printf '%s\n' "Arch";   return 0 ;;
        esac
    fi
    case "$(uname -s 2>/dev/null)" in
        Darwin) printf '%s\n' "Mac"   ;;
        Linux)  printf '%s\n' "Linux" ;;
        *)      printf '%s\n' "local" ;;
    esac
}
