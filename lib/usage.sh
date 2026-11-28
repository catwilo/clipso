#!/usr/bin/env bash
# usage.sh -- help text for clipso.

usage() {
    cat <<'USAGE'
clipso -- copy local files or stdin to clipboard

usage:
  clipso <file>                     copy a local file
  clipso -                           read stdin
  echo hello | clipso               read piped stdin
  clipso --paste / -P               paste from mesh clipboard cache
  clipso --to <alias>               one-shot send to remote clipboard

remote files: use 'nya clip get <alias>:/path' (nya owns the mesh transport).

remote target management:
  clipso target set <alias>          persist default remote target
  clipso target off                  disable remote send (alias preserved)
  clipso target on                   re-enable remote send
  clipso target status               show current target config

config (in ~/.config/clipso/config):
  CLIPSO_STRIP_ANSI=0   preserve ANSI in clipboard payload (default 1: strip for paste)
  CLIPSO_NUMBERS=0      disable line numbers in tty display

flags:
  --toggle-numbers   toggle line numbers on/off
USAGE
}
