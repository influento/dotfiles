#!/usr/bin/env bash
# tmux-plugins-pin against a copy of this repo with a local bare origin, and
# gh and curl stubs that serve a fake release from a folder. Offline.
set -euo pipefail
SRC=$(readlink -f "$(dirname "$0")/../../..")
TMP=$(mktemp -d); trap 'rm -rf "$TMP"' EXIT
checks=0 fails=0
check() { local label="$1"; shift; checks=$((checks + 1)); if "$@"; then echo "ok   $label"; else fails=$((fails + 1)); echo "FAIL $label"; fi; }

case "$(uname -m)" in
  x86_64) ARCH=amd64 ;; aarch64) ARCH=arm64 ;; *) echo "skip: no build for $(uname -m)"; exit 0 ;;
esac

# The checkout: the script, lib/ and install.sh, on main, pushed to a bare origin.
DOT="$TMP/dotfiles"
mkdir -p "$DOT/lib" "$DOT/workstation/scripts"
cp "$SRC/install.sh" "$DOT/"
cp "$SRC/lib/log.sh" "$SRC/lib/helpers.sh" "$DOT/lib/"
cp "$SRC/workstation/scripts/tmux-plugins-pin" "$DOT/workstation/scripts/"
git init -q -b main "$DOT"
gitd() { git -C "$DOT" -c user.name=t -c user.email=t@t "$@"; }
gitd add -A && gitd commit -qm init
git init -q --bare "$TMP/origin.git"
gitd remote add origin "$TMP/origin.git"
gitd push -q origin main
OLD_TAG=$(sed -n 's/^readonly TMUX_PLUGINS_VERSION=//p' "$DOT/install.sh")

# Unrelated work in the checkout: one staged file, one unstaged change.
echo wip > "$DOT/wip"; gitd add wip
echo '# local edit' >> "$DOT/lib/log.sh"

# A release folder per tag: fake binaries that print the tag, and SHA256SUMS.
make_release() {
  local tag="$1" dir="$TMP/releases/$1" b
  mkdir -p "$dir"
  for b in tmux-warp jobgate tmux-agent tmux-revive; do
    printf '#!/bin/sh\necho %s\n' "$tag" > "$dir/$b-linux-$ARCH"
  done
  echo 'echo wrapper' > "$dir/tmux-warp.sh"
  (cd "$dir" && sha256sum -- * > SHA256SUMS)
}

# gh: release view lists the folder's assets once GH_READY_AFTER calls are
# made (counted in a file); nothing before, as for a release not yet published.
mkdir -p "$TMP/bin"
cat > "$TMP/bin/gh" <<'EOF'
#!/usr/bin/env bash
[[ "$1 $2" == "release view" ]] || exit 1
n=$(( $(cat "$STUB/gh-calls" 2>/dev/null || echo 0) + 1 )); echo "$n" > "$STUB/gh-calls"
dir="$STUB/releases/$3"
[[ -d "$dir" && $n -ge ${GH_READY_AFTER:-1} ]] || exit 1
ls "$dir"
EOF
# curl: -fsSL URL -o FILE copies the URL's file from the release folder.
cat > "$TMP/bin/curl" <<'EOF'
#!/usr/bin/env bash
url="$2" out="$4"
tag=$(basename "$(dirname "$url")")
cp "$STUB/releases/$tag/$(basename "$url")" "$out" 2>/dev/null
EOF
chmod +x "$TMP/bin/"*

export STUB="$TMP" HOME="$TMP/home" PATH="$TMP/bin:$PATH"
export TMUX_PLUGINS_PIN_POLL=0 TMUX_PLUGINS_PIN_TIMEOUT=5
mkdir -p "$HOME"
git config --global user.name t; git config --global user.email t@t
run() { rm -f "$TMP/gh-calls"; rc=0; "$DOT/workstation/scripts/tmux-plugins-pin" "$@" > "$TMP/out" 2>&1 || rc=$?; }
origin_pin() { git -C "$TMP/origin.git" show main:install.sh | grep -E '^readonly TMUX_PLUGINS_(VERSION|SHA256)='; }
# The last run exited 1 with a line matching $1.
failed_with() { [ "$rc" -eq 1 ] && grep -q "$1" "$TMP/out"; }
sums() { sha256sum "$TMP/releases/$1/SHA256SUMS" | cut -d' ' -f1; }

