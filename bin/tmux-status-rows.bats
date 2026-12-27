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

@test "shows only the rule when there is no branch, bell, or repo data" {
  run "$SCRIPT"
  [ "$status" -eq 0 ]
  [ "$(height)" = "on" ]
}

@test "adds the branch row in a git repo" {
  has E:@footer_has_branch_row main
  run "$SCRIPT"
  [ "$status" -eq 0 ]
  [ "$(height)" = "2" ]
}

@test "adds the branch row for a pending bell outside a git repo" {
  has E:@footer_has_branch_row '🔔 api'
  run "$SCRIPT"
  [ "$status" -eq 0 ]
  [ "$(height)" = "2" ]
}

@test "adds one row for either the branch PR or the repo health" {
  has E:@footer_has_branch_row main
  has @repo_pr
  run "$SCRIPT"
  [ "$(height)" = "3" ]
  rm "$MOCK_DIR/value_@repo_pr"
  has @branch_pr
  run "$SCRIPT"
  [ "$(height)" = "3" ]
}

@test "shows all four rows with both a branch PR and repo health" {
  has E:@footer_has_branch_row main
  has @branch_pr
  has @repo_pr
  run "$SCRIPT"
  [ "$(height)" = "4" ]
}

@test "leaves no gap for the branch row in a linked worktree with no bell" {
  has @repo_pr
  run "$SCRIPT"
  [ "$(height)" = "2" ]
  has @branch_pr
  run "$SCRIPT"
  [ "$(height)" = "3" ]
}

@test "leaves the hidden bar alone in tree mode" {
  has E:@footer_has_branch_row main
  has pane_mode tree-mode
  run "$SCRIPT"
  [ "$status" -eq 0 ]
  [ ! -e "$MOCK_DIR/status" ]
}
