#!/usr/bin/env bash
# usage.sh -- help text for clipso.

usage() {
    cat <<'USAGE'
clipso -- copy local files, remote files, or stdin to clipboard

usage:
  clipso <file>                     copy a local file
  clipso user@host:/path/file        copy a remote file over SSH
  clipso -p <port> user@host:/file   remote with a custom SSH port
  clipso -                           read stdin
  echo hello | clipso               read piped stdin
  clipso --paste / -P               paste from mesh clipboard cache
  clipso show <hash>                show command + output for a recorded hash
  clipso history [N]                list the N most recent recorded runs (default 20)
  clipso --to <alias>               one-shot send to remote clipboard

remote target management:
  clipso target set <alias>          persist default remote target
  clipso target off                  disable remote send (alias preserved)
  clipso target on                   re-enable remote send
  clipso target status               show current target config

config (in ~/.config/clipso/config):
  CLIPSO_STRIP_ANSI=0   preserve ANSI in clipboard payload (default 1: strip for paste)
  CLIPSO_NUMBERS=0      disable line numbers in tty display
  CLIPSO_PRIVACY=0      disable sensitive-content warnings

flags:
  --toggle-numbers   toggle line numbers on/off  -p <port>  SSH port
  --repeat           internal: repeat-guard replay (used by pty_run.sh)
USAGE
}