run 0.9.0
check "a bad tag is a usage error" [ "$rc" -eq 2 ]

make_release v9.9.0
GH_READY_AFTER=3 run v9.9.0
check "waits for the assets, then succeeds" [ "$rc" -eq 0 ]
check "it polled until the release was ready" [ "$(cat "$TMP/gh-calls")" -eq 3 ]
check "origin pins the tag and its SHA256SUMS" [ "$(origin_pin)" = "$(printf 'readonly TMUX_PLUGINS_VERSION=v9.9.0\nreadonly TMUX_PLUGINS_SHA256=%s' "$(sums v9.9.0)")" ]
check "the commit holds install.sh alone" [ "$(gitd show --format= --name-only HEAD)" = install.sh ]
check "the commit is the pin" [ "$(gitd log -1 --format=%s)" = "chore(install): pin tmux-plugins v9.9.0" ]
check "the commit links the changes" grep -q "compare/${OLD_TAG}...v9.9.0" <(gitd log -1 --format=%b)
check "the staged work stays staged" [ "$(gitd diff --cached --name-only)" = wip ]
check "the unstaged change stays unstaged" [ "$(gitd diff --name-only)" = lib/log.sh ]
for b in tmux-warp jobgate tmux-agent tmux-revive; do
  check "$b is installed at the tag" [ "$("$HOME/.local/bin/$b" --version)" = v9.9.0 ]
done
check "the wrapper is installed" [ -f "$HOME/.local/bin/tmux-warp.sh" ]

head_before=$(gitd rev-parse HEAD)
run v9.9.0
check "a rerun succeeds" [ "$rc" -eq 0 ]
check "a rerun commits nothing" [ "$(gitd rev-parse HEAD)" = "$head_before" ]

run v9.9.1
check "no release before the timeout fails" [ "$rc" -eq 1 ]
check "  naming step 1 and the missing assets" grep -q "step 1 .*lacks: SHA256SUMS" "$TMP/out"
check "  and pins nothing" [ "$(gitd rev-parse HEAD)" = "$head_before" ]

make_release v9.9.2
git config --global --unset user.email; git config --global user.useConfigOnly true
run v9.9.2
check "a failed commit fails step 2" failed_with "step 2 .*commit failed"
check "  and leaves install.sh as it was" gitd diff --quiet HEAD -- install.sh
git config --global user.email t@t
echo '# edit' >> "$DOT/install.sh"
run v9.9.2
check "an edited install.sh fails step 2" failed_with "step 2 .*uncommitted"
gitd checkout -q -- install.sh

gitd commit -qm "local work" --allow-empty
run v9.9.2
check "an unpushed local commit fails step 2" failed_with "step 2 .*local commits"
check "  and it is not pushed" [ "$(git -C "$TMP/origin.git" log -1 --format=%s main)" = "chore(install): pin tmux-plugins v9.9.0" ]
gitd reset -q --soft HEAD~1

mv "$TMP/origin.git" "$TMP/origin.moved"
run v9.9.2
check "an unreachable origin fails step 2" failed_with "step 2 "
mv "$TMP/origin.moved" "$TMP/origin.git"

# A pin whose push failed: the rerun pushes it.
printf '#!/bin/sh\nexit 1\n' > "$TMP/origin.git/hooks/pre-receive"; chmod +x "$TMP/origin.git/hooks/pre-receive"
run v9.9.2
check "a refused push fails step 2" failed_with "step 2 .*push"
rm "$TMP/origin.git/hooks/pre-receive"
run v9.9.2
check "the rerun pushes the pin" [ "$rc" -eq 0 ]
check "  origin pins it" grep -qx "readonly TMUX_PLUGINS_VERSION=v9.9.2" <(origin_pin)

make_release v9.9.3
echo 'tampered' >> "$TMP/releases/v9.9.3/jobgate-linux-$ARCH"
run v9.9.3
check "an asset that fails its checksum fails step 3" failed_with "step 3 .*jobgate"
check "  and the old jobgate stays" [ "$("$HOME/.local/bin/jobgate" --version)" = v9.9.2 ]

echo "$((checks - fails))/$checks passed"
[ "$fails" -eq 0 ]
