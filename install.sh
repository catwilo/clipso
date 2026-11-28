#!/usr/bin/env bash
# clipso/install.sh — idempotent installer (symlink, never copy)
#
# usage:
#   bash install.sh          install
#
# PHILOSOPHY (toolkit standard): SYMLINK into the repo, never copy. The
# installed clipso is a symlink to clipso.sh; a `git pull` updates it with
# no reinstall. Sounds (WAV) are generated into the clipso config dir by
# sounds/generate.sh; they are not part of the repo.
#
# This installer only links and wires PATH. Tests live in tests/run.sh;
# verification is "clipso runs", which the installer checks at the end.

set -Eeuo pipefail

if [ -t 2 ] && [ -z "${NO_COLOR:-}" ]; then
    RED='\033[0;31m' YELLOW='\033[1;33m' GREEN='\033[0;32m' RESET='\033[0m'
else
    RED='' YELLOW='' GREEN='' RESET=''
fi
ok()   { printf "${GREEN}[OK]${RESET}    %s\n" "$*" >&2; }
warn() { printf "${YELLOW}[WARN]${RESET}  %s\n" "$*" >&2; }
die()  { printf "${RED}[ERROR]${RESET} %s\n" "$*" >&2; exit 1; }

_self="${BASH_SOURCE[0]}"
if _real="$(readlink -f "$_self" 2>/dev/null)" && [ -n "$_real" ]; then
    _self="$_real"
else
    while [ -L "$_self" ]; do
        _link="$(readlink "$_self")"
        case "$_link" in /*) _self="$_link" ;; *) _self="$(dirname "$_self")/$_link" ;; esac
    done
fi
SCRIPT_DIR="$(cd "$(dirname "$_self")" && pwd -P)"
CLIPSO_SH="$SCRIPT_DIR/clipso.sh"
PLAY_CONFIRM="$SCRIPT_DIR/play-confirm.sh"

[ -f "$CLIPSO_SH" ] || die "clipso.sh not found at $CLIPSO_SH"
[ -f "$PLAY_CONFIRM" ] || die "play-confirm.sh not found at $PLAY_CONFIRM"
chmod +x "$CLIPSO_SH" "$PLAY_CONFIRM"

# Dependency checks -- warn with an actionable command. Missing pieces never
# abort the install: clipso degrades gracefully (OSC52, silent guard).
if [ -n "${PREFIX:-}" ] && ! command -v termux-clipboard-set >/dev/null 2>&1; then
    warn "termux-clipboard-set missing -- clipboard will fall back to OSC52 only"
    warn "  install it with:  pkg install termux-api"
fi
if ! command -v miau-dio >/dev/null 2>&1; then
    warn "miau-dio missing -- confirmation sounds cannot render"
    warn "  install it from the unix-toolkit-tools registry:  ut install miau-dio"
fi

if [ -n "${PREFIX:-}" ] && [ -d "${PREFIX}/bin" ]; then
    BINDIR="${PREFIX}/bin"
elif [ -d "$HOME/.local/bin" ] || mkdir -p "$HOME/.local/bin" 2>/dev/null; then
    BINDIR="$HOME/.local/bin"
else
    die "no writable bin dir found"
fi

_link() {
    local src="$1" dst="$2"
    ln -sfn "$src" "$dst"
    ok "linked $dst -> $src"
}

_link "$CLIPSO_SH" "$BINDIR/clipso"
_link "$PLAY_CONFIRM" "$BINDIR/play-confirm"
_link "$PLAY_CONFIRM" "$BINDIR/play-confirm.sh"

# Clear stale copies in ~/.local/bin when BINDIR is elsewhere; a copy there
# would shadow the link when ~/.local/bin precedes $PREFIX/bin in PATH.
if [ "$BINDIR" != "$HOME/.local/bin" ] && [ -d "$HOME/.local/bin" ]; then
    for _n in clipso play-confirm play-confirm.sh; do
        if [ -e "$HOME/.local/bin/$_n" ] && [ ! -L "$HOME/.local/bin/$_n" ]; then
            rm -f "$HOME/.local/bin/$_n"
            ok "removed stale copy $HOME/.local/bin/$_n"
        fi
    done
fi

# Generate confirmation sounds (idempotent; safe to re-run).
if [ -f "$SCRIPT_DIR/sounds/generate.sh" ]; then
    bash "$SCRIPT_DIR/sounds/generate.sh" || warn "sound generation reported issues"
fi

_BEG='# >>> clipso >>>'
_END='# <<< clipso <<<'

_wire_rc() {
    local rc="$1"
    [ -f "$rc" ] || return 0
    [ -L "$rc" ] && warn "$(basename "$rc") is a symlink to versioned dotfile -- skipping PATH inject" && return 0
    local tmp
    tmp="$(mktemp "${TMPDIR:-/tmp}/clipso-rc.XXXXXX")"
    awk -v b="$_BEG" -v e="$_END" '
        $0==b {skip=1} skip && $0==e {skip=0; next} !skip {print}
    ' "$rc" > "$tmp"
    {
        cat "$tmp"
        printf '%s\n' "$_BEG"
        printf 'case ":$PATH:" in *":%s:"*) ;; *) export PATH="%s:$PATH";; esac\n' "$BINDIR" "$BINDIR"
        printf '%s\n' "$_END"
    } > "$rc"
    rm -f "$tmp"
    ok "wired $rc"
}

_wire_rc "$HOME/.zshrc"
[ -f "$HOME/.bashrc" ] && _wire_rc "$HOME/.bashrc"

if ! "$BINDIR/clipso" --help >/dev/null 2>&1; then
    die "post-install check FAILED -- clipso could not run from $BINDIR"
fi
ok "post-install check passed (clipso runs standalone)"

ok "done -- reload shell:"
printf '  source ~/.zshrc\n'
