#!/usr/bin/env bats

bats_require_minimum_version 1.5.0

SCRIPT="$BATS_TEST_DIRNAME/tmux-usage-statusline"
NOW=1800000000
HOUR=3600
DAY=86400

setup() {
  export HOME="$BATS_TEST_TMPDIR/home"
  mkdir -p "$HOME/.claude" "$HOME/.local/bin" "$BATS_TEST_TMPDIR/stubs"
  printf '#!/bin/sh\n' > "$HOME/.local/bin/claude"
  # Freezes the clock, and stands in for BSD date's `-r <epoch>`, which GNU
  # date reads as a file name.
  cat > "$BATS_TEST_TMPDIR/stubs/date" <<EOF
#!/bin/sh
case "\$*" in
  +%s) echo $NOW ;;
  *+%M) echo 30 ;;
  *+%a) echo Wed ;;
  *) echo 1:30PM ;;
esac
EOF
  chmod +x "$HOME/.local/bin/claude" "$BATS_TEST_TMPDIR/stubs/date"
  PATH="$BATS_TEST_TMPDIR/stubs:$PATH"
}

# cache <5h used%> <seconds until 5h reset> <7d used%> <seconds until 7d reset>
cache() {
  printf '{"five_hour":{"used_percentage":%s,"resets_at":%s},"seven_day":{"used_percentage":%s,"resets_at":%s}}' \
    "$1" "$((NOW + $2))" "$3" "$((NOW + $4))" > "$HOME/.claude/.usage-cache.json"
}

# Runs the script and strips tmux style tags, leaving the visible text.
visible() {
  "$SCRIPT" "$@" | sed 's/#\[[^]]*\]//g'
}

@test "prints nothing without a cache" {
  run "$SCRIPT"
  [ "$status" -eq 0 ]
  [ -z "$output" ]
}

@test "marks the middle of the bar halfway through each window" {
  cache 20 $((5 * HOUR / 2)) 70 $((7 * DAY / 2))
  run visible
  [ "$output" = "5h ██░░░│░░░░░ 20% 1:30pm · 7d █████│██░░░ 70% Wed 1:30pm" ]
}

@test "marks the start of the bar when a window has just begun" {
  cache 0 $((5 * HOUR)) 0 $((7 * DAY))
  run visible
  [ "$output" = "5h │░░░░░░░░░░ 0% 1:30pm · 7d │░░░░░░░░░░ 0% Wed 1:30pm" ]
}

@test "marks the end of the bar when a window is about to reset" {
  cache 100 0 30 0
  run visible
  [ "$output" = "5h ██████████│ 100% 1:30pm · 7d ███░░░░░░░│ 30% Wed 1:30pm" ]
}

@test "never shows usage past the marker while it is below the pace" {
  # 41% used, 44% of the 5h window elapsed
  cache 41 $((5 * HOUR * 56 / 100)) 0 $((7 * DAY))
  run visible
  [[ "$output" == "5h ████▒│░░░░░ 41% 1:30pm"* ]]
}

@test "keeps the marker inside the bar when a reset is further away than the window" {
  cache 10 $((6 * HOUR)) 10 $((8 * DAY))
  run visible
  [ "$output" = "5h │█░░░░░░░░░ 10% 1:30pm · 7d │█░░░░░░░░░ 10% Wed 1:30pm" ]
}

@test "draws the marker in the default color and the cells in the severity color" {
  cache 75 $((5 * HOUR / 2)) 0 $((7 * DAY))
  run "$SCRIPT"
  [[ "$output" == *"#[fg=colour3]█████#[default]│#[fg=colour3]██▒░░#[default] 75%"* ]]
}

@test "shows no 5h bar or marker once the 5h window has reset" {
  cache 20 -60 50 $((7 * DAY / 2))
  run visible
  [ "$output" = "no current session · 7d █████│░░░░░ 50% Wed 1:30pm" ]
}

@test "leaves out the labels with --medium" {
  cache 20 $((5 * HOUR / 2)) 70 $((7 * DAY / 2))
  run visible --medium
  [ "$output" = "██░░░│░░░░░ 20% 1:30pm · █████│██░░░ 70% Wed 1:30pm" ]
}

@test "says there is no current session with --medium too" {
  cache 20 -60 50 $((7 * DAY / 2))
  run visible --medium
  [ "$output" = "no current session · █████│░░░░░ 50% Wed 1:30pm" ]
}

@test "turns yellow at 60% and red at 80%" {
  for expected in "59 colour2" "60 colour3" "79 colour3" "80 colour1"; do
    cache "${expected% *}" $((5 * HOUR / 2)) 0 $((7 * DAY))
    run "$SCRIPT"
    # `|| return 1`: bash 3.2 (macOS) doesn't stop on a failing [[ ]] mid-test
    [[ "$output" == "5h #[fg=${expected#* }]"* ]] || return 1
  done
}

@test "shades the last used cell while at most half of it is used" {
  for expected in "0 ░░░░░░░░░░" "1 ▒░░░░░░░░░" "80 ████████░░" "81 ████████▒░" "85 ████████▒░" "86 █████████░" "95 █████████▒" "96 ██████████"; do
    cache "${expected% *}" 0 0 $((7 * DAY))
    run visible
    [[ "$output" == "5h ${expected#* }│ "* ]] || return 1
  done
}
