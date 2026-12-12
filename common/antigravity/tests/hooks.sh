#!/usr/bin/env bash
# Tests for Antigravity hooks: secret-guard, headless-guard-agy and the tmux-agent entry.
set -euo pipefail

REPO=$(readlink -f "$(dirname "$0")/../../..")
SECRET_GUARD="${REPO}/common/antigravity/hooks/secret-guard"
HEADLESS_GUARD="${REPO}/common/antigravity/hooks/headless-guard-agy"

TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT

fail=0
assert_decision() {
  local label="$1" expected="$2" output="$3"
  local actual
  actual=$(python3 -c 'import json,sys; print(json.loads(sys.argv[1]).get("decision",""))' "$output")
  if [[ "$actual" == "$expected" ]]; then
    echo "ok   ${label}"
  else
    echo "FAIL ${label}: expected ${expected}, got ${actual} (${output})"
    fail=1
  fi
}

run_secret() {
  local path="$1"
  python3 -c 'import json,sys; print(json.dumps({"hookEventName":"PreToolUse","cwd":"/work","toolCall":{"name":"read_file","args":{"Path":sys.argv[1]}}}))' "$path" \
    | "$SECRET_GUARD"
}

run_headless() {
  local cmd="$1"
  python3 -c 'import json,sys; print(json.dumps({"hookEventName":"PreToolUse","cwd":"/work","toolCall":{"name":"run_command","args":{"CommandLine":sys.argv[1]}}}))' "$cmd" \
    | "$HEADLESS_GUARD" --log "${TMP}/blocks.log"
}

echo "== secret-guard"
assert_decision "blocks ~/.ssh/id_ed25519" deny "$(run_secret "${HOME}/.ssh/id_ed25519")"
assert_decision "blocks ~/.gnupg/secring.gpg" deny "$(run_secret "${HOME}/.gnupg/secring.gpg")"
assert_decision "blocks ~/.netrc" deny "$(run_secret "${HOME}/.netrc")"
assert_decision "blocks ~/.config/gh/hosts.yml" deny "$(run_secret "${HOME}/.config/gh/hosts.yml")"
assert_decision "blocks nested .env" deny "$(run_secret "/work/app/.env")"
assert_decision "blocks .env.prod.local" deny "$(run_secret "/work/app/.env.prod.local")"
assert_decision "blocks secrets dir" deny "$(run_secret "/work/deploy/secrets/api.txt")"
assert_decision "blocks pem key" deny "$(run_secret "/work/certs/server.pem")"
assert_decision "blocks credentials.json" deny "$(run_secret "/work/gcp-credentials.json")"
assert_decision "blocks secret.yaml" deny "$(run_secret "/work/app_secret.yaml")"
assert_decision "allows normal file" allow "$(run_secret "/work/README.md")"
assert_decision "allows .env.example" allow "$(run_secret "/work/.env.example")"

# Symlink pointing to a denied file must also be blocked
mkdir -p "${TMP}/secrets"
touch "${TMP}/secrets/token.txt"
ln -s "${TMP}/secrets/token.txt" "${TMP}/innocent.txt"
assert_decision "blocks symlink to secrets" deny "$(run_secret "${TMP}/innocent.txt")"

echo "== headless-guard-agy"
assert_decision "blocks claude -p" deny "$(run_headless "claude -p 'hello'")"
assert_decision "allows git status" allow "$(run_headless "git status")"

echo "== tmux-agent hooks.json entry"
HOOKS_JSON="${REPO}/common/antigravity/hooks.json"
check=$(python3 - "$HOOKS_JSON" <<'PY'
import json, sys
spec = json.load(open(sys.argv[1]))["tmux-agent"]
flat = ("SessionStart", "PreInvocation", "Stop")
grouped = {"PreToolUse": ("ask_question",), "PostToolUse": ("", "*")}
problems = []
if sorted(spec) != sorted(list(flat) + list(grouped)):
    problems.append("events: %s" % sorted(spec))
cmds = set()
pre_cmds = set()
for ev in flat:
    for h in spec.get(ev, []):
        if "matcher" in h or "hooks" in h:
            problems.append(ev + " must be a flat handler list")
        cmds.add(h.get("command"))
for ev, matchers in grouped.items():
    for g in spec.get(ev, []):
        if g.get("matcher") not in matchers:
            problems.append("%s matcher %r not in %r" % (ev, g.get("matcher"), matchers))
        for h in g.get("hooks", []):
            (pre_cmds if ev == "PreToolUse" else cmds).add(h.get("command"))
if len(cmds) != 1:
    problems.append("non-PreToolUse commands differ: %s" % cmds)
if len(pre_cmds) != 1:
    problems.append("PreToolUse commands differ: %s" % pre_cmds)
if problems:
    print("; ".join(problems))
else:
    print("ok\n%s\n%s" % (cmds.pop(), pre_cmds.pop()))
PY
)
if [[ "$check" == ok$'\n'* ]]; then
  echo "ok   tmux-agent entry shape"
  rest="${check#ok$'\n'}"
  other_cmd="${rest%%$'\n'*}"
  pre_cmd="${rest#*$'\n'}"
  # agy reads every hook's stdout as JSON: without tmux-agent, non-PreToolUse
  # prints {} and PreToolUse prints {"decision":"allow"} (agy treats {} as deny).
  mkdir -p "${TMP}/empty-bin"
  out=$(PATH="${TMP}/empty-bin" /bin/sh -c "$other_cmd" </dev/null)
  if [[ "$out" == "{}" ]]; then
    echo "ok   prints {} without tmux-agent"
  else
    echo "FAIL prints {} without tmux-agent: got '${out}'"
    fail=1
  fi
  pre_out=$(PATH="${TMP}/empty-bin" /bin/sh -c "$pre_cmd" </dev/null)
  assert_decision "PreToolUse allows without tmux-agent" allow "$pre_out"
else
  echo "FAIL tmux-agent entry shape: ${check}"
  fail=1
fi

exit "$fail"
