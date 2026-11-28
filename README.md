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
the play-confirm rotation counter. Safe to run at any time; running
clipso in a parent shell keeps its own temp files (the 5-minute guard
protects live runs).

## Confirmation sounds

`play-confirm` plays the confirmation WAVs. Installed as a command
(symlinked into `PATH`), it works with no arguments or with an explicit
selector:

    play-confirm             play the next WAV in the rotation (1, 2, 3, ...)
    play-confirm 2           play 2.wav directly, bypassing the rotation
    play-confirm repeated    play specials/repeated.wav

The rotation advances a counter stored in `.last` next to the WAVs. `N`
and `name` invocations leave the counter untouched. Unknown selectors
warn and exit 0 without playing anything. On non-Termux hosts it is a
silent no-op. Every call runs in the background and never blocks the
shell.

### Player selection

The player is not hardcoded; it is probed and cached.

Order of preference: `play-audio` (Termux AudioTrack wrapper), `paplay`
(PulseAudio client), `play` (SoX), `aplay` (ALSA), `mpv`. The chosen
player is resolved once per environment change and stored in
`${XDG_CACHE_HOME:-$HOME/.cache}/clipso/player`.

"Usable" is not the same as "present on PATH". `paplay` exists on Termux
but fails with "Connection refused" because the PulseAudio daemon does
not expose a native socket to the unprivileged user; the probe for
`paplay` runs `pactl info` first and rejects it if the daemon is not
reachable. `play-audio` needs no probe: its only requirement is presence.

Every attempt writes the player's own stdout/stderr to
`${XDG_CACHE_HOME:-$HOME/.cache}/clipso/player.log`, truncated on each
launch. The happy path leaves the terminal silent and the log empty. If
no candidate is usable, `play-confirm` prints a per-candidate diagnosis
(not present / present but unusable) and the log path, then returns 0.

Resolution order for an argument `X`:

    1. `X` matches `specials/...`  -> play specials/<X-without-prefix>
    2. `X` exists as `X.wav`       -> play it (numeric path)
    3. `X` exists as `specials/X.wav` -> play it (name path)
    4. otherwise                   -> warn, exit 0, play nothing

So a special named `2` is reachable as `play-confirm specials/2`, and a
numerically-named selector without a matching WAV falls back to the
specials directory instead of erroring.

`CLIP_ENV` is autodetected when the command is invoked directly; the
symlink is resolved with `readlink -f` before locating the modules.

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

The suite covers the main copy flow (local, stdin, remote, --to,
clipboard retry), reset behavior (orphan sweep, play-confirm counter),
and play-confirm rotation. pty capture, history and the repeat guard
live in the `pty` tool.

## Dependencies

Checked by `install.sh` with actionable warnings (missing pieces never
abort the install -- clipso degrades gracefully):

- `termux-clipboard-set` (Termux only) -- `pkg install termux-api`.
  Without it, clipboard falls back to OSC52.
- `miau-dio` -- renders confirmation sounds. Without it, clipso is
  silent (behavior unchanged, no audio feedback).
