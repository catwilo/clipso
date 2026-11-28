#!/usr/bin/env bats
# reset.bats -- orphan sweep and play-confirm rotation reset.

load helpers

setup() { setup_env; }

@test "reset sweeps orphans older than 5 minutes" {
    old="$TMPDIR/clipso-cmd.OLD001"
    touch "$old"
    touch -d '10 minutes ago' "$old" 2>/dev/null || touch -t 202001010000 "$old"
    run bash "$CLIPSO" reset
    [ "$status" -eq 0 ]
    [ ! -f "$old" ]
}

@test "reset preserves orphans newer than 5 minutes" {
    fresh="$TMPDIR/clipso-run-log.NEW001"
    touch "$fresh"
    run bash "$CLIPSO" reset
    [ "$status" -eq 0 ]
    [ -f "$fresh" ]
}

@test "reset sweeps clipso-kb orphans" {
    f="$TMPDIR/clipso-kb.OLD001"
    touch "$f"
    touch -d '10 minutes ago' "$f" 2>/dev/null || touch -t 202001010000 "$f"
    run bash "$CLIPSO" reset
    [ "$status" -eq 0 ]
    [ ! -f "$f" ]
}

@test "reset clears the play-confirm rotation counter (.last)" {
    sounds="$XDG_CONFIG_HOME/clipso/sounds"
    mkdir -p "$sounds"
    printf '2\n' > "$sounds/.last"
    run bash "$CLIPSO" reset
    [ "$status" -eq 0 ]
    [ ! -f "$sounds/.last" ]
}

@test "reset only matches clipso mktemp patterns" {
    unrelated="$TMPDIR/some-other-tool.ABCDEF"
    touch "$unrelated"
    touch -d '10 minutes ago' "$unrelated" 2>/dev/null || touch -t 202001010000 "$unrelated"
    run bash "$CLIPSO" reset
    [ "$status" -eq 0 ]
    [ -f "$unrelated" ]
}
