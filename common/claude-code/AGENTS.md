# Claude Code (settings)

`settings.json`, its hook scripts and the plugins live here. Skills and the workbench and stack
CLIs come from the workshop repo: the root AGENTS.md, "Claude Code Skills".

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

- `headless-guard`: an agent starts and drives no claude itself, in any form.
  `PreToolUse` refuses its Bash or Monitor command that runs claude (other than
  `tmux-agent start`/`send`), a terminal tool such as `script` or `expect`, a
  script file that does either, a tmux command that runs a command or types
  on the main server, or a kill-server/kill-session there (in a script file
  too, unless it clears TMUX and exports TMUX_TMPDIR), or `tmux-revive stop`
  anywhere (only the user stops tmux this way); `UserPromptSubmit` blocks the prompt of a claude below
  another claude, outside the main tmux server and the desktop, or in a main
  server window that no shell or tmux-agent started.
  arch-install also puts the second in /etc/claude-code/managed-settings.json,
  where no flag skips it. Every block is logged to
  `~/.local/state/headless-guard/blocks.log` with a notification. Its rules and
  the user's way through: the script's header. After a change, run `./check`
  (an agent can't run the suite on its own: it names claude) and, as the user,
  tmux-plugins' `tmux-agent/scripts/check-move.sh` with the way through set: the
  handoff runs under the guard too. workbench's heavy review (`claude -p` from a
  Stop hook) is refused on purpose. Cases: `tests/headless-guard.sh`

## plugins/

A local directory marketplace named `dotfiles` (`plugins/.claude-plugin/marketplace.json`).
`install_claude_plugins` (`lib/helpers.sh`) adds it and installs each plugin it lists; a
machine without `claude` skips it. Claude Code reads such a plugin in place from its folder,
not from its copy in `~/.claude/plugins/cache`: an edit or a new theme reaches the next
session, or `/reload-plugins`, with no update step. The install writes the marketplace's
absolute path into the live `~/.claude/settings.json` only, never into the tracked one.

- `needs-you-card`: draws a reply's `## ✅ Done` section as a green card, its
  `## 🔵 Info` section as a blue one and its `## 🔴 Needs you` section as a red one; the
  rest stays markdown. A card holds the section's lists and, under a `#` heading, its
  paragraphs; a fence, a table or a quote ends it and shows below. Colours come from
  `hooks/palette.ts`, rendered from `palette.ts.tpl` (`tests/deploy.sh` checks it has every
  theme color). Tests: `claude plugin test common/claude-code/plugins/needs-you-card`
