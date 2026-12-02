#!/usr/bin/env bats
# main_flow.bats -- clipso.sh primary interface: local file, stdin, paste, help.

load helpers

setup() { setup_env; }

@test "clipso <file>: copies file content and caches it for paste" {
    src="$BATS_TEST_TMPDIR/data.txt"
    printf 'local-file-line-1\nlocal-file-line-2\n' > "$src"
    run bash "$CLIPSO" "$src" </dev/null
    [ "$status" -eq 0 ]
    [ -s "$CLIPBOARD_FILE" ]
    [[ "$(cat "$CLIPBOARD_FILE")" == *'local-file-line-1'* ]]
    [ "$(cat "$PLAY_CONFIRM_CALLS_FILE")" = "played" ]

    run bash "$CLIPSO" --paste
    [ "$status" -eq 0 ]
    [[ "$output" == *'local-file-line-2'* ]]
}

@test "clipso still copies successfully when optional play-confirm is absent" {
    rm -f "$BIN/play-confirm.sh" "$BIN/play-confirm"
    src="$BATS_TEST_TMPDIR/no-sound.txt"
    printf 'clipboard-without-sound\n' > "$src"
    run bash "$CLIPSO" "$src" </dev/null
    [ "$status" -eq 0 ]
    [[ "$(cat "$CLIPBOARD_FILE")" == *'clipboard-without-sound'* ]]
}

@test "clipso -: reads from stdin and caches the content" {
    printf 'stdin-payload-line\n' | bash "$CLIPSO" - >/dev/null
    [ -s "$CLIPBOARD_FILE" ]
    [[ "$(cat "$CLIPBOARD_FILE")" == *'stdin-payload-line'* ]]
}

@test "clipso --help: prints usage and exits 0" {
    run bash "$CLIPSO" --help
    [ "$status" -eq 0 ]
    [[ "$output" == *'clipso -- copy local files'* ]]
}

@test "clipso --paste with no cache: dies with actionable message" {
    run bash "$CLIPSO" --paste
    [ "$status" -ne 0 ]
    [[ "$output" == *'no clipboard cache found'* ]]
}

@test "clipso <missing file>: dies with actionable message" {
    run bash "$CLIPSO" "$BATS_TEST_TMPDIR/nope.txt" </dev/null
    [ "$status" -ne 0 ]
    [[ "$output" == *'file not found'* ]]
}

@test "clipso --paste after a copy returns the cached payload" {
    src="$BATS_TEST_TMPDIR/one.txt"
    printf 'cached-line\n' > "$src"
    run bash "$CLIPSO" "$src" </dev/null
    [ "$status" -eq 0 ]
    run bash "$CLIPSO" --paste
    [ "$status" -eq 0 ]
    [[ "$output" == *'cached-line'* ]]
}

@test "clipso --to with missing alias arg dies with actionable message" {
    run bash "$CLIPSO" --to
    [ "$status" -ne 0 ]
    [[ "$output" == *'--to requires an alias'* ]]
}

@test "large payload: copies normally and warns once with line count" {
    big="$BATS_TEST_TMPDIR/big.txt"
    awk 'BEGIN { for (i=1;i<=3500;i++) print "line " i }' > "$big"
    export CLIPSO_TTY_FILE="$BATS_TEST_TMPDIR/tty-out"
    run bash "$CLIPSO" "$big" </dev/null
    [ "$status" -eq 0 ]
    grep -q 'payload is large: 3500 lines' "$CLIPSO_TTY_FILE"
    [ -s "$CLIPBOARD_FILE" ]
    [[ "$(cat "$CLIPBOARD_FILE")" == *'line 3500'* ]]
}

@test "clipso --to <alias> <file> sends the payload via nya clip send" {
    cat > "$BIN/nya" <<'FAKE'
#!/usr/bin/env bash
printf '%s\n' "$*" >> "$NYA_CALLS_FILE"
cat >> "$NYA_PAYLOAD_FILE"
FAKE
    chmod +x "$BIN/nya"
    export NYA_CALLS_FILE="$BATS_TEST_TMPDIR/nya-calls"
    export NYA_PAYLOAD_FILE="$BATS_TEST_TMPDIR/nya-payload"
    : > "$NYA_CALLS_FILE"
    : > "$NYA_PAYLOAD_FILE"

    src="$BATS_TEST_TMPDIR/to-src.txt"
    printf 'to-alias-payload-line\n' > "$src"

    run bash "$CLIPSO" --to db2 "$src" </dev/null
    [ "$status" -eq 0 ]

    # send_to_remotes forks nya in the background; poll briefly.
    i=0
    while [ $i -lt 30 ] && [ ! -s "$NYA_CALLS_FILE" ]; do
        sleep 0.1
        i=$((i+1))
    done

    [ "$(cat "$NYA_CALLS_FILE")" = "clip send db2" ]
    grep -q 'to-alias-payload-line' "$NYA_PAYLOAD_FILE"
}

@test "termux clipboard failure: retries until the API answers" {
    cat > "$BIN/termux-clipboard-set" <<'FAKE'
#!/usr/bin/env bash
n=0
[ -f "$ATTEMPTS_FILE" ] && n="$(cat "$ATTEMPTS_FILE")"
n=$((n + 1))
printf '%s' "$n" > "$ATTEMPTS_FILE"
[ "$n" -ge 2 ] || exit 1
cat > "$CLIPBOARD_FILE"
FAKE
    chmod +x "$BIN/termux-clipboard-set"
    export ATTEMPTS_FILE="$BATS_TEST_TMPDIR/attempts"
    src="$BATS_TEST_TMPDIR/retry.txt"
    printf 'retry-line\n' > "$src"
    run bash "$CLIPSO" "$src" </dev/null
    [ "$status" -eq 0 ]
    [ "$(cat "$ATTEMPTS_FILE")" = "2" ]
    [[ "$(cat "$CLIPBOARD_FILE")" == *'retry-line'* ]]
}
