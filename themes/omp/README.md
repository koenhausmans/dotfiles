# OMP themes

A dark Kanagawa Wave theme for [oh-my-pi](https://omp.sh) (`omp`), matching the
palette in `themes/alacritty/`. Keep [sources and upstream notices](../SOURCES.md)
with redistributed themes.

Link the JSON files into `~/.omp/agent/themes/` (or `$PI_CODING_AGENT_DIR/themes/`):

```sh
./themes/omp/install.sh
```

The installer skips OMP if `omp` is not on your `PATH`. The
[starter config](../../ai-configs/omp/config.yml) selects Kanagawa Wave for both
terminal appearances. In an existing setup, set both keys in the agent
directory's `config.yml` (or `config.yaml`):

```yaml
theme:
  dark: kanagawa-wave
  light: kanagawa-wave
```

If the theme fails validation, OMP falls back to `dark` and shows a warning.
Use separate agent directories for OMP and [Pi](../pi/README.md); the two theme
files use different formats.
