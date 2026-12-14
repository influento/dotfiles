#!/usr/bin/env bash
# Mouse in panes: a click (press and release) reaches the program in the pane,
# a held-button drag never does, and a drag in copy mode leaves copy mode on.
# A terminal that keeps a button as held (Ghostty after a VNC session lost its
# release) sends every move as a drag; a program with the mouse on (fzf in
# tmux-agent's panel) would read each one as a click.
# A private tmux server loads tmux.conf.tpl (colors filled with one dummy),
# with HOME and PATH of its own: nothing touches the user's server, clipboard
# or tmux-agent. A pty client sends SGR mouse sequences as a terminal does.
# Plain bash + python3. Run from common/tmux: bash tests/mouse.sh
# shellcheck disable=SC2016,SC2329  # each check is a string that check() evals; cleanup runs from trap
set -euo pipefail

TPL=$(readlink -f "$(dirname "$0")/../tmux.conf.tpl")
TMP=$(mktemp -d)
SOCK="$TMP/s"
cleanup() {
  tmux -S "$SOCK" kill-server 2>/dev/null || true
  rm -rf "$TMP"
}
trap cleanup EXIT
mkdir -p "$TMP/home/.config/tmux" "$TMP/bin"
# Colors come filled in; a missing palette would put tmux's config-error
# screen in front of the pane, and it takes all input.
: >"$TMP/home/.config/tmux/palette.conf"
sed 's/@@[A-Z0-9_]*@@/#000000/g' "$TPL" >"$TMP/tmux.conf"
# copy-pipe must not reach the real clipboard.
printf '#!/bin/sh\ncat >/dev/null\n' >"$TMP/bin/wl-copy"
chmod +x "$TMP/bin/wl-copy"
T() { env -i HOME="$TMP/home" PATH="$TMP/bin:/usr/bin:/bin" TERM=xterm-256color tmux -S "$SOCK" "$@"; }

# The pane's program: turns on mouse modes 1000, 1002 and 1006 (fzf's) and
# writes each mouse event it reads as "<button><M|m>" on a line of its own.
cat >"$TMP/pane.py" <<'PY'
import os, re, sys, termios, tty
log = sys.argv[1]
tty.setraw(0)
os.write(1, b"\x1b[?1000h\x1b[?1002h\x1b[?1006h")
open(log + ".ready", "w").close()
buf = b""
while True:
    data = os.read(0, 1024)
    if not data:
        break
    buf += data
    end = 0
    for m in re.finditer(rb"\x1b\[<(\d+);\d+;\d+([Mm])", buf):
        with open(log, "a") as f:
            f.write(m.group(1).decode() + m.group(2).decode() + "\n")
        end = m.end()
    buf = buf[end:]
PY

# A client on a pty that types each argument as terminal input, waiting
# a little between them so tmux reads them as separate events.
cat >"$TMP/client.py" <<'PY'
import fcntl, os, pty, select, struct, sys, termios, time
sock, *events = sys.argv[1:]
pid, fd = pty.fork()
if pid == 0:
    os.execvp("tmux", ["tmux", "-S", sock, "attach", "-t", "t"])
fcntl.ioctl(fd, termios.TIOCSWINSZ, struct.pack("HHHH", 24, 80, 0, 0))
def drain(seconds):
    end = time.time() + seconds
    while time.time() < end:
        r, _, _ = select.select([fd], [], [], 0.05)
        if r:
            try:
                os.read(fd, 65536)
            except OSError:
                return
drain(0.8)
for e in events:
    os.write(fd, e.encode().decode("unicode_escape").encode("latin-1"))
    drain(0.3)
drain(0.5)
os.kill(pid, 9)
PY

fail=0
check() {
  if eval "$2"; then
    echo "ok   $1"
  else
    echo "FAIL $1"
    echo "     pane got: $(tr '\n' ' ' <"$LOG" 2>/dev/null)"
    fail=1
  fi
}

# A fresh session running the pane program; waits until it has turned the
# mouse on.
session() {
  T kill-server 2>/dev/null || true
  LOG="$TMP/log.$1"
  rm -f "$LOG" "$LOG.ready"
  T -f "$TMP/tmux.conf" new-session -d -s t -x 80 -y 24 "python3 $TMP/pane.py $LOG" 2>/dev/null
  for _ in $(seq 50); do
    [[ -e "$LOG.ready" ]] && break
    python3 -c 'import time; time.sleep(0.1)'
  done
  touch "$LOG"
}
client() { env -i HOME="$TMP/home" PATH="$TMP/bin:/usr/bin:/bin" TERM=xterm-256color python3 "$TMP/client.py" "$SOCK" "$@"; }

# Row 10, column 20 is inside the pane (the status line is at the top).
session click
client '\x1b[<0;20;10M' '\x1b[<0;20;10m'
check "a left click reaches the pane" '[[ "$(tr "\n" " " <"$LOG")" == "0M 0m " ]]'

session drag1
client '\x1b[<0;20;10M' '\x1b[<32;24;10M' '\x1b[<32;28;12M' '\x1b[<0;28;12m'
check "a left drag reaches the pane as press and release only" \
  '! grep -q "^32" "$LOG" && grep -qx 0M "$LOG" && grep -qx 0m "$LOG"'

session drag3
client '\x1b[<2;20;10M' '\x1b[<34;24;10M' '\x1b[<34;28;12M' '\x1b[<2;28;12m'
check "a right drag reaches the pane as press and release only" \
  '! grep -q "^34" "$LOG" && grep -qx 2M "$LOG" && grep -qx 2m "$LOG"'

# Copy mode: a drag no longer selects, and its end must not copy and leave.
session copy
T copy-mode -t t
client '\x1b[<0;20;10M' '\x1b[<32;24;10M' '\x1b[<32;28;12M' '\x1b[<0;28;12m'
check "a drag in copy mode leaves copy mode on" '[[ "$(T display -p -t t "#{pane_in_mode}")" == 1 ]]'

exit "$fail"
