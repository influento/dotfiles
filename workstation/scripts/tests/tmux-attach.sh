#!/usr/bin/env bash
# tmux-attach: a broken tmux leaves a usable terminal, a dead server comes back.
#   - a failed attach (tmux-revive or plain tmux) execs a login shell and says why
#   - exit 0 (a detach, the last session ending) closes the window: no shell
#   - a non-zero exit after MIN_RUN seconds (a lost server) retries once
# Fakes on PATH: tmux exits with $FAKE_RC; tmux-revive's Nth attach exits with
# the Nth word of $FAKE_RC, and --help prints $FAKE_HELP. SHELL is a fake that
# records how it was started. TMUX_ATTACH_MIN_RUN stands in for the 5 s: 0 makes
# every run long, 99 short. Nothing touches the real tmux server.
# Plain bash, no framework. Run from workstation/scripts: bash tests/tmux-attach.sh
# shellcheck disable=SC2016,SC2329  # each check is a string that check() evals
set -euo pipefail

ATTACH=$(readlink -f "$(dirname "$0")/../tmux-attach")

TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT
mkdir -p "$TMP/with" "$TMP/without"

printf '#!/usr/bin/env bash\necho "tmux $*" >>"$TMP_LOG"\nexit "${FAKE_RC:-0}"\n' >"$TMP/with/tmux"
cp "$TMP/with/tmux" "$TMP/without/tmux"
cat >"$TMP/with/tmux-revive" <<'FAKE'
#!/usr/bin/env bash
if [[ "$1" == --help ]]; then
  printf '%s\n' "$FAKE_HELP"
  exit 0
fi
echo "tmux-revive $*" >>"$TMP_LOG"
read -ra rcs <<<"$FAKE_RC"
n=$(grep -c '^tmux-revive' "$TMP_LOG")
exit "${rcs[n - 1]:-0}"
FAKE
printf '#!/usr/bin/env bash\necho "shell $*" >>"$TMP_LOG"\n' >"$TMP/shell"
chmod +x "$TMP/with/"* "$TMP/without/"* "$TMP/shell"

fail=0
check() {
  if eval "$2"; then
    echo "ok   $1"
  else
    echo "FAIL $1"
    sed 's/^/     /' "$TMP/log" "$TMP/err"
    fail=1
  fi
}

# run <with|without tmux-revive> <exit codes of the fakes> [min run] [help text]
run() {
  : >"$TMP/log"
  env PATH="$TMP/$1:/usr/bin:/bin" SHELL="$TMP/shell" TMP_LOG="$TMP/log" FAKE_RC="$2" \
    TMUX_ATTACH_MIN_RUN="${3:-99}" FAKE_HELP="${4:-}" \
    bash "$ATTACH" >/dev/null 2>"$TMP/err" || true
}
attaches() { grep -c '^tmux-revive' "$TMP/log"; }

run with 0
check "tmux-revive attaches" 'grep -qx "tmux-revive attach" "$TMP/log"'
check "a detach closes the window, no shell" '! grep -q "^shell" "$TMP/log"'

run with 1
check "tmux-revive fails: a login shell in the same window" 'grep -qx "shell -l" "$TMP/log"'
check "tmux-revive fails: it says why" 'grep -q "tmux-revive attach failed (exit 1)" "$TMP/err"'
check "a failure at startup is not retried" '[[ $(attaches) == 1 ]]'
check "the shell says how to restore" 'grep -q "Run tmux-attach to restore" "$TMP/err"'

run with "1 0" 0
check "a lost server: one retry, then the window closes" \
  '[[ $(attaches) == 2 ]] && ! grep -q "^shell" "$TMP/log"'
check "a lost server: it says so" 'grep -q "tmux server exited, restoring" "$TMP/err"'
check "no --reattach in the help: the retry goes without it" 'grep -qx "tmux-revive attach" <(sed -n 2p "$TMP/log")'

run with "1 0" 0 "  attach [--reattach]  land on this tty's session"
check "--reattach in the help: the retry passes it" 'grep -qx "tmux-revive attach --reattach" "$TMP/log"'

run with "1 1" 0
check "a failed retry: a login shell, no third attach" \
  '[[ $(attaches) == 2 ]] && grep -qx "shell -l" "$TMP/log"'
check "a failed retry: it says the server exited" 'grep -q "tmux server exited and the restore failed (exit 1)" "$TMP/err"'

run with 3 0
check "a hung server: a login shell at once, no retry" \
  '[[ $(attaches) == 1 ]] && grep -qx "shell -l" "$TMP/log" && grep -q "does not answer" "$TMP/err"'

run with "1 3" 0
check "a retry onto a hung server: a login shell" \
  'grep -qx "shell -l" "$TMP/log" && grep -q "does not answer" "$TMP/err"'

run without 0
check "no tmux-revive: plain tmux" 'grep -qx "tmux new-session -A -s main" "$TMP/log" && ! grep -q "^shell" "$TMP/log"'

run without 1
check "no tmux-revive, tmux fails: a login shell" 'grep -qx "shell -l" "$TMP/log" && grep -q "tmux failed" "$TMP/err"'

exit "$fail"
