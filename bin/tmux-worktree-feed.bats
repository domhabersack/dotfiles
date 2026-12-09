#!/usr/bin/env bats

bats_require_minimum_version 1.5.0

SCRIPT="$BATS_TEST_DIRNAME/tmux-worktree-feed"

GIT() { git -C "$REPO" -c user.name=t -c user.email=t@t -c commit.gpgsign=false "$@"; }

setup() {
  REPO="$BATS_TEST_TMPDIR/repo"
  mkdir -p "$REPO"
  git init -q --initial-branch=main "$REPO"
  : > "$REPO/f"
  GIT add f
  GIT commit -q -m init
}

@test "prints nothing outside a git work tree" {
  run sh -c "cd '$BATS_TEST_TMPDIR' && '$SCRIPT'"
  [ "$status" -eq 0 ]
  [ -z "$output" ]
}

@test "lists the main worktree plus every linked worktree" {
  GIT worktree add -q -b feature-a "$REPO/.worktrees/feature-a"
  GIT worktree add -q -b feature-b "$REPO/.worktrees/feature-b"
  run sh -c "cd '$REPO' && '$SCRIPT'"
  [ "$status" -eq 0 ]
  [ "${#lines[@]}" -eq 3 ]
}

@test "marks only the worktree matching \$PWD" {
  GIT worktree add -q -b feature-a "$REPO/.worktrees/feature-a"
  run sh -c "cd '$REPO/.worktrees/feature-a' && '$SCRIPT'"
  [ "$status" -eq 0 ]
  marked=0
  unmarked=0
  while IFS= read -r line; do
    case "$line" in
      "* "*) marked=$((marked + 1)) ;;
      "  "*) unmarked=$((unmarked + 1)) ;;
    esac
  done <<< "$output"
  [ "$marked" -eq 1 ]
  [ "$unmarked" -eq 1 ]
}

@test "a worktree path containing a space survives the delimiter round-trip" {
  GIT worktree add -q -b feature-c "$REPO/.worktrees/feature c"
  run sh -c "cd '$REPO' && '$SCRIPT'"
  [ "$status" -eq 0 ]
  [[ "$output" == *"$REPO/.worktrees/feature c"* ]]
}

@test "shows the branch name stripped of refs/heads/" {
  GIT worktree add -q -b feature-a "$REPO/.worktrees/feature-a"
  run sh -c "cd '$REPO/.worktrees/feature-a' && '$SCRIPT'"
  [ "$status" -eq 0 ]
  [[ "$output" == *"feature-a"* ]]
  [[ "$output" != *"refs/heads"* ]]
}

@test "excludes a prunable worktree (directory deleted, not yet removed)" {
  GIT worktree add -q -b feature-a "$REPO/.worktrees/feature-a"
  rm -rf "$REPO/.worktrees/feature-a"
  run sh -c "cd '$REPO' && '$SCRIPT'"
  [ "$status" -eq 0 ]
  [ "${#lines[@]}" -eq 1 ]
  [[ "$output" != *"feature-a"* ]]
}

@test "excludes a bare main worktree from the list, keeps its linked worktrees" {
  bare="$BATS_TEST_TMPDIR/bare.git"
  git clone -q --bare "$REPO" "$bare"
  git -C "$bare" worktree add -q -b feature "$BATS_TEST_TMPDIR/feature-wt"
  run sh -c "cd '$BATS_TEST_TMPDIR/feature-wt' && '$SCRIPT'"
  [ "$status" -eq 0 ]
  [ "${#lines[@]}" -eq 1 ]
  [[ "$output" == *"feature-wt"* ]]
  [[ "$output" != *"$bare"* ]]
}

@test "sorts worktrees alphabetically by branch name" {
  GIT worktree add -q -b zebra "$REPO/.worktrees/zebra"
  GIT worktree add -q -b Apple "$REPO/.worktrees/apple"
  GIT worktree add -q -b mango "$REPO/.worktrees/mango"
  run sh -c "cd '$REPO' && '$SCRIPT'"
  [ "$status" -eq 0 ]
  order=$(printf '%s\n' "$output" | cut -d "$(printf '\037')" -f1 | awk '{print ($1 == "*") ? $2 : $1}' | tr '\n' ' ')
  [ "$order" = "Apple main mango zebra " ]
}

@test "a detached row shows its path" {
  GIT worktree add -q --detach "$REPO/.worktrees/loose"
  run sh -c "cd '$REPO' && '$SCRIPT'"
  [ "$status" -eq 0 ]
  row=$(printf '%s\n' "$output" | grep '(detached)')
  [[ "$row" == *".worktrees/loose"* ]]
}

@test "a branch row shows its path too" {
  GIT worktree add -q -b feature-a "$REPO/.worktrees/feature-a"
  run sh -c "cd '$REPO' && '$SCRIPT'"
  [ "$status" -eq 0 ]
  [[ "$output" == *".worktrees/feature-a"* ]]
}

@test "lists detached worktrees after all named ones" {
  GIT worktree add -q --detach "$REPO/.worktrees/aaa-loose"
  GIT worktree add -q -b zebra "$REPO/.worktrees/zebra"
  run sh -c "cd '$REPO' && '$SCRIPT'"
  [ "$status" -eq 0 ]
  order=$(printf '%s\n' "$output" | cut -d "$(printf '\037')" -f1 | awk '{print ($1 == "*") ? $2 : $1}' | tr '\n' ' ')
  [ "$order" = "main zebra (detached) " ]
}
