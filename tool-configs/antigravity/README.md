# Antigravity CLI

Install [`agy`](https://antigravity.google/docs/getting-started/) v1.5.16 or later
and make sure `~/.agents/` contains your shared `instructions/` and `skills/`.
From the dotfiles root, run:

```sh
./tool-configs/antigravity/install.sh
```

This opt-in script links `~/.gemini/config/AGENTS.md` to the shared instruction
entry point in this repo. It copies review-first defaults to
`~/.gemini/antigravity-cli/settings.json` so the CLI can save local preferences.
If a destination differs, choose skip to keep it. Overwrite and backup replace
the whole file, not just individual settings.

## Verify

1. Start `agy` in a repo outside this checkout and sign in. Select a Gemini
   model with `/model`; the CLI remembers your choice.
2. Check that `/skills` lists `keep-it-simple` from `~/.agents/skills/`. Ask the
   agent to summarize its global credential-handling rules to check the shared
   instruction include.
3. Ask for a small test edit and confirm `agy` shows a diff before writing.

The CLI discovers `~/.agents/skills/` directly. For the desktop App, add the
absolute path to that directory in a personal
[`~/.gemini/config/skills.json` manifest](https://antigravity.google/docs/customization-discovery/#discovery-manifests).
Copilot agents, prompts, and `applyTo` rules are not imported as-is.
