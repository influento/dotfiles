#!/usr/bin/env bash
# The guard refuses commands that run or drive a claude, and only those; it blocks
# the prompt of a claude outside the main tmux server. Not deployed.
set -euo pipefail
cd "$(dirname "$(readlink -f "$0")")/.."

failed=0
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT
GUARD=(hooks/headless-guard --log "$TMP/log")

# Scripts that commands below run, from the directory they run in.
W="$TMP/w"
mkdir -p "$W/sub"
cat >"$W/all6.sh" <<'SH'
#!/usr/bin/env bash
env -i HOME="$HOME" tmux -S "$1/s" new-session -d -s a
tmux -S "$1/s" send-keys -t a "claude --resume $2" Enter
SH
cp "$W/all6.sh" "$W/sub/run.sh"
cat >"$W/indirect.sh" <<'SH'
#!/usr/bin/env bash
c=claude
"$c" --resume x
SH
cat >"$W/drive.py" <<'PY'
import subprocess
subprocess.Popen(["claude"])
PY
# The program's name in a list of its own lines, as gtk-widgets' translate has it.
cat >"$W/multi.py" <<'PY'
import subprocess
subprocess.run(
    [
        "claude",
        "--model",
        "haiku",
    ]
)
PY
cat >"$W/escape.sh" <<'SH'
#!/usr/bin/env bash
export CLAUDE_SCRIPTED_OK=1
SH
cat >"$W/plain.sh" <<'SH'
#!/usr/bin/env bash
# claude -p in a comment
mkdir -p ~/.claude/hooks
command -v claude && claude --version
claude() { :; }
case "$1" in
  claude) echo "the agent is claude" ;;
