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
CASES

exit "$failed"
