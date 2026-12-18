#!/usr/bin/env bash
# Tests for repos: the listing of a throwaway dev root. Run from common/scripts.
set -euo pipefail

TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT
fail=0

check() {
  local name="$1" want="$2" got="$3"
  if [[ "$got" != "$want" ]]; then
    printf 'FAIL %s\n--- want\n%s\n--- got\n%s\n' "$name" "$want" "$got"
    fail=1
  fi
}

R="$TMP/dev"
mkdir -p "$R/infra/dotfiles/.git" "$R/infra/dotfiles/nested/.git" \
  "$R/projects/plans-only/docs" "$R/projects/wt" \
  "$R/group/folder/repo/.git" "$R/group/folder/not-a-repo" \
  "$R/empty-group" "$R/with space/a b/.git"
echo 'gitdir: elsewhere' >"$R/projects/wt/.git"
touch "$R/infra/loose-file.md"

check list "$(printf '%s\n' \
  'group/folder' 'group/folder/repo' 'infra/dotfiles' \
  'projects/plans-only' 'projects/wt' 'with space/a b' | sort)" \
  "$(REPOS_ROOT="$R" ./repos)"

check list-path "$R/infra/dotfiles" "$(REPOS_ROOT="$R" ./repos list --path | grep dotfiles)"

check root "$R" "$(REPOS_ROOT="$R" ./repos root)"

check empty-root "" "$(REPOS_ROOT="$TMP/empty" bash -c 'mkdir -p "$REPOS_ROOT"; ./repos')"

rc=0; REPOS_ROOT="$TMP/missing" ./repos >/dev/null 2>&1 || rc=$?
check missing-root 1 "$rc"

rc=0; ./repos bogus >/dev/null 2>&1 || rc=$?
check unknown-command 2 "$rc"

exit "$fail"
