#!/usr/bin/env bash
# headless at the desk: coming back to a headless session must bring the
# monitor back, or say why not, without losing the session.
#   - toggle on the lock screen turns headless mode off, never on
#   - off with no monitor in sway's list (it drops out while another VT is
#     active) keeps the virtual output, its workspaces and wayvnc, and says to
#     switch to tty1
#   - off brings a monitor back lit, even after swayidle's dpms off
#   - dpms off leaves a disabled output's power alone, so it is not dark when
#     enabled again (headless off, lid open)
#   - dpms off runs the dpms-off.d hooks in name order while the monitor is
#     still on; a failing or hung hook is logged and the monitor still powers
#     off; no hooks when no output is about to go off, nor on dpms on
# Fakes on PATH: swaymsg (outputs and workspaces in files; config for an
# output sway does not list is ignored, as sway keeps it until it appears),
# systemctl (wayvnc active while a file exists), systemd-run (marks that a
# unit was started), pgrep (swaylock running when FAKE_LOCKED=1), nosleep and
# notify-send. Nothing touches the real session.
# Plain bash, no framework. Run from workstation/scripts: bash tests/headless.sh
# shellcheck disable=SC2016,SC2034,SC2329  # each check is a string that check() evals
set -euo pipefail

HEADLESS=$(readlink -f "$(dirname "$0")/../headless")

TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT
mkdir -p "$TMP/bin"
export PATH="$TMP/bin:$PATH"

# Outputs: "name active power" per line. Workspaces: "name output".
cat >"$TMP/bin/swaymsg" <<'EOF'
#!/usr/bin/env bash
# shellcheck disable=SC2016,SC2034,SC2329  # each check is a string that check() evals
set -euo pipefail
R="$XDG_RUNTIME_DIR"
outputs="$R/outputs"
[[ "${SWAYSOCK:-}" == *.500.sock ]] && outputs="$R/outputs-nested"
if [[ "$1" == -t ]]; then
  case "$2" in
    get_outputs) python3 -c '
import json, sys
rows = [l.split() for l in open(sys.argv[1]) if l.strip()]
print(json.dumps([{"name": n, "active": a == "1", "power": p == "1"} for n, a, p in rows]))
' "$outputs" ;;
    get_workspaces) python3 -c '
import json, sys
rows = [l.split() for l in open(sys.argv[1]) if l.strip()]
print(json.dumps([{"name": n, "output": o, "focused": False} for n, o in rows]))
' "$R/ws" ;;
  esac
  exit 0
