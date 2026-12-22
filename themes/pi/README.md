# Pi themes

Kanagawa Wave for [Pi](https://pi.dev) matches the [Alacritty palette](../alacritty/kanagawa-wave.toml).
Keep [sources and upstream notices](../SOURCES.md) with redistributed themes.

```sh
./themes/pi/install.sh
```

The installer links the theme into `~/.pi/agent/themes/` (or
`$PI_CODING_AGENT_DIR/themes/`) and skips Pi if `pi` is not on your `PATH`.
Use separate agent directories for Pi and [OMP](../omp/README.md); the two theme
files use different formats.

The [starter settings](../../ai-configs/pi/settings.json) select `kanagawa-wave`.
If you already have Pi settings, open `/settings` and choose **Theme → kanagawa-wave**.
The theme works best with a dark terminal background.
