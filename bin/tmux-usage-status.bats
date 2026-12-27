#!/usr/bin/env bats

SCRIPT="$BATS_TEST_DIRNAME/tmux-usage-status"

setup() {
  export HOME="$BATS_TEST_TMPDIR/home"
  export MOCK_DIR="$BATS_TEST_TMPDIR/mock"
  mkdir -p "$HOME/.dotfiles/bin" "$MOCK_DIR/bin"

  # Stand-ins for the two scripts this one ties together: a quota renderer that
  # prints $USAGE and its
  # arguments, and a bar resize that records what @usage was
  # when it ran.
  cat > "$HOME/.dotfiles/bin/tmux-usage-statusline" <<'EOF'
#!/bin/sh
[ -z "$USAGE" ] || printf '%s\n' "$USAGE$*"
EOF
  cat > "$HOME/.dotfiles/bin/tmux-status-rows" <<'EOF'
#!/bin/sh
cp "$MOCK_DIR/usage" "$MOCK_DIR/usage_at_resize"
EOF
  cat > "$MOCK_DIR/bin/tmux" <<'EOF'
#!/bin/sh
# args: set-option -g @usage|@usage_medium|@usage_weekly <value>
if [ "$1 $2" = "set-option -g" ]; then printf '%s' "$4" > "$MOCK_DIR/${3#@}"; fi
EOF
  chmod +x "$HOME/.dotfiles/bin/"* "$MOCK_DIR/bin/tmux"
  PATH="$MOCK_DIR/bin:$PATH"
}

@test "stores the full, medium and weekly quota, then resizes the bar" {
  USAGE='5h (1pm) ██░ 20%' run "$SCRIPT"
  [ "$status" -eq 0 ]
  [ "$(cat "$MOCK_DIR/usage")" = "5h (1pm) ██░ 20%" ]
  [ "$(cat "$MOCK_DIR/usage_medium")" = "5h (1pm) ██░ 20%--medium" ]
  [ "$(cat "$MOCK_DIR/usage_weekly")" = "5h (1pm) ██░ 20%--weekly" ]
  [ "$(cat "$MOCK_DIR/usage_at_resize")" = "5h (1pm) ██░ 20%" ]
}

@test "empties all three when there is no quota to show" {
  printf 'old' > "$MOCK_DIR/usage"
  USAGE='' run "$SCRIPT"
  [ "$status" -eq 0 ]
  [ ! -s "$MOCK_DIR/usage" ]
  [ ! -s "$MOCK_DIR/usage_medium" ]
  [ ! -s "$MOCK_DIR/usage_weekly" ]
}
