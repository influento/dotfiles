# Claude Code (settings)

Only `settings.json` and its hook scripts live here. Skills and the workbench and stack CLIs come
from the workshop repo: the root CLAUDE.md, "Claude Code Skills".

## settings.json is merged, not symlinked

`~/.claude/settings.json` is deep-merged by `merge_json_config`
(`lib/helpers.sh`); its comment says why a symlink breaks and how the merge
treats each key. What that means when editing settings:

- **Deletions do not propagate.** Removing a whole key from the tracked file leaves
  it in place in `~/.claude/settings.json`. Delete it there by hand as well.
- **`/config` edits do not show up in `git diff`, and the next install undoes
  them.** A list entry they add (a permission allowed at user scope, say) is
  dropped and named in the install log. A changed key the tracked file also sets
  (`model`, `effortLevel`, `outputStyle`) goes back with no log line. The
  timestamped backup keeps both. Mirror anything worth keeping into the tracked
  file.

## hooks/

Each file links into `~/.claude/hooks/`; `settings.json` names it there, and only
runs it when it exists.

- `headless-guard`: an agent starts no headless claude. `PreToolUse` refuses its
  Bash command that starts `claude -p`; `UserPromptSubmit` blocks the prompt of a
  claude that another claude started, as a script does. arch-install also puts
  the second in /etc/claude-code/managed-settings.json, where no flag skips it. It
  then runs in tmux-agent's handoff too: after a change to it, run tmux-plugins'
  `tmux-agent/scripts/check-move.sh`. What passes: the script's header.
  workbench's heavy review (`claude -p` from a Stop hook) is refused on purpose.
  Cases: `tests/headless-guard.sh`
