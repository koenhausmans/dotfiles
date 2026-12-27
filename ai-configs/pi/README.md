# Pi

Select `mise`, `ai-configs`, and `themes` in `./install.sh` to install Pi,
its configuration, and the [Kanagawa Wave theme](../../themes/pi/README.md).
If Pi is already installed, run `./ai-configs/install.sh` and
`./themes/pi/install.sh`. The configuration installer links the plan-mode,
effort, web, and subagent extensions and copies `keybindings.json` to
`~/.pi/agent` (or `$PI_CODING_AGENT_DIR`).

The installer creates [`settings.json`](settings.json) (new sessions) and
`plan-mode.json` (planning) only if missing, with models from the
[provider profile](../README.md#models):

| Profile | New sessions (`high`) | Planning (`medium`) |
| --- | --- | --- |
| `github-copilot` | `gpt-6.2-sol` | `gpt-6.2-astra` |
| `anthropic` | `claude-sonnet-5-6` | `claude-opus-5-6` |

Edit the installed copies to set this machine's models. Reinstalling does not merge or
overwrite either file; the installer prints a compare command when other settings
differ from the starter, and a notice when `settings.json` has no `defaultModel`.
Credentials and sessions are untouched. If you keep an
existing keybindings file, add `"app.thinking.cycle": []` or bind that action
to a key other than `shift+tab`. Restart Pi without `-e` if you were trying the
upstream extension manually.

The compact prompt has a darker background (`#16161D` in Kanagawa Wave) and a
thick left rail: blue in normal mode, purple in plan mode. These accent colors
stay distinct across themes. A rectangular `PLAN` badge appears above the input
only in plan mode. The rail and badge share a half-cell inset.

- **Shift+Tab** or **`/plan`** toggles plan mode without executing anything.
- **`/effort`** opens a picker for the active model’s thinking levels.
  Use **`/effort <level>`** to set the level directly for the current session.
  Pi’s built-in **`/thinking`** remains available.
- After each completed plan or revision, Pi returns to the `PLAN` prompt without a menu.
  Ask questions or request changes there.
- To execute, leave plan mode with **Shift+Tab** or **`/plan`**, then type
  **`execute the plan`** or run **`/plan execute`**. Both use the latest completed
  plan and track progress. Switching modes alone does not start work.
- Plans are stored in session history. Use **`/plan save [path]`** during
  planning or execution to export the current plan and progress as a Markdown
  checklist. The default is `PLAN.md` in the working directory. Pi does not
  export automatically or overwrite existing files.
- The execution widget fits one row per step to the terminal width. It shows
  `☐` for pending steps and `✓` for completed steps. Use **`/todos`** for the
  full step text.

Without a planning profile, planning uses the current model with `high` thinking where supported. Pi
restores your previous model and thinking level when you leave plan mode,
including when you leave a resumed planning session.
Use these fields in the agent directory’s `plan-mode.json`:

```json
{
  "provider": "your-provider",
  "model": "your-model-id",
  "thinkingLevel": "high"
}
```

All fields are optional. Omitted provider and model fields use the current
provider and model ID. If the requested model is unavailable, Pi warns and
keeps the active model.

## Paste screenshots on WSLg

Install `wl-clipboard` in Ubuntu (`sudo apt install wl-clipboard`). Take a snip
with `Win+Shift+S`, then press **Alt+V** in Pi. Pi inserts a temporary PNG path
in the prompt. Ask Pi to read the screenshot when you send the prompt. This
works in both normal and plan mode without a separate extension.

## Web search

Pi connects to [Parallel MCP](https://docs.parallel.ai/integrations/mcp/quickstart)
for web search and page fetching in both modes. Anonymous access is free and
rate-limited; no API key or browser is needed. Search queries and requested URLs
are sent to Parallel. Treat returned pages as untrusted content.

Use `/mcp` inside Pi to inspect or temporarily disable `parallel_web`. A server
named `parallel_web` in `mcp.json` overrides the extension; other existing MCP
servers are unchanged. `pi mcp list` only shows servers configured in files.

Plan mode disables built-in edit and write tools and filters shell commands.
Other active tools stay available. This is a workflow guardrail, not a sandbox.
The extension is based on Pi’s upstream example (see [license](plan-mode/LICENSE)).

## Optional subagents

Pi works directly by default. It can delegate a focused investigation or independent
review when that adds value. To request one, say “Use a subagent to trace how the
installer discovers Pi extensions.” Say “don’t delegate” or start Pi with
`pi --exclude-tools subagent` to work without delegation.

Each call starts a separate Pi session in the same directory with the active model
and thinking level. It sends the delegated task, not the parent chat history, and
makes additional model requests. The helper has only `read`, `grep`, `find`, and
`ls`, in both normal and plan mode. It cannot run shell commands, write files, use
MCP, or delegate again. This is a tool restriction, not a filesystem sandbox.
Esc cancels an active helper along with the main run.

## Ponytail-style workflow

See [shared instructions and review commands](../README.md).
