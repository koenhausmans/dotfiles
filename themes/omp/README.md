# omp themes

A dark Kanagawa Wave theme for [oh-my-pi](https://omp.sh) (`omp`), matching the
palette in `themes/alacritty/`. Keep [sources and upstream notices](../SOURCES.md)
with redistributed themes.

Link the JSON files into `~/.omp/agent/themes/` (or `$PI_CODING_AGENT_DIR/themes/`):

```sh
./themes/omp/install.sh
```

The installer skips omp if `omp` is not on your `PATH`. Select the theme in
omp under **Settings → Appearance → Dark Theme**, or set it in
`~/.omp/agent/config.yml`:

```yaml
theme:
  dark: kanagawa-wave
```

If the theme fails validation, omp falls back to `dark` and shows a warning.
