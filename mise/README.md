# mise

[mise](https://mise.jdx.dev/) manages runtimes, CLI tools, and editor tooling.
Select `mise` in `./install.sh` to install the mise binary and all configured tools.

## Tools

Configured in [`config.toml`](config.toml), symlinked to `~/.config/mise/config.toml`:

| Category | Tools |
|---|---|
| Runtimes | Node.js LTS, Neovim, Rust stable (via rustup) |
| CLI | bat, fd, fzf, jq, ripgrep, shellcheck, shfmt, stylua, tmux, zoxide, OpenCode, pi, oh-my-pi (`omp`) |
| Editor | ruff, rumdl, uv, lua-language-server |
| npm | basedpyright, prettier, TypeScript 7+ (`tsc` and its built-in language server), vscode-langservers-extracted, yaml-language-server |
| pipx (via uv) | yamllint |
| conda | bear |

OpenCode requires mise **2026.10.9+**. The `opencode` entry installs v2 through
`@opencode/cli` and allows its required postinstall script. See
[OpenCode setup](../ai-configs/opencode/README.md) for configuration.

For Rust components not included in the stable toolchain, run:

```sh
rustup component add rust-analyzer rust-src
```

## Shell activation

`mise activate` is added to Zsh, Bash, and Fish by their respective installers,
making all tools available on `PATH` in every new shell session.

## Add or update tools

Edit `mise/config.toml` and run `mise install` to pick up the change.
