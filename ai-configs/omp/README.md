# oh-my-pi (OMP)

Select `ai-configs` and `themes` in `./install.sh`. For standalone setup, put
`omp` on `PATH`, then run these from the dotfiles root before launching OMP:

```sh
./ai-configs/install.sh
./themes/omp/install.sh
```

The tool config installer can run without `omp`. It creates `~/.omp/agent/config.yml`
from [`config.yml`](config.yml); if only `config.yaml` exists there, it uses that file
instead. See [shared instructions and review commands](../README.md). To inspect
the entry point in a fresh main session, run `omp render-system | grep -F 'caveman.instructions.md'`.

Set `PI_CODING_AGENT_DIR` to use a different agent directory, and use the same
value for both installers. See [OMP themes](../../themes/omp/README.md) to
install and select Kanagawa Wave on an existing OMP setup.

A new config gets its model roles from the [provider profile](../README.md#models):

| Profile | Default (`high`) | Plan (`medium`) | Advisor (`high`) |
| --- | --- | --- | --- |
| `github-copilot` | `gpt-6.2-sol` | `gpt-6.2-astra` | `gpt-6.2-astra` |
| `anthropic` | `claude-sonnet-5-6` | `claude-opus-5-6` | `claude-opus-5-6` |

Edit the installed copy to set this machine's models and preferences. Reinstalling
does not merge or overwrite it. When other settings differ from the starter, the installer
prints a compare command; copy over the keys you want. If you have a legacy
`settings.json`, let OMP migrate it before installing the starter.

## Prompt appearance

The installer links the plan badge extension and copies [`keybindings.yml`](keybindings.yml).
If only `keybindings.yaml` exists, the installer uses that file instead. If you
keep a custom keymap, add both entries from the linked file. Restart OMP to
load the extension and bindings.

If a separate OMP directory has only `keybindings.json`, run OMP once to migrate
it, then rerun the installer. In a shared agent directory, Pi keeps its JSON
keymap and OMP uses YAML.

- **Composer:** the `field` input layout rather than a full box.
- **Plan mode:** Press **Shift+Tab** or enter `/plan` to toggle without approving
  or executing a plan. The field's end caps match the `PLAN` badge above it
  (violet in Kanagawa Wave). Leaving plan mode removes the badge and restores
  your configured composer. The thinking-level cycle has no shortcut.
- **Symbols:** Nerd Font glyphs. Select a Nerd Font in your terminal.
- **Status line:** OMP's default preset with thin Powerline separators. Plain
  layouts can use a dot instead. The embedded context indicator applies to box
  composers only.