fi
[[ "$1" == -q ]] && shift
cmd="$*"
if [[ "$cmd" =~ ^workspace\ \"(.*)\"$ ]]; then
  echo "${BASH_REMATCH[1]}" >"$R/focused"
elif [[ "$cmd" =~ ^move\ workspace\ to\ output\ \"(.*)\"$ ]]; then
  target="${BASH_REMATCH[1]}"
  grep -q "^${target} 1 " "$R/outputs" || exit 1
  sed -i "s/^$(cat "$R/focused") .*/$(cat "$R/focused") ${target}/" "$R/ws"
elif [[ "$cmd" == create_output ]]; then
  echo "HEADLESS-37 1 1" >>"$R/outputs"
elif [[ "$cmd" =~ ^output\ \"?([^\"\ ]+)\"?\ (.*)$ ]]; then
  name="${BASH_REMATCH[1]}"
  rest="${BASH_REMATCH[2]}"
  grep -q "^${name} " "$R/outputs" || exit 0
  if [[ "$rest" == unplug ]]; then
    sed -i "/^${name} /d" "$R/outputs"
    exit 0
  fi
  [[ "$rest" == *disable* ]] && sed -i "s/^${name} [01] /${name} 0 /" "$R/outputs"
  [[ "$rest" =~ (^|\ )enable ]] && sed -i "s/^${name} [01] /${name} 1 /" "$R/outputs"
  [[ "$rest" == *"power on"* ]] && sed -i "s/^\(${name} [01]\) [01]/\1 1/" "$R/outputs"
  [[ "$rest" == *"power off"* ]] && sed -i "s/^\(${name} [01]\) [01]/\1 0/" "$R/outputs"
fi
exit 0
EOF

cat >"$TMP/bin/systemctl" <<'EOF'
#!/usr/bin/env bash
R="$XDG_RUNTIME_DIR"
case "$*" in
  *is-active*nosleep*) exit 3 ;;
  *is-active*wayvnc*) [[ -e "$R/wayvnc-active" ]] ;;
  *stop\ wayvnc) rm -f "$R/wayvnc-active" ;;
  *) exit 0 ;;
esac
EOF

cat >"$TMP/bin/systemd-run" <<'EOF'
#!/usr/bin/env bash
: >"$XDG_RUNTIME_DIR/unit-started"
exit 1
EOF

cat >"$TMP/bin/pgrep" <<'EOF'
#!/usr/bin/env bash
[[ "${FAKE_LOCKED:-0}" == 1 ]]
EOF

# Sessions: 1 is the seat's, led by login 675, the parent of the session's
# sway 836; 8 is an SSH login. Sway 500 is nested, under 400 (a tmux server).
cat >"$TMP/bin/loginctl" <<'EOF'
#!/usr/bin/env bash
case "$*" in
  "list-sessions --no-legend") printf '1 1000 u seat0 675 user tty1 no -\n8 1000 u - 900 user - no -\n' ;;
  "show-session 1 -p Seat --value") echo seat0 ;;
  "show-session 1 -p Leader --value") echo 675 ;;
  "show-session 8 -p Seat --value") echo ;;
  "show-session 8 -p Leader --value") echo 900 ;;
esac
EOF

cat >"$TMP/bin/ps" <<'EOF'
#!/usr/bin/env bash
if [[ "$*" =~ ^-o\ ppid=\ -p\ ([0-9]+)$ ]]; then
  case "${BASH_REMATCH[1]}" in
    836) echo 675 ;; 500) echo 400 ;; 675 | 400) echo 1 ;; *) exit 1 ;;
  esac
  exit 0
fi
exec /usr/bin/ps "$@"
EOF

printf '#!/usr/bin/env bash\nexit 0\n' >"$TMP/bin/nosleep"
printf '#!/usr/bin/env bash\nexit 0\n' >"$TMP/bin/notify-send"
printf '#!/usr/bin/env bash\nexit 1\n' >"$TMP/bin/wayvncctl"
printf '#!/usr/bin/env bash\necho "$*" >>"$XDG_RUNTIME_DIR/logged"\n' >"$TMP/bin/logger"
chmod +x "$TMP/bin/"*

fail=0
: >"$TMP/err"
check() {
  if eval "$2"; then
    echo "ok   $1"
  else
    echo "FAIL $1"
    sed 's/^/     /' "$TMP/err"
    fail=1
  fi
}

# A headless session as `headless on` leaves it: workspaces 1 and 4 moved from
# HDMI-A-1 to this script's HEADLESS-36, 9 on another tool's HEADLESS-2,
# wayvnc serving. $1 is the monitor's line in sway's list, or empty when sway
# has lost it.
headless_session() {
  R="$TMP/run"
  rm -rf "$R"
  mkdir -m700 "$R"
  python3 -c 'import socket, sys; socket.socket(socket.AF_UNIX).bind(sys.argv[1])' "$R/sway-ipc.0.sock"
  echo HEADLESS-36 >"$R/headless.output"
  printf '1 HDMI-A-1\n4 HDMI-A-1\n9 HEADLESS-2\n' >"$R/headless.workspaces"
  echo 1 >"$R/headless.focus"
  { [[ -z "$1" ]] || echo "$1"; printf 'HEADLESS-2 1 1\nHEADLESS-36 1 1\n'; } >"$R/outputs"
  printf '1 HEADLESS-36\n4 HEADLESS-36\n9 HEADLESS-2\n' >"$R/ws"
  : >"$R/wayvnc-active"
}

