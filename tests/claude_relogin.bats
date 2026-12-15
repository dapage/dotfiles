#!/usr/bin/env bats
#
# Tests for claude-relogin: bin/claude-relogin (runs on the laptop) and
# share/claude-relogin-server (copied to the code server and run there over SSH).
# Both scripts are sourceable, so functions are exercised directly with
# external commands (ssh, open, xdg-open) stubbed on PATH.

setup() {
  REPO_ROOT="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"
  CLIENT="$REPO_ROOT/bin/claude-relogin"
  SERVER="$REPO_ROOT/share/claude-relogin-server"
  TEST_TMP="$(mktemp -d)"
  STUB_BIN="$TEST_TMP/bin"
  mkdir -p "$STUB_BIN"
}

teardown() {
  rm -rf "$TEST_TMP"
}

# --- C1: layout ---

@test "C1.a: bin/claude-relogin exists and is executable" {
  [ -x "$CLIENT" ]
}

@test "C1.b: share/claude-relogin-server exists and is executable" {
  [ -x "$SERVER" ]
}

@test "C1.c: claude-relogin alias delegates to bin/claude-relogin" {
  grep -qE '^alias claude-relogin="\$HOME/\.dotfiles/bin/claude-relogin"' "$REPO_ROOT/.aliases"
}

@test "C1.d: .zshrc does not add ~/.local/bin to PATH for claude-relogin" {
  # The alias replaces the one-off ~/.local/bin install; PATH edits belong in .exports.
  run grep -n 'claude-relogin' "$REPO_ROOT/.zshrc"
  [ "$status" -ne 0 ]
}

# --- C2: login-link extraction (the bug this tool exists for) ---
# The login URL wraps across lines inside tmux. Copying it by hand dropped
# pieces and the code exchange failed with an OAuth error.

@test "C2.a: rejoins a login link wrapped across lines, ending at 'Hold Shift'" {
  source "$SERVER"
  local pane
  pane=$(cat <<'EOF'
  Pulling from https://hub.docker.com/r/library/thing
   Login
   Browser didn't open? Use the url below to sign in (c to copy)
https://claude.com/cai/oauth/authorize?code=true&client_id=abc&response_type=code&scope=
org%3Acreate_api_key+user%3Aprofile+user%3Ainference&code_challenge=Rchz96n-b1Z
olOv5ucv1mg957&code_challenge_method=S256&state=z5IxwhYNjP-9Ov6Cd
   Hold Shift (Option in iTerm2, Fn in Terminal.app) while selecting to use your terminal's native copy
   Paste code here if prompted >
EOF
)
  run extract_login_url <<<"$pane"
  [ "$status" -eq 0 ]
  [ "$output" = "https://claude.com/cai/oauth/authorize?code=true&client_id=abc&response_type=code&scope=org%3Acreate_api_key+user%3Aprofile+user%3Ainference&code_challenge=Rchz96n-b1ZolOv5ucv1mg957&code_challenge_method=S256&state=z5IxwhYNjP-9Ov6Cd" ]
}

@test "C2.b: rejoins a link that ends right before 'Paste code here'" {
  source "$SERVER"
  local pane
  pane=$(cat <<'EOF'
 https://claude.com/cai/oauth/authorize?code=true&client_id=abc&scope=user%3Ainference
 &code_challenge=XUbA&code_challenge_method=S256&state=BwL574
  Paste code here if prompted >
  Esc to cancel
EOF
)
  run extract_login_url <<<"$pane"
  [ "$status" -eq 0 ]
  [ "$output" = "https://claude.com/cai/oauth/authorize?code=true&client_id=abc&scope=user%3Ainference&code_challenge=XUbA&code_challenge_method=S256&state=BwL574" ]
}

@test "C2.c: fails when there is no complete login link (no state=)" {
  source "$SERVER"
  run extract_login_url <<<"https://claude.com/cai/oauth/authorize?code=true&client_id=abc"
  [ "$status" -ne 0 ]
}

# --- C3: opening the link works across OSes ---

@test "C3.a: open_url uses 'open' when it exists (macOS)" {
  printf '#!/bin/sh\necho "open $*" >> "%s/calls"\n' "$TEST_TMP" > "$STUB_BIN/open"
  chmod +x "$STUB_BIN/open"
  source "$CLIENT"
  PATH="$STUB_BIN:/usr/bin:/bin" open_url "https://example.test/x"
  grep -q '^open https://example.test/x$' "$TEST_TMP/calls"
}

@test "C3.b: open_url falls back to 'xdg-open' (Linux)" {
  printf '#!/bin/sh\necho "xdg-open $*" >> "%s/calls"\n' "$TEST_TMP" > "$STUB_BIN/xdg-open"
  chmod +x "$STUB_BIN/xdg-open"
  source "$CLIENT"
  PATH="$STUB_BIN" open_url "https://example.test/x"
  grep -q '^xdg-open https://example.test/x$' "$TEST_TMP/calls"
}

@test "C3.c: open_url returns non-zero when no opener exists" {
  source "$CLIENT"
  PATH="$STUB_BIN" run open_url "https://example.test/x"
  [ "$status" -ne 0 ]
}

# --- C4: server half is kept in sync, so a container rebuild doesn't break it ---

make_ssh_stub() {
  # Remote ~/.local/bin/claude-relogin content comes from $TEST_TMP/remote (absent = missing).
  cat > "$STUB_BIN/ssh" <<EOF
#!/bin/bash
cmd="\${@: -1}"
echo "\$cmd" >> "$TEST_TMP/ssh_calls"
case "\$cmd" in
  cat\ *claude-relogin*) [ -f "$TEST_TMP/remote" ] && cat "$TEST_TMP/remote" ;;
  *'cat >'*) cat > "$TEST_TMP/pushed" ;;
esac
exit 0
EOF
  chmod +x "$STUB_BIN/ssh"
}

@test "C4.a: sync_server_script pushes the server script when it is missing" {
  make_ssh_stub
  source "$CLIENT"
  PATH="$STUB_BIN:$PATH" sync_server_script
  cmp -s "$TEST_TMP/pushed" "$SERVER"
}

@test "C4.b: sync_server_script pushes when the remote copy is out of date" {
  make_ssh_stub
  echo "old version" > "$TEST_TMP/remote"
  source "$CLIENT"
  PATH="$STUB_BIN:$PATH" sync_server_script
  cmp -s "$TEST_TMP/pushed" "$SERVER"
}

@test "C4.c: sync_server_script does not push when the remote copy matches" {
  make_ssh_stub
  cp "$SERVER" "$TEST_TMP/remote"
  source "$CLIENT"
  PATH="$STUB_BIN:$PATH" sync_server_script
  [ ! -e "$TEST_TMP/pushed" ]
}

# --- C5: host is configurable ---

@test "C5: CLAUDE_HOST overrides the default host" {
  CLAUDE_HOST=someone@example.test source "$CLIENT"
  [ "$HOST" = "someone@example.test" ]
}
