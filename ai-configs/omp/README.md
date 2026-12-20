# oh-my-pi (OMP)

Select `ai-configs` and `themes` in `./install.sh`. For standalone setup, put
`omp` on `PATH`, then run these from the dotfiles root before launching OMP:

```sh
./ai-configs/install.sh
./themes/omp/install.sh
```

The tool config installer can run without `omp`. It copies [`config.yml`](config.yml)
to `~/.omp/agent/config.yml`; if only `config.yaml` exists there, it uses that file
instead. See [shared instructions and review commands](../README.md). To inspect
the entry point in a fresh main session, run `omp render-system | grep -F 'caveman.instructions.md'`.

Set `PI_CODING_AGENT_DIR` to use a different agent directory, and use the same
value for both installers. The theme installer links Kanagawa Wave separately.
If the theme is missing or invalid, OMP falls back to its built-in `dark` theme.
See [OMP themes](../../themes/omp/README.md) to install and select the palette on
an existing OMP setup.

Edit the writable copy for local preferences. If you have a customized config,
choose `D` to view the diff, then skip and apply only the keys you want. Overwrite
and backup replace the whole file; the installer does not merge settings. If you
have a legacy `settings.json`, let OMP migrate it before installing the starter.

## Prompt appearance

- **Palette:** Kanagawa Wave with blue accents on dark terminals; built-in Light
  on light terminals.
- **Composer:** the `field` input layout rather than a full box.
- **Symbols:** Nerd Font glyphs. Select a Nerd Font in your terminal.
- **Status line:** OMP's default preset with thin Powerline separators. Plain
  layouts can use a dot instead. The embedded context indicator applies to box
  composers only.
