#!/usr/bin/env bash
# The guard refuses commands that start a headless claude, and only those. Not deployed.
set -euo pipefail
cd "$(dirname "$(readlink -f "$0")")/.."

failed=0

# expect CODE COMMAND: the guard exits CODE for COMMAND.
expect() {
  local rc=0
  jq -n --arg c "$2" '{tool_input: {command: $c}}' | hooks/headless-guard 2>/dev/null || rc=$?
  if [[ "$rc" != "$1" ]]; then
    printf 'exit %s, expected %s: %s\n' "$rc" "$1" "$2"
    failed=1
  fi
}

while IFS= read -r line; do
  expect 2 "$(printf '%b' "$line")"
done <<'CASES'
claude -p hi
claude --print hi
cd x && claude -p hi
env -u CLAUDECODE claude --model haiku -p 'x'
~/.local/bin/claude -p x
timeout 60 claude -p x
echo hi | claude -p
out=$(claude -p x)
out="$(cat f | claude --model haiku -p x)"
echo `claude -p x`
for i in 1 2; do claude -p x; done
bash -c 'claude -p x'
eval claude -p x
nohup claude -p x &
claude --model x 2>&1 -p hi
claude \\\n  -p 'x'
A=1 claude --output-format json -p x
ls\nclaude -p "x"
# don't stop\nclaude -p x
xargs -I{} claude -p {}
tmux new-window -d 'claude -p x'
tmux -L a new-session -d claude --model x -p y
tmux send-keys -t 1 'cd x && claude -p y' Enter
tmux-agent start -- claude -p x
systemd-run --user claude -p x
bash <<END\nclaude -p x\nEND
CASES

while IFS= read -r line; do
  expect 0 "$(printf '%b' "$line")"
done <<'CASES'
ls -p
claude --version
claude --permission-mode plan
claude --plugin-dir x
claude mcp add x -- npx -p pkg
claude mcp list
grep 'claude -p' f
grep -rn "claude -p" .
echo claude -p
git commit -m 'ban claude -p'
git commit -m 'ban $(claude -p x)'
git commit -m "line\nclaude -p"
cat > r.sh <<END\nclaude -p x\nEND
claude --help | grep -p x
mkdir -p claude
tmux new-window -n claude -d vim
tmux new-window -d claude --model x
tmux-agent run claude --resume x
tmux-agent list --json
CASES

# The prompt of a claude that a claude started. A fake /proc, as this suite's own
# process can have a claude above it.
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT

# process PID PPID COMM EXE [ENV]: one with a terminal. Its arguments and its
# output are ARGS and OUT, when set.
process() {
  mkdir -p "$TMP/$1/fd"
  printf '%s\0' "$3" ${ARGS:+"$ARGS"} >"$TMP/$1/cmdline"
  ln -s /dev/pts/1 "$TMP/$1/fd/0"
  ln -s "${OUT:-/dev/pts/1}" "$TMP/$1/fd/1"
  printf '%s (%s) S %s 0 0\n' "$1" "$3" "$2" >"$TMP/$1/stat"
  printf '%s\n' "$3" >"$TMP/$1/comm"
  ln -s "$4" "$TMP/$1/exe"
  printf 'HOME=/x\0%s\0' "${5:-}" >"$TMP/$1/environ"
}

# nested BOOL PID WHAT: the claude above PID was started by a claude, or not.
nested() {
  if [[ "$(python3 - "$TMP" "$2" <<'PY'
import importlib.machinery, importlib.util, sys
sys.dont_write_bytecode = True
loader = importlib.machinery.SourceFileLoader("guard", "hooks/headless-guard")
guard = importlib.util.module_from_spec(importlib.util.spec_from_loader("guard", loader))
loader.exec_module(guard)
print(guard.started_by_claude(int(sys.argv[2]), sys.argv[1]))
PY
  )" != "$1" ]]; then
    printf 'expected nested %s: %s\n' "$1" "$3"
    failed=1
  fi
}

V=/home/x/.local/share/claude/versions/2.1.334
process 10 1 'tmux: server' /usr/bin/tmux
process 11 10 zsh /usr/bin/zsh
process 12 11 claude "$V"
process 13 12 sh /usr/bin/sh
nested False 13 'a session in a terminal'
process 20 12 'python3 (wt) x' /usr/bin/python3
ARGS=-p process 21 20 claude "$V"
process 22 21 sh /usr/bin/sh
nested True 22 'a script of an agent'
ARGS=-p process 23 20 2.1.334 "$V"
nested True 23 'the same, by its versioned path'
process 24 20 claude "$V"
nested False 24 'an interactive session below another'
OUT='pipe:[1]' process 25 20 claude "$V"
nested True 25 'no -p, its output a pipe'
process 30 1 python3 /usr/bin/python3 CLAUDECODE=1
ARGS=-p process 31 30 claude "$V" CLAUDECODE=1
nested True 31 'a script that outlived its shell'
process 60 10 tmux-agent /home/x/.local/bin/tmux-agent
printf 'claude\0run\0claude\0' >"$TMP/60/cmdline"
ARGS=-p process 61 60 claude "$V"
nested False 61 'a handoff, below the launcher whose argv[0] is claude'
process 40 1 python3 /usr/bin/python3
ARGS=-p process 41 40 claude "$V"
nested False 41 'a program of the desktop'
process 50 30 sh /usr/bin/sh CLAUDECODE=1
nested False 50 'no claude at all'

# The block is JSON on stdout, from a claude below another.
cp "$(command -v bash)" "$TMP/claude"
cat >"$TMP/inner" <<'SH'
hooks/headless-guard <<<'{"hook_event_name":"UserPromptSubmit"}'
true
SH
out=$("$TMP/claude" -c "'$TMP/claude' '$TMP/inner'; true")
if [[ "$(jq -r .decision <<<"$out")" != block ]]; then
  printf 'the prompt of a nested claude passed\n'
  failed=1
fi

exit "$failed"
