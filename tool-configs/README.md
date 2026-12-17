# Tool configuration

Select `tool-configs` in `./install.sh`, or run from the dotfiles root:

```sh
./tool-configs/install.sh
```

Installs configuration only; binaries are managed by [mise](../mise/README.md).
The server profile excludes this component. Existing files use the shared
skip, overwrite, backup, and diff prompts.

- [bat](bat/README.md): display defaults and file previews.
- [rumdl](rumdl/README.md): global lint rules for Markdown.
- [OpenCode](opencode/README.md): global instructions and initial configuration.
- [Pi](pi/README.md): plan mode, web search, and keyboard shortcuts.
- [oh-my-pi (OMP)](omp/README.md): starter configuration and prompt appearance.
- [Antigravity CLI](antigravity/README.md): opt-in Gemini setup using shared instructions and skills.
