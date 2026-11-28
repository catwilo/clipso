#!/usr/bin/env bash
# input.sh -- input detection and read (stdin | local file).
# Remote reads (user@host:/path) are NOT clipso's job: use
# `nya clip get <alias>:/path` to pull a remote file into the clipboard.

# Globals set by input_read: TMP, IS_STDIN
# input_read <target> <tmp_file>
#   target: '' (stdin via pipe), '-' (stdin explicit), local file path.
input_read() {
    local target="${1:-}" tmp="$2"
    local is_stdin=false

    if [ ! -t 0 ] && [ -z "$target" ]; then is_stdin=true; fi
    if [ "$target" = "-" ]; then is_stdin=true; fi

    if [ "$is_stdin" = false ] && [ -z "$target" ]; then
        die "usage:
  clipso <file>
  clipso -
  echo hello | clipso

remote files: use 'nya clip get <alias>:/path' to pull into the clipboard"
    fi

    if [ "$is_stdin" = false ] && printf '%s' "$target" | grep -qE '^[^@]+@[^:]+:'; then
        die "remote reads are handled by nya, not clipso -- run: nya clip get <alias>:/path"
    fi

    IS_STDIN="$is_stdin"

    if [ "$is_stdin" = true ]; then
        cat > "$tmp"
    else
        [ -f "$target" ] || die "file not found: $target"
        [ -r "$target" ] || die "file not readable: $target"
        cat "$target" > "$tmp"
    fi
}
