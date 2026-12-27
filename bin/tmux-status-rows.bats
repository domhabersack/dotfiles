#!/usr/bin/env bats

SCRIPT="$BATS_TEST_DIRNAME/tmux-status-rows"

setup() {
  export MOCK_DIR="$BATS_TEST_TMPDIR/mock"
  mkdir -p "$MOCK_DIR/bin"

  # Mock tmux: one attached client, each format this script asks for served from
  # a file named after it, and the resulting `set -g status` value recorded.
  cat > "$MOCK_DIR/bin/tmux" <<'EOF'
#!/bin/sh
case "$1" in
  list-clients) echo '100 /dev/ttys001' ;;
  display-message)
    # args: display-message -p -c <client> '#{name}'
    name=${5#??}; name=${name%?}
    cat "$MOCK_DIR/value_$name" 2>/dev/null || true
    ;;
  set) printf '%s\n' "$4" > "$MOCK_DIR/status" ;;
esac
EOF
  chmod +x "$MOCK_DIR/bin/tmux"
  PATH="$MOCK_DIR/bin:$PATH"
}

# has <format-name> [value]: gives that format a non-empty value
has() {
  printf '%s\n' "${2:-something}" > "$MOCK_DIR/value_$1"
}

height() {
  cat "$MOCK_DIR/status"
}

@test "shows only the rule when there is no repo or usage data, even with a branch and a bell" {
  has @git_branch main
  has status-right
  run "$SCRIPT"
  [ "$status" -eq 0 ]
  [ "$(height)" = "on" ]
}

@test "adds one row each for repo data and usage" {
  has @repo_pr
  run "$SCRIPT"
  [ "$status" -eq 0 ]
  [ "$(height)" = "2" ]
  has @usage
  run "$SCRIPT"
  [ "$(height)" = "3" ]
  rm "$MOCK_DIR/value_@repo_pr"
  run "$SCRIPT"
  [ "$(height)" = "2" ]
}

@test "leaves the hidden bar alone in tree mode" {
  has @repo_pr
  has pane_mode tree-mode
  run "$SCRIPT"
  [ "$status" -eq 0 ]
  [ ! -e "$MOCK_DIR/status" ]
}