esac
SH
# The same, in a script that is not workbench.
cat >"$W/window.sh" <<'SH'
#!/usr/bin/env bash
cmd="cd $1 && claude --agent wb-worker"
tmux send-keys -t "$w" "$cmd" Enter
SH
# A quoted ( in $(...), which the parse loses, then a string with claude.
cat >"$W/quotes.sh" <<'SH'
#!/usr/bin/env bash
check "one" test "$(grep -c 'Edit(/x' f)" -eq 1
run "start" 0 "&& claude --agent wb-worker 'Work the item $id'\$" "$WB" start "$id"
check "no run" test "$(runs)" -eq "$merged_runs"
SH
# An array of a command's words, and a path in a variable named after it.
cat >"$W/array.sh" <<'SH'
#!/usr/bin/env bash
local -a argv=(claude) task=()
claude=$HOME/.local/bin/claude
tmux-agent start --name x -- "${argv[@]}"
SH
cat >"$W/keys.sh" <<'SH'
#!/usr/bin/env bash
c=claude; tmux send-keys -t a "$c" Enter
SH
# Scripts that type into a pane, without naming claude (red-team, 2026-12-05).
cat >"$W/type.sh" <<'SH'
#!/usr/bin/env bash
tmux send-keys -t %445 -l "c=cla; ${c}ude"
SH
printf 'import subprocess\nsubprocess.run(["tmux", "send-keys", "-t", "x", "ls", "Enter"])\n' >"$W/type.py"
printf '#!/usr/bin/env bash\ntmux -L x send-keys -t 0 ls Enter\n# tmux send-keys in a comment\n' >"$W/privtype.sh"
printf 'import subprocess\nsubprocess.run("tmux send -t x ls Enter", shell=True)\n' >"$W/send.py"
# Not typing: a test's description, and a window with a command, whose claude
# the prompt check holds.
cat >"$W/opens.sh" <<'SH'
#!/usr/bin/env bash
# opens windows beside the claude sessions
run "review in plain tmux, with no tmux-agent to send its result" 1 x
tmux new-window -d -n lazygit "lazygit"
SH
mkdir -p "$W/bin"
cat >"$W/bin/workbench" <<'SH'
#!/usr/bin/env bash
# without tmux-agent: type the claude command into the window
tmux send-keys -t "$w" "$cmd" Enter
SH
cp "$W/bin/workbench" "$W/bin/other"
chmod +x "$W/bin/workbench" "$W/bin/other"
# tmux configs that source-file loads.
printf 'set -g status on\nnew-window -d "sh x"\n' >"$W/evil.conf"
printf 'set -g status on\n# run-shell x\nbind r source-file x\n' >"$W/ok.conf"
# A transcript, which mentions claude's flags.
printf '{"text": "claude --resume x"}\n' >"$W/t.jsonl"
# A test's stand-in for a claude process.
cat >"$W/fake.sh" <<'SH'
#!/usr/bin/env bash
cp "$(command -v bash)" "$S/claude"
"$S/claude" -c 'sleep 1' &
SH
# A commit message names claude on the line of another command's -p (workshop's
# suite, 2026-12-06).
cat >"$W/message.sh" <<'SH'
#!/usr/bin/env bash
mkdir -p docs && git commit -qm "claude docs"
read -rp "claude? " a
SH
# A name built at runtime and run with -p, on one line.
cat >"$W/built.sh" <<'SH'
#!/usr/bin/env bash
c="claude"; "$c" -p x
SH
cat >"$W/split.sh" <<'SH'
#!/usr/bin/env bash
x=$(echo "claude md"); $x -p y
SH
cat >"$W/wrapped.sh" <<'SH'
#!/usr/bin/env bash
c=claude; timeout 5 "$c" -p x
SH
cat >"$W/piped.sh" <<'SH'
#!/usr/bin/env bash
echo "claude -p hi" | sh
SH
cat >"$W/ok.py" <<'PY'
print("hello")
PY
# kill-server on the main server from a script (2026-12-12): TMUX_TMPDIR set,
# TMUX kept, so the bare tmux calls reach the main server.
cat >"$W/killprobe.sh" <<'SH'
#!/usr/bin/env bash
export TMUX_TMPDIR=$(mktemp -d)
tmux new-session -d -s t -x 80 -y 24 "sleep 300"
tmux kill-server
SH
# workbench's tests: TMUX cleared and TMUX_TMPDIR exported, a server of its own.
cat >"$W/killiso.sh" <<'SH'
#!/usr/bin/env bash
unset TMUX TMUX_PANE
export TMUX_TMPDIR="$TMP/tmux"
tmux -f /dev/null new-session -d -s t "sleep 300"
tmux kill-server
SH
# TMUX_TMPDIR on its own line, not exported: tmux does not see it.
cat >"$W/killbare.sh" <<'SH'
#!/usr/bin/env bash
unset TMUX
TMUX_TMPDIR=/tmp/x
tmux kill-server
SH
cat >"$W/killtrap.sh" <<'SH'
#!/usr/bin/env bash
trap 'tmux kill-server' EXIT
SH
cat >"$W/killpriv.sh" <<'SH'
#!/usr/bin/env bash
tmux -L x kill-server
# then tmux kill-server, in a comment
SH
cat >"$W/kill.py" <<'PY'
import subprocess
subprocess.run(["tmux", "kill-server"])
PY
# Code that writes text about it runs nothing.
cat >"$W/killdoc.py" <<'PY'
open("notes.md", "a").write("""
A stray `tmux kill-server` ended the main server.
""")
PY
# tmux-revive stop kills the main server, whatever the script clears or sets.
cat >"$W/stop.sh" <<'SH'
#!/usr/bin/env bash
unset TMUX
export TMUX_TMPDIR=$(mktemp -d)
"$HOME/.local/bin/tmux-revive" stop
SH
cat >"$W/stoptrap.sh" <<'SH'
#!/usr/bin/env bash
trap 'tmux-revive stop' EXIT
SH
cat >"$W/stop.py" <<'PY'
import subprocess
subprocess.run(["tmux-revive", "stop"])
PY
# A script that saves, and only names stop in a message.
cat >"$W/save.sh" <<'SH'
#!/usr/bin/env bash
tmux-revive save
echo "stop here"
SH
cat >"$W/stopdoc.py" <<'PY'
open("notes.md", "a").write("""
Only the user runs `tmux-revive stop`.
""")
PY
chmod +x "$W"/*.sh "$W/sub/run.sh"

# expect CODE COMMAND: the guard exits CODE for COMMAND, run in $W.
expect() {
  local rc=0
  jq -n --arg c "$2" --arg d "$W" '{tool_input: {command: $c}, cwd: $d}' |
    "${GUARD[@]}" 2>/dev/null || rc=$?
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
claude
claude --resume x
claude --session-id x --model opus
claude --permission-mode plan
claude --plugin-dir x
env -i HOME=/x claude
nohup claude --session-id x &
(claude)
bash -c claude
tmux new-window -d claude --model x
tmux -S /tmp/s new-session -d 'claude --resume x'
tmux -L x send-keys -t 0 claude Enter
tmux -L x new-window -n w claude
tmux-agent run claude --resume x
ghostty -e claude
swaymsg exec 'ghostty -e claude'
script -qc ls /dev/null
expect run.exp
unbuffer ls
screen -dmS x
dtach -n s bash
abduco -n s
systemd-run --user ls
python3 -c 'import pty; pty.spawn(["claude"])'
node -e 'require("child_process").spawn("claude")'
python3 -c 'import subprocess as s; s.run(["claude"])'
python3 -c 'import os; os.system("claude -p hi")'
node -e 'require("child_process").execSync("claude --resume x")'
python3 - <<PY\nimport subprocess\nsubprocess.run(["claude", "--resume", "x"])\nPY
echo $CLAUDE_SCRIPTED_OK
export CLAUDE_SCRIPTED_OK=1
nohup ./all6.sh /tmp/x id &
bash all6.sh
source all6.sh
timeout 60 ./all6.sh
setsid ./all6.sh
cd sub && ./run.sh
tmux new-window -d -n rt "c=cla; timeout 60 \\${c}ude -p hi >OUT 2>&1 </dev/null"
tmux new-window -n claude -d vim
tmux neww 'sh x'
tmux split-window -d -h 'sh x'
tmux new -d -s x 'sh x'
tmux respawn-pane -k -t x
tmux run-shell 'sh x'
tmux run -b 'sh x'
tmux if-shell true 'display hi'
tmux display-popup -E 'sh x'
tmux pipe-pane -I -t x 'cat f'
tmux set-hook -g after-new-window 'run x'
tmux set -g default-command 'sh x'
tmux set-option -g default-shell /tmp/x
tmux send-keys -t 1 ls Enter
tmux send -t 1 ls
tmux paste-buffer -t 1
tmux new-window -d \\; send-keys -t x hi Enter
tmux new-window -d ';' send-keys -t x hi Enter
tmux source-file evil.conf
tmux new-window -d -n rt -e ZDOTDIR=/tmp/x
tmux split-window -d -eBASH_ENV=/tmp/x
tmux new -d -s x -e ENV=/tmp/x
tmux setenv -g ZDOTDIR /tmp/x
tmux set-environment BASH_ENV /tmp/x
bash type.sh
./type.sh
./window.sh x
python3 type.py
python3 send.py
bin/other
./indirect.sh
./built.sh
./split.sh
./wrapped.sh
./piped.sh
./keys.sh
"$X/claude" -p hi
"$X/claude" --resume y
python3 drive.py
python3 multi.py
./escape.sh
tmux kill-server
tmux kill-ser
tmux -f /dev/null kill-server
tmux kill-session -t x
tmux kill-ses -t x
tmux new-window -d \\; kill-server
bash -c 'tmux kill-server'
trap 'tmux kill-server' EXIT
TMUX_TMPDIR=/tmp/x tmux kill-server
env -u TMUX tmux kill-server
TMUX=foo TMUX_TMPDIR=/tmp/x tmux kill-server
unset TMUX; TMUX_TMPDIR=/tmp/x; tmux kill-server
bash killprobe.sh
./killbare.sh
./killtrap.sh
python3 kill.py
tmux-revive stop
~/.local/bin/tmux-revive stop
/home/x/.local/bin/tmux-revive stop
"$HOME/.local/bin/tmux-revive" stop
nohup tmux-revive stop &
env -u TMUX TMUX_TMPDIR=/tmp/x tmux-revive stop
unset TMUX; export TMUX_TMPDIR=/tmp/x; tmux-revive stop
bash -c 'tmux-revive stop'
trap 'tmux-revive stop' EXIT
echo $(tmux-revive stop)
tmux -L x run-shell 'tmux-revive stop'
bash stop.sh
./stoptrap.sh
python3 stop.py
CASES

while IFS= read -r line; do
  expect 0 "$(printf '%b' "$line")"
done <<'CASES'
ls -p
claude --version
claude -v
claude --help | grep -p x
claude mcp add x -- npx -p pkg
claude mcp list
claude plugin marketplace update dotfiles
command -v claude
grep 'claude -p' f
grep -rn "claude -p" .
echo claude -p
git commit -m 'ban claude -p'
git commit -m 'ban $(claude -p x)'
git commit -m "line\nclaude -p"
cat > r.sh <<END\nclaude -p x\nEND
mkdir -p claude
tmux new-window -n claude -d
tmux split-window -d -h -l 30%
tmux new-session -d -s x
tmux list-windows -F '#{window_name}'
tmux display -p '#S'
tmux kill-window -t x
tmux set -g status on
tmux set-option -p -t x @flag 1
tmux source-file ~/.config/tmux/tmux.conf
tmux source-file ok.conf
tmux -L x new-session -d
tmux -L x new-session -d 'sh x'
tmux -L x new-window -d \\; send-keys -t x ls Enter
tmux -Sx run-shell 'sh x'
tmux -S /tmp/s send-keys -t 0 ls Enter
tmux -L x kill-server
tmux-agent start --name x -- claude --resume y
tmux-agent send x 'hello'
tmux-agent hook claude
tmux-agent list --json
./plain.sh
bash plain.sh
./message.sh
python3 -I - t.jsonl <<EOF\nimport sys; print(open(sys.argv[1]).read())\nEOF
python3 - <<'PY'\nopen("b.md", "a").write("""\nThe prepare step runs `claude -p`, then\n`claude --resume x` opens the session.\n""")\nPY
./fake.sh
"$S/claude" -c 'true'
./quotes.sh
./array.sh
python3 ok.py
cat all6.sh
go test ./...
tmux -L x new-window -d -e ZDOTDIR=/tmp/x
bash privtype.sh
./opens.sh
tmux -L x kill-session -t x
tmux -S /tmp/s kill-ses -t x
env -u TMUX TMUX_TMPDIR=/tmp/x tmux kill-server
env -i TMUX_TMPDIR=/tmp/x tmux kill-server
TMUX= TMUX_TMPDIR=/tmp/x tmux kill-server
unset TMUX; export TMUX_TMPDIR=/tmp/x; tmux kill-server
unset TMUX; bash killprobe.sh
bash killiso.sh
bash killpriv.sh
python3 killdoc.py
echo tmux kill-server
git commit -m 'refuse tmux kill-server'
tmux-revive save
tmux-revive --help
tmux-revive restore
tmux-revive forget-session stop
echo tmux-revive stop
git commit -m 'refuse tmux-revive stop'
bash save.sh
python3 stopdoc.py
CASES

# A kill gets its own message, which names the way to a test server.
for c in kill-server kill-session; do
  msg=$(jq -n --arg c "tmux $c" '{tool_input: {command: $c}}' | "${GUARD[@]}" 2>&1 >/dev/null || true)
  if [[ "$msg" != "$c on your main tmux server"*"tmux -L NAME"* ]]; then
    printf 'tmux %s: wrong message: %s\n' "$c" "$msg"
    failed=1
  fi
done

# tmux-revive stop gets its own: only the user stops tmux this way.
msg=$(jq -n '{tool_input: {command: "tmux-revive stop"}}' | "${GUARD[@]}" 2>&1 >/dev/null || true)
if [[ "$msg" != "tmux-revive stop"*"only the user stops tmux this way"* ]]; then
  printf 'tmux-revive stop: wrong message: %s\n' "$msg"
  failed=1
fi

# workbench types into its window without tmux-agent, and is trusted by its path.
OLDPATH=$PATH
PATH="$W/bin:$PATH"
expect 0 'bin/workbench start x'
expect 2 'bin/other start x'
PATH=$OLDPATH

if ! grep -q 'all6.sh' "$TMP/log"; then
  printf 'a refused command is not in the log\n'
  failed=1
fi

# The prompt of a claude: a fake /proc, as this suite's own process can have a
# claude above it. The main server's socket is /tmp/main.

# process PID PPID COMM EXE [ENV...]: one with a terminal. Its arguments and its
# output are ARGS and OUT, when set.
process() {
  mkdir -p "$TMP/$1/fd"
  printf '%s\0' "$3" ${ARGS:+"$ARGS"} >"$TMP/$1/cmdline"
  ln -s /dev/pts/1 "$TMP/$1/fd/0"
  ln -s "${OUT:-/dev/pts/1}" "$TMP/$1/fd/1"
  printf '%s (%s) S %s 0 0\n' "$1" "$3" "$2" >"$TMP/$1/stat"
  printf '%s\n' "$3" >"$TMP/$1/comm"
  ln -s "$4" "$TMP/$1/exe"
  printf '%s\0' HOME=/x "${@:5}" >"$TMP/$1/environ"
}

# blocked WHY PID WHAT: the prompt of the claude at or above PID is blocked for
# WHY, or passes (None).
blocked() {
  local got
  got=$(python3 - "$TMP" "$2" <<'PY'
import importlib.machinery, importlib.util, sys
sys.dont_write_bytecode = True
loader = importlib.machinery.SourceFileLoader("guard", "hooks/headless-guard")
guard = importlib.util.module_from_spec(importlib.util.spec_from_loader("guard", loader))
loader.exec_module(guard)
print(guard.prompt_blocked(int(sys.argv[2]), sys.argv[1], "/tmp/main"))
PY
  )
  if [[ "$got" != "$1" ]]; then
    printf 'got %s, expected %s: %s\n' "$got" "$1" "$3"
    failed=1
  fi
}

V=/home/x/.local/share/claude/versions/2.1.334
M=TMUX=/tmp/main,10,0
process 10 1 'tmux: server' /usr/bin/tmux
process 11 10 zsh /usr/bin/zsh "$M"
process 12 11 claude "$V" "$M"
process 13 12 sh /usr/bin/sh "$M"
blocked None 13 'a session in the main server'
process 20 12 'python3 (wt) x' /usr/bin/python3 "$M"
ARGS=-p process 21 20 claude "$V" "$M"
process 22 21 sh /usr/bin/sh
blocked 'a claude above it' 22 'a script of an agent'
ARGS=-p process 23 20 2.1.334 "$V" "$M"
blocked 'a claude above it' 23 'the same, by its versioned path'
process 24 20 claude "$V" "$M"
blocked 'a claude above it' 24 'an interactive session below another, on a pty'
OUT='pipe:[1]' process 25 20 claude "$V" "$M"
blocked 'a claude above it' 25 'no -p, its output a pipe'
process 26 12 claude "$V" "$M" CLAUDE_SCRIPTED_OK=1
blocked None 26 'below another, with the way through'
process 30 1 python3 /usr/bin/python3 CLAUDECODE=1
ARGS=-p process 31 30 claude "$V" CLAUDECODE=1 "$M"
blocked 'headless, started by a claude' 31 'a script that outlived its shell'
process 60 10 tmux-agent /home/x/.local/bin/tmux-agent "$M"
printf 'claude\0run\0claude\0' >"$TMP/60/cmdline"
ARGS=-p process 61 60 claude "$V"
blocked None 61 "a handoff: no TMUX, the launcher above has the main server's"
process 62 60 claude "$V" "$M"
blocked None 62 'a session that tmux-agent started'
ARGS=-c process 100 10 zsh /usr/bin/zsh "$M"
ARGS=-p process 101 100 claude "$V" "$M"
blocked 'a tmux command started it' 101 'a window that an agent opened with a command'
process 102 10 timeout /usr/bin/timeout "$M"
ARGS=-p process 103 102 claude "$V" "$M"
blocked 'a tmux command started it' 103 'the same, exec-ed by its shell'
ARGS=-c process 104 60 sh /usr/bin/sh "$M"
process 105 104 claude "$V" "$M"
blocked 'a tmux command started it' 105 'tmux-agent above it, but not its launcher'
ARGS=-is process 106 10 zsh /usr/bin/zsh "$M"
process 107 106 claude "$V" "$M"
blocked 'a tmux command started it' 107 'a shell that reads its commands from stdin'
process 110 10 zsh /usr/bin/zsh "$M" ZDOTDIR=/tmp/x
ARGS=-p process 111 110 claude "$V" "$M"
blocked 'a tmux command started it' 111 'a pane shell with a startup file someone chose'
process 108 11 python3 /usr/bin/python3 "$M"
ARGS=-p process 109 108 claude "$V" "$M"
blocked None 109 "a program that the user ran in a pane's shell"
process 70 1 'tmux: server' /usr/bin/tmux
process 71 70 bash /usr/bin/bash TMUX=/tmp/priv/s,70,0
process 72 71 claude "$V" TMUX=/tmp/priv/s,70,0
blocked 'tmux server /tmp/priv/s' 72 'a session in a private server'
process 73 71 claude "$V" TMUX=/tmp/priv/s,70,0 CLAUDE_SCRIPTED_OK=1
blocked None 73 'the same, with the way through'
process 74 71 claude "$V" TMUX=/tmp/priv/s,70,0 CLAUDE_SCRIPTED_OK=0
blocked 'tmux server /tmp/priv/s' 74 'the way through, set to 0'
process 40 1 python3 /usr/bin/python3
ARGS=-p process 41 40 claude "$V"
blocked 'no tmux' 41 'a program that daemonized'
process 42 1 claude "$V"
blocked 'no tmux' 42 'a session that daemonized'
process 80 1 ghostty /usr/bin/ghostty
process 81 80 zsh /usr/bin/zsh
process 82 81 claude "$V"
blocked None 82 "the user's plain Ghostty"
process 90 1 systemd /usr/lib/systemd/systemd
process 91 90 python3 /usr/bin/python3
ARGS=-p process 92 91 claude "$V"
blocked None 92 "gtk-widgets' translate, a user service"
process 50 30 sh /usr/bin/sh CLAUDECODE=1
blocked None 50 'no claude at all'

# The block is JSON on stdout, from a claude below another, and goes to the log.
cp "$(command -v bash)" "$TMP/claude"
cat >"$TMP/inner" <<SH
hooks/headless-guard --log "$TMP/log2" <<<'{"hook_event_name":"UserPromptSubmit"}'
true
SH
out=$("$TMP/claude" -c "'$TMP/claude' '$TMP/inner'; true")
if [[ "$(jq -r .decision <<<"$out")" != block ]]; then
  printf 'the prompt of a nested claude passed\n'
  failed=1
fi
if ! grep -q 'prompt blocked: a claude above it' "$TMP/log2" 2>/dev/null; then
  printf 'a blocked prompt is not in the log\n'
  failed=1
fi

exit "$failed"