run() {
  status=0
  env -u SWAYSOCK XDG_RUNTIME_DIR="$R" HOME="$TMP" XDG_CONFIG_HOME="$TMP/config" \
    bash "$HEADLESS" "$@" >"$TMP/out" 2>"$TMP/err" || status=$?
}

ws_on() { grep -qx "$1 $2" "$R/ws"; }
output_is() { grep -qx "$1" "$R/outputs"; }

# The socket path must stay short: AF_UNIX allows ~108 bytes.
if ((${#TMP} > 80)); then
  echo "TMPDIR gives too long a path for a socket: $TMP" >&2
  exit 1
fi

# --- toggle on the lock screen
config="$(dirname "$HEADLESS")/../sway/config.tpl"
check "the toggle key works on the lock screen" \
  'grep -Eq "^bindsym (--[a-z-]+ )*--locked (--[a-z-]+ )*\\\$mod\+Shift\+o exec ~/.local/bin/headless toggle$" "$config"'

headless_session "HDMI-A-1 1 1"
rm -f "$R/headless.output" "$R/wayvnc-active"
printf '1 HDMI-A-1\n4 HDMI-A-1\n9 HEADLESS-2\n' >"$R/ws"
FAKE_LOCKED=1 run toggle
check "locked toggle does not turn headless mode on" \
  '[[ $status -ne 0 && ! -e "$R/unit-started" ]] && output_is "HDMI-A-1 1 1" && ws_on 1 HDMI-A-1'
check "locked toggle says why" 'grep -q locked "$TMP/err"'

headless_session "HDMI-A-1 0 1"
FAKE_LOCKED=1 run toggle
check "locked toggle turns headless mode off" \
  '[[ $status -eq 0 ]] && output_is "HDMI-A-1 1 1" && ws_on 1 HDMI-A-1 && ! grep -q HEADLESS-36 "$R/outputs"'

# --- off with the monitor gone from sway's list
headless_session ""
run off
check "off with no monitor keeps the session served" \
  '[[ $status -ne 0 && -e "$R/wayvnc-active" ]] && output_is "HEADLESS-36 1 1" && ws_on 1 HEADLESS-36 && ws_on 4 HEADLESS-36'
check "off with no monitor says to switch to tty1" \
  'grep -q tty1 "$TMP/err" && ! grep -q "unbound variable" "$TMP/err"'

# --- off after swayidle's dpms off
headless_session "HDMI-A-1 0 0"
run off
check "off brings a powered-off monitor back lit" \
  '[[ $status -eq 0 ]] && output_is "HDMI-A-1 1 1" && ws_on 1 HDMI-A-1 && ws_on 4 HDMI-A-1 && ws_on 9 HEADLESS-2'

# --- dpms
headless_session "HDMI-A-1 0 1"
run dpms off
check "dpms off leaves a disabled monitor's power alone" 'output_is "HDMI-A-1 0 1"'

headless_session "HDMI-A-1 1 1"
run dpms off
check "dpms off powers off an active monitor" 'output_is "HDMI-A-1 1 0" && output_is "HEADLESS-36 1 1"'

# --- dpms-off.d hooks
# Each hook appends its name, the monitor's power at that moment and SWAYSOCK.
hooks="$TMP/.local/share/sway/dpms-off.d"
mkdir -p "$hooks"
for name in 20-b 10-a 30-fail 40-hang; do
  cat >"$hooks/$name" <<'EOF'
#!/usr/bin/env bash
R="$XDG_RUNTIME_DIR"
echo "$(basename "$0") $(awk '$1 == "HDMI-A-1" { print $3 }' "$R/outputs") ${SWAYSOCK:-none}" >>"$R/hooks-ran"
case "$0" in *fail) exit 3 ;; *hang) sleep 30 ;; esac
EOF
  chmod +x "$hooks/$name"
done
echo 'not executable' >"$hooks/50-plain"

headless_session "HDMI-A-1 1 1"
SECONDS=0
HEADLESS_DPMS_OFF_TIMEOUT=1 run dpms off
took=$SECONDS
check "dpms off runs the hooks in name order, monitor still on, with SWAYSOCK" \
  'diff <(cut -d" " -f1,2 "$R/hooks-ran") <(printf "10-a 1\n20-b 1\n30-fail 1\n40-hang 1\n") >/dev/null && ! grep -q " none$" "$R/hooks-ran"'
check "a failing or hung hook is logged and the monitor still powers off" \
  '[[ $status -eq 0 && $took -lt 10 ]] && output_is "HDMI-A-1 1 0" && grep -q "30-fail failed" "$R/logged" && grep -q "40-hang timed out" "$R/logged" && grep -q "50-plain skipped" "$R/logged"'

headless_session "HDMI-A-1 0 1"
run dpms off
check "dpms off runs no hook when no output goes off" '[[ ! -e "$R/hooks-ran" ]]'

headless_session "HDMI-A-1 0 0"
run dpms on
check "dpms on runs no hook" '[[ ! -e "$R/hooks-ran" ]]'
rm -rf "$hooks"

# --- on over SSH, with a nested sway's socket beside the session's
# Over SSH no SWAYSOCK says which sway is the desktop. A nested sway (an
# agent's test session) lists only its own virtual output: picking it gives
# "no physical output found". Both creation orders, so the folder's listing
# order cannot pick the right one by luck.
for order in "500 836" "836 500"; do
  headless_session "HDMI-A-1 1 1"
  rm -f "$R/headless.output" "$R/wayvnc-active" "$R/sway-ipc.0.sock"
  printf '1 HDMI-A-1\n4 HDMI-A-1\n9 HEADLESS-2\n' >"$R/ws"
  echo "HEADLESS-1 1 1" >"$R/outputs-nested"
  for pid in $order; do
    python3 -c 'import socket, sys; socket.socket(socket.AF_UNIX).bind(sys.argv[1])' "$R/sway-ipc.1000.${pid}.sock"
  done
  run on
  check "on over SSH drives the session's sway, not a nested one (created ${order})" \
    '[[ -e "$R/unit-started" ]] && ! grep -q "no physical output" "$TMP/err"'
done

# --- bound workspace with a view-only marker
# serve runs with the sway and wayvnc lookups stubbed, systemd-run logging its
# arguments. A view-only stream takes no input, says so in the unit
# Description (what restream compares), and show leaves the host's focus off
# the workspace.
serve() {
  (
    export XDG_RUNTIME_DIR="$R"
    # shellcheck source=/dev/null
    source <(sed '/^main "\$@"$/d' "$HEADLESS")
    ensure_swaysock() { :; }
    is_active() { true; }
    headless_bindable() { printf '9\tHEADLESS-2\tapp\n'; }
    served_output() { [[ -e "$R/run-args" ]] && echo HEADLESS-2; }
    systemctl() { [[ "$*" != *is-active* ]] || [[ -e "$R/run-args" ]]; }
    systemd-run() { printf '%s\n' "$@" >"$R/run-args"; }
    swaymsg() { echo "$*" >>"$R/sway-cmds"; }
    "$@"
  ) >"$TMP/out" 2>"$TMP/err"
}

headless_session "HDMI-A-1 1 1"
serve headless_serve 9 both
check "a bound workspace without a marker takes input" \
  '! grep -qx -- --disable-input "$R/run-args" && grep -q "input on)" "$R/run-args"'

headless_session "HDMI-A-1 1 1"
mkdir -p "$R/view-only" && echo "test: view-only" >"$R/view-only/9"
serve headless_serve 9 both
check "a view-only workspace's stream takes no input" \
  'grep -qx -- --disable-input "$R/run-args" && grep -q "view only)" "$R/run-args"'
serve headless_show 9 both
check "show leaves the host's focus off a view-only workspace" '[[ ! -e "$R/sway-cmds" ]]'

exit "$fail"
