# AI tool configuration

Link `~/github/ai-boilerplate/agents` as `~/.agents` for shared instructions and skills. Select `ai-configs` in the full installer, or run `./ai-configs/install.sh` from the dotfiles root. This installs configuration, not binaries.

[OpenCode](opencode/README.md), [Pi](pi/README.md), and [OMP](omp/README.md) receive the same [AGENTS.md](AGENTS.md) symlink in their global config directories. It asks the model to read the Caveman-lite instruction before replying and the Ponytail instruction on coding tasks; these are read requests, not automatic includes. Missing instruction files produce installer warnings.

Reviews are opt-in: `/skill:ponytail-review` in Pi or `/ponytail-review` in OMP. No prompts or commands are copied. [Antigravity CLI](antigravity/README.md) has a separate opt-in installer and instruction file.
