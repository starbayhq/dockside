# Agent badges

Dockside shows which windows have a coding agent, and what it is doing.

- **The icon in the bottom corner** is the agent that runs in that terminal or editor.
- **The badge in the top corner** is its state.

| Badge | The agent |
| --- | --- |
| A turning arc | is working |
| ! | waits for you: it has a question, needs your approval, or failed |
| ✓ | is done, and you haven’t looked yet |

A folded workspace shows one badge for all its windows. Waiting comes before working, and working before done.

You can turn off either one under **Settings → Icons**. With both off, Dockside doesn’t look for agents at all. It doesn’t look while the dock is hidden either, and catches up when it comes out.

## T3 Code

There is nothing to set up. The badge on T3 Code covers all its threads, with a number when more than one is working. Right-click its icon for the latest threads, grouped by project, with those that need you first. Choose one to open it.

Dockside reads the threads from T3 Code’s database on your computer when it changes. It never writes to it. Only a T3 Code lookup loads the [thread reader](../scripts/dockside_t3.py). Other windows can open and close without rebuilding the thread menu and project icons.

## Claude Code

The icon shows by itself. For the badge, tell Dockside what Claude Code is doing. Add this to `~/.claude/settings.json`, next to any hooks you have.

```json
{
  "hooks": {
    "UserPromptSubmit": [{ "hooks": [{ "type": "command", "command": "~/.config/omarchy/plugins/starbay.dockside/hooks/agent-hook working", "async": true }] }],
    "PostToolUse": [{ "hooks": [{ "type": "command", "command": "~/.config/omarchy/plugins/starbay.dockside/hooks/agent-hook working", "async": true }] }],
    "PermissionRequest": [{ "hooks": [{ "type": "command", "command": "~/.config/omarchy/plugins/starbay.dockside/hooks/agent-hook waiting", "async": true }] }],
    "Notification": [{ "hooks": [{ "type": "command", "command": "~/.config/omarchy/plugins/starbay.dockside/hooks/agent-hook waiting", "async": true }] }],
    "Stop": [{ "hooks": [{ "type": "command", "command": "~/.config/omarchy/plugins/starbay.dockside/hooks/agent-hook done", "async": true }] }],
    "SessionEnd": [{ "hooks": [{ "type": "command", "command": "~/.config/omarchy/plugins/starbay.dockside/hooks/agent-hook end", "async": true }] }]
  }
}
```

## Other agents and other terminals

**Icons** show for every agent that Omarchy can install, such as Codex, OpenCode, Copilot, Cursor and Pi.

**In [herdr](https://herdr.dev)**, badges work without hooks. Right-click the terminal to see its agents, and choose one to go to it.

**Any other agent** can report its state with one command.

```sh
omarchy-shell dockside agent <session> <working|waiting|done|end> <pid,pid,...>
```

`<session>` is a name of your choice. The numbers are the agent’s process and the ones that started it, nearest first. The badge goes on the first of them that has a window. When the agent’s own process ends, its badge goes within 20 seconds, or as the dock comes out.

If several windows belong to one process, Dockside can’t tell which of them the agent is in, and shows nothing.
