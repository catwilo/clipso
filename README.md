# clipso

Copy local files, remote files, or stdin to the clipboard. Detects the
environment and picks the right backend, with OSC52 as the universal
fallback for SSH and headless sessions.

Targets: Termux (ARM64, non-root), Debian, Arch Linux.
Backends: `termux-clipboard-set`, `wl-copy` (Wayland), `xclip` (X11),
OSC52 escape sequence (SSH/tmux/screen/headless).

## Usage

    clipso <file>                  copy a local file
    clipso user@host:/path/file    copy a remote file over SSH
    clipso -p 2222 user@host:/f    remote with a custom SSH port
    clipso -                       read stdin
    echo hello | clipso            read piped stdin

Output is printed to the terminal with numbered lines, followed by
`[OK]` confirming the backend and byte count.

To preserve native command output and still copy it:

    { some-cmd; } 2>&1 | tee /dev/tty | clipso

Payloads larger than 3000 lines are copied as-is with a single warning
showing the line count and size. No paging, no prompt.

## SSH dual-clipboard

When run inside an SSH session, clipso copies to the server local
clipboard (if a backend is available) and also mirrors to the client
terminal via OSC52, so the content lands wherever you are.
Headless servers use OSC52 only.

## Environment

- `NO_COLOR` — disable colored output (also auto-disabled when stderr
  is not a TTY).
- `TMUX` / `STY` — detected automatically for OSC52 passthrough.

## Reset

    clipso reset

Sweeps orphan temp files older than 5 minutes from `$TMPDIR` and clears
the counter through the standalone `play-confirm reset` command when it is
installed. Safe to run at any time; running clipso in a parent shell keeps its
own temp files (the 5-minute guard protects live runs).

## Confirmation sounds

Confirmation playback is provided by the separate `play-confirm` repo. When
that command is installed, Clipso sources `play-confirm.sh` from `PATH` and
calls `_play_confirm` after a successful copy. If it is missing, clipboard
copy still works without sound. `clipso/install.sh` installs the neighboring
`play-confirm` checkout when available. Its own `install.sh` adds the
`play-confirm` command and `play-confirm.sh` source entry point to PATH.

See the play-confirm repo for installation, WAV generation, audio player
selection, diagnostics and direct CLI usage.

### Control-sequence stripping

Terminal output carries two kinds of control bytes: SGR colors (that we
want to keep for display) and terminal replies (OSC background color,
CPR cursor reports) that the shell's terminal returns when probed. The
two are handled separately:

- `strip_display <file>` -- removes cursor/erase CSI, OSC replies and CPR
  reports, but **keeps SGR colors**. Used on the log before painting the
  numbered payload to the screen, so the display stays readable.
- `strip_control <file>` -- calls `strip_display` and then removes SGR too.
  Used on the payload that reaches the clipboard, so a paste has no ANSI
  bytes at all.

Any new strip of terminal noise must decide which of these two callers it
serves. Do not merge them -- a single function would either leave colors
in the clipboard or kill them on the screen.

## Tests

The regression suite runs on BATS-core and lives in `tests/`:

    bash tests/run.sh

The suite covers the main copy flow, optional play-confirm integration,
clipboard retry and reset delegation. Audio rotation and player behavior are
tested in the play-confirm repo. pty capture, history and the repeat guard live
in the `pty` tool.

## Dependencies

Checked by `install.sh` with actionable warnings (missing pieces never
abort the install -- clipso degrades gracefully):

- `termux-clipboard-set` (Termux only) -- `pkg install termux-api`.
  Without it, clipboard falls back to OSC52.
- `play-confirm` (optional) -- provides confirmation audio. Missing it never
  prevents Clipso from copying to the clipboard.
