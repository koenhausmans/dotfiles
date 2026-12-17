# Pi

Select `mise` and `tool-configs` in `./install.sh` to install Pi and its
configuration. If Pi is already installed, run `./tool-configs/install.sh`.
The installer links the plan-mode extension and copies `keybindings.json` to
`~/.pi/agent` (or `$PI_CODING_AGENT_DIR`). It does not change settings,
credentials, or sessions. If you keep an existing keybindings file, add
`"app.thinking.cycle": []` or bind that action to a key other than `shift+tab`.
Restart Pi without `-e` if you were trying the upstream extension manually.

- **Shift+Tab** or **`/plan`** switches between planning and implementation.
  The `PLAN ›` label beside the prompt is display-only.
- **`/thinking`** opens Pi’s thinking-level picker.
- Choose **Execute the plan** to approve the plan and start implementation.

Planning uses the current model with `high` thinking where supported. Pi
restores your previous model and thinking level when you leave plan mode,
including when you approve a plan or leave a resumed planning session.
To override the planning defaults, create `plan-mode.json` in the agent directory:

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

Plan mode disables built-in edit and write tools and filters shell commands.
Other active tools stay available. This is a workflow guardrail, not a sandbox.
The extension is based on Pi’s upstream example (see [license](plan-mode/LICENSE)).
