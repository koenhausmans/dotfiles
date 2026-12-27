# AI tool configuration

Link `~/github/ai-boilerplate/agents` as `~/.agents` for shared instructions and skills. Select `ai-configs` in the full installer, or run `./ai-configs/install.sh` from the dotfiles root. This installs configuration, not binaries.

[OpenCode](opencode/README.md), [Pi](pi/README.md), and [OMP](omp/README.md) receive the same [AGENTS.md](AGENTS.md) symlink in their global config directories. It asks the model to read the Caveman-lite instruction before replying and the Ponytail instruction on coding tasks; these are read requests, not automatic includes. Missing instruction files produce installer warnings.

Reviews are opt-in: `/skill:ponytail-review` in Pi or `/ponytail-review` in OMP. In OpenCode, ask it to follow `~/.agents/skills/ponytail-review/SKILL.md`. No prompts or commands are copied. [Antigravity CLI](antigravity/README.md) has a separate opt-in installer and instruction file.

## Models

[`models.json`](models.json) holds a `github-copilot` and an `anthropic` profile.
When a Pi or OMP model config is missing, the installer uses the profile of the
only one of these providers that the tool reports as logged in. If it finds both
or neither, it asks; skipping, or running without a terminal, leaves the models
unset. Existing configs are never changed: the installer warns when one names an
unavailable provider and prints the values to use. This needs `jq`, installed by
[mise](../mise/README.md).
