"""Smoke checks for the top-level and component installers."""

import json
import os
import pty
import shutil
import subprocess
import tempfile
import unittest
from pathlib import Path


REPO = Path(__file__).resolve().parents[1]


class InstallerTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory(prefix="dotfiles-install-")
        self.addCleanup(self.tmp.cleanup)
        self.root = Path(self.tmp.name)
        self.log = self.root / "installed"
        shutil.copy2(REPO / "install.sh", self.root / "install.sh")
        shutil.copytree(REPO / "lib", self.root / "lib")

    def run_with_tty(self, args, reply):
        pid, fd = pty.fork()
        if pid == 0:
            os.execve(str(self.root / "install.sh"), [str(self.root / "install.sh"), *args],
                      {**os.environ, "HOME": str(self.root), "INSTALL_LOG": str(self.log)})
        os.write(fd, reply.encode())
        output = bytearray()
        try:
            while chunk := os.read(fd, 4096):
                output.extend(chunk)
        except OSError:
            pass
        os.close(fd)
        self.tty_output = output.decode().replace("\r\n", "\n")
        return os.waitstatus_to_exitcode(os.waitpid(pid, 0)[1])

    def run_vim_installer(self, **env):
        shutil.copytree(REPO / "vim", self.root / "vim")
        commands = self.root / "commands"
        commands.mkdir()
        wget = commands / "wget"
        wget.write_text('#!/usr/bin/env bash\necho "wget:$*" >> "$INSTALL_LOG"\n')
        wget.chmod(0o755)
        return subprocess.run(
            [str(self.root / "vim" / "install.sh")], capture_output=True, text=True, check=False,
            env={**os.environ, "HOME": str(self.root), "INSTALL_LOG": str(self.log),
                 "PATH": f"{commands}:{os.environ['PATH']}", **env})

    def run_zoxide_installer(self, **env):
        if not (self.root / "zoxide").exists():
            shutil.copytree(REPO / "zoxide", self.root / "zoxide")
        return subprocess.run(
            ["bash", str(self.root / "zoxide" / "install.sh")],
            capture_output=True, text=True, check=False,
            env={**os.environ, "HOME": str(self.root), "INSTALL_LOG": str(self.log),
                 "_ZO_DATA_DIR": str(self.root / "data"), "_Z_DATA": str(self.root / ".z"),
                 **env})

    def prepare_zoxide(self):
        mise_bin = self.root / ".local" / "bin" / "mise"
        mise_bin.parent.mkdir(parents=True)
        mise_bin.write_text(
            '#!/usr/bin/env bash\n'
            'while [[ $1 != -- ]]; do shift; done\n'
            'shift; shift\n'
            'printf "%s|%s|%s\\n" "$*" "$_Z_DATA" "$_ZO_DATA_DIR" >> "$INSTALL_LOG"\n'
            'exit "${IMPORT_STATUS:-0}"\n')
        mise_bin.chmod(0o755)

    def run_tool_configs_installer(self, providers=("github-copilot",), **env):
        fakes = self.root / "fakes"
        fakes.mkdir(exist_ok=True)
        rows = "".join(f"{name} model 1M 1K yes yes\\n" for name in providers)
        models = json.dumps({"models": [{"provider": name} for name in providers]})
        for name, output in (("pi", rows), ("omp", models)):
            fake = fakes / name
            fake.write_text(f"#!/usr/bin/env bash\nprintf '{output}'\n")
            fake.chmod(0o755)
        # mise shims resolve slowly, or not at all, under a temporary HOME.
        path = os.pathsep.join(p for p in os.environ["PATH"].split(os.pathsep)
                               if not p.endswith("mise/shims"))
        for name in ("tool-configs", "ai-configs"):
            component = self.root / name
            if not component.exists():
                shutil.copytree(REPO / name, component)
            result = subprocess.run(
                [str(component / "install.sh")], capture_output=True, text=True, check=False,
                start_new_session=True,  # no /dev/tty, so nothing can prompt
                env={**os.environ, "HOME": str(self.root), "XDG_CONFIG_HOME": "",
                     "PI_CODING_AGENT_DIR": "", "DOTFILES_LINK_CHOICE_FILE": "",
                     "PATH": f"{fakes}:{path}", **env})
            if result.returncode:
                return result
        return result

    def test_unknown_argument_is_rejected(self):
        result = subprocess.run([str(self.root / "install.sh"), "minimal"],
                                capture_output=True, text=True, check=False)

        self.assertEqual(result.returncode, 1)
        self.assertIn("Usage:", result.stderr)

    def test_server_profile_runs_only_server_components(self):
        for name in ("bash", "vim", "screen", "tmux", "zoxide", "zsh", "tool-configs", "ai-configs"):
            (self.root / name).mkdir()
            installer = self.root / name / "install.sh"
            installer.write_text(f'#!/usr/bin/env bash\necho "{name}:$DOTFILES_PROFILE" >> "$INSTALL_LOG"\n')
            installer.chmod(0o755)

        self.assertEqual(self.run_with_tty(["server"], "Y"), 0)
        self.assertEqual(sorted(self.log.read_text().split()),
                         sorted(f"{n}:server" for n in ("bash", "vim", "screen", "tmux", "zoxide")))
        self.assertEqual(self.tty_output.count("── "), 5)
        self.assertNotIn("── zsh/install.sh ──", self.tty_output)
        self.assertNotIn("── tool-configs/install.sh ──", self.tty_output)

    def test_full_profile_runs_zoxide_as_a_separate_component(self):
        for name in ("bash", "zsh", "zoxide", "tool-configs", "ai-configs", "bat", "opencode", "unlisted"):
            (self.root / name).mkdir()
            installer = self.root / name / "install.sh"
            installer.write_text(f'#!/usr/bin/env bash\necho "{name}:$DOTFILES_PROFILE" >> "$INSTALL_LOG"\n')
            installer.chmod(0o755)

        for reply, expected in (("Y", ["bash:full", "zsh:full", "zoxide:full", "tool-configs:full", "ai-configs:full"]),
                                ("yynnn", ["bash:full", "zsh:full"])):
            with self.subTest(reply=reply):
                self.log.unlink(missing_ok=True)
                self.assertEqual(self.run_with_tty([], reply), 0)
                self.assertEqual(self.log.read_text().splitlines(), expected)
                self.assertEqual(self.tty_output.count("── "), len(expected))
                for entry in expected:
                    component = entry.split(":")[0]
                    heading = f"\n\033[1;36m── {component}/install.sh ──\033[0m\n\n"
                    self.assertIn(heading, self.tty_output)
                    self.assertLess(self.tty_output.index(heading),
                                    self.tty_output.index(f"Installing \033[1m{component}/install.sh"))
                if reply == "yynnn":
                    self.assertNotIn("── zoxide/install.sh ──", self.tty_output)
                    self.assertNotIn("── tool-configs/install.sh ──", self.tty_output)
                self.assertNotIn("── bat/install.sh ──", self.tty_output)
                self.assertNotIn("── opencode/install.sh ──", self.tty_output)
                self.assertNotIn("── unlisted/install.sh ──", self.tty_output)

    def test_tool_configs_installs_links_and_copies_idempotently(self):
        pi_mcp = self.root / ".pi/agent/mcp.json"
        pi_mcp.parent.mkdir(parents=True)
        pi_mcp.write_text('{"mcpServers":{"existing":{"url":"https://example.com/mcp"}}}\n')
        for _ in range(2):
            result = self.run_tool_configs_installer()
            self.assertEqual(result.returncode, 0, result.stderr)

        component = self.root / "ai-configs"
        config_home = self.root / ".config"
        for source, destination in (
            (self.root / "tool-configs/bat/config", config_home / "bat" / "config"),
            (self.root / "tool-configs/rumdl/rumdl.toml", config_home / "rumdl" / "rumdl.toml"),
            ("AGENTS.md", self.root / ".pi/agent/AGENTS.md"),
            ("AGENTS.md", self.root / ".omp/agent/AGENTS.md"),
            ("AGENTS.md", config_home / "opencode" / "AGENTS.md"),
            ("pi/plan-mode/index.ts", self.root / ".pi/agent/extensions/plan-mode.ts"),
            ("pi/effort.ts", self.root / ".pi/agent/extensions/effort.ts"),
            ("pi/parallel-web.ts", self.root / ".pi/agent/extensions/parallel-web.ts"),
            ("pi/subagent.ts", self.root / ".pi/agent/extensions/subagent.ts"),
            ("omp/plan-badge.ts", self.root / ".omp/agent/extensions/plan-badge.ts"),
        ):
            self.assertTrue(destination.is_symlink())
            self.assertEqual(destination.resolve(), component / source)
        for name in ("opencode.jsonc", "cli.json"):
            destination = config_home / "opencode" / name
            self.assertFalse(destination.is_symlink())
            self.assertEqual(destination.read_bytes(), (component / "opencode" / name).read_bytes())
        pi_keybindings = self.root / ".pi/agent/keybindings.json"
        self.assertFalse(pi_keybindings.is_symlink())
        self.assertEqual(pi_keybindings.read_bytes(), (component / "pi/keybindings.json").read_bytes())
        for name in ("config.yml", "keybindings.yml"):
            destination = self.root / ".omp/agent" / name
            self.assertFalse(destination.is_symlink())
            self.assertTrue(destination.read_text().endswith((component / "omp" / name).read_text()))
            self.assertTrue(os.access(destination, os.W_OK))
        self.assertIn("default: github-copilot/gpt-6.2-sol:high",
                      (self.root / ".omp/agent/config.yml").read_text())
        self.assertEqual(json.loads((self.root / ".pi/agent/settings.json").read_text()),
                         {"theme": "kanagawa-wave", "defaultProvider": "github-copilot",
                          "defaultModel": "gpt-6.2-sol", "defaultThinkingLevel": "high"})
        self.assertEqual(pi_mcp.read_text(), '{"mcpServers":{"existing":{"url":"https://example.com/mcp"}}}\n')
        self.assertFalse((config_home / "opencode" / "opencode.json").exists())
        self.assertFalse((self.root / ".gemini").exists())

    def test_models_follow_the_detected_provider(self):
        result = self.run_tool_configs_installer(providers=("anthropic",))

        self.assertEqual(result.returncode, 0, result.stderr)
        plan = self.root / ".pi/agent/plan-mode.json"
        self.assertEqual(json.loads(plan.read_text()),
                         {"provider": "anthropic", "model": "claude-opus-5-6",
                          "thinkingLevel": "medium"})
        self.assertNotIn("Compare: diff", result.stdout)

        result = self.run_tool_configs_installer(providers=("github-copilot",))

        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn("anthropic", plan.read_text())
        self.assertIn("Provider anthropic", result.stdout)
        self.assertIn("github-copilot/gpt-6.2-astra:medium", result.stdout)

    def test_models_are_omitted_without_a_provider_or_terminal(self):
        result = self.run_tool_configs_installer(providers=())

        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertNotIn("defaultModel\"", (self.root / ".pi/agent/settings.json").read_text())
        self.assertFalse((self.root / ".pi/agent/plan-mode.json").exists())
        self.assertNotIn("modelRoles", (self.root / ".omp/agent/config.yml").read_text())

    def test_antigravity_installs_review_defaults_and_instruction_link(self):
        component = self.root / "ai-configs" / "antigravity"
        shutil.copytree(REPO / "ai-configs" / "antigravity", component)
        env = {**os.environ, "HOME": str(self.root), "DOTFILES_LINK_CHOICE_FILE": ""}

        for _ in range(2):
            result = subprocess.run([str(component / "install.sh")],
                                    capture_output=True, text=True, check=False, env=env)
            self.assertEqual(result.returncode, 0, result.stderr)

        gemini = self.root / ".gemini"
        instructions = gemini / "config" / "AGENTS.md"
        settings = gemini / "antigravity-cli" / "settings.json"
        self.assertTrue(instructions.is_symlink())
        self.assertEqual(instructions.resolve(), component / "AGENTS.md")
        self.assertFalse(settings.is_symlink())
        self.assertEqual(json.loads(settings.read_text()),
                         {"agentMode": "", "toolPermission": "request-review"})

    def test_tool_configs_uses_xdg_and_existing_opencode_json(self):
        config_home = self.root / "custom config"
        opencode = config_home / "opencode"
        opencode.mkdir(parents=True)
        shutil.copy2(REPO / "ai-configs" / "opencode" / "opencode.jsonc",
                     opencode / "opencode.json")

        pi_agent_dir = self.root / "custom pi agent"
        pi_agent_dir.mkdir()
        omp_config = pi_agent_dir / "config.yaml"
        local_settings = "theme: {dark: light}\n"
        omp_config.write_text(local_settings)
        omp_keybindings = pi_agent_dir / "keybindings.yaml"
        local_bindings = "app.plan.toggle: Ctrl+P\n"
        omp_keybindings.write_text(local_bindings)
        choice = self.root / "choice"
        choice.write_text("b\n")

        result = self.run_tool_configs_installer(XDG_CONFIG_HOME=str(config_home),
                                                 PI_CODING_AGENT_DIR=str(pi_agent_dir),
                                                 DOTFILES_LINK_CHOICE_FILE=str(choice))
        self.assertTrue((pi_agent_dir / "extensions/plan-mode.ts").is_symlink())
        self.assertEqual((pi_agent_dir / "extensions/parallel-web.ts").resolve(),
                         self.root / "ai-configs/pi/parallel-web.ts")
        self.assertEqual((pi_agent_dir / "extensions/subagent.ts").resolve(),
                         self.root / "ai-configs/pi/subagent.ts")
        self.assertEqual((pi_agent_dir / "keybindings.json").read_bytes(),
                         (REPO / "ai-configs/pi/keybindings.json").read_bytes())
        self.assertEqual(omp_keybindings.read_bytes(), (REPO / "ai-configs/omp/keybindings.yml").read_bytes())
        self.assertEqual((pi_agent_dir / "keybindings.yaml.backup").read_text(), local_bindings)
        self.assertFalse((pi_agent_dir / "keybindings.yml").exists())
        self.assertFalse((self.root / ".pi").exists())

        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(omp_config.read_text(), local_settings)
        self.assertFalse((pi_agent_dir / "config.yaml.backup").exists())
        self.assertFalse((pi_agent_dir / "config.yml").exists())
        self.assertIn("Compare: diff", result.stdout)
        self.assertFalse((self.root / ".omp").exists())
        self.assertEqual((config_home / "bat" / "config").resolve(),
                         self.root / "tool-configs" / "bat" / "config")
        self.assertEqual((config_home / "rumdl" / "rumdl.toml").resolve(),
                         self.root / "tool-configs" / "rumdl" / "rumdl.toml")
        self.assertTrue((opencode / "AGENTS.md").is_symlink())
        self.assertTrue((opencode / "cli.json").is_file())
        self.assertFalse((opencode / "opencode.jsonc").exists())
        self.assertFalse((self.root / ".config").exists())

    def test_tool_configs_shared_choices_cover_links_and_copies(self):
        config_home = self.root / ".config"
        destinations = (
            config_home / "bat" / "config",
            config_home / "rumdl" / "rumdl.toml",
            config_home / "opencode" / "AGENTS.md",
            config_home / "opencode" / "opencode.jsonc",
            config_home / "opencode" / "cli.json",
            self.root / ".pi/agent/keybindings.json",
            self.root / ".omp/agent/keybindings.yml",
        )
        models = (self.root / ".pi/agent/settings.json", self.root / ".omp/agent/config.yml")
        for destination in destinations + models:
            destination.parent.mkdir(parents=True, exist_ok=True)
            destination.write_text("keep local settings\n")
        fallback = self.root / ".omp/agent/keybindings.yaml"
        fallback.write_text("app.plan.toggle: Ctrl+P\n")
        choice = self.root / "choice"
        choice.write_text("s\n")

        result = self.run_tool_configs_installer(DOTFILES_LINK_CHOICE_FILE=str(choice))

        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn("No default model", result.stdout)
        for destination in destinations + models:
            self.assertEqual(destination.read_text(), "keep local settings\n")
            self.assertFalse(destination.is_symlink())

        choice.write_text("b\n")
        result = self.run_tool_configs_installer(DOTFILES_LINK_CHOICE_FILE=str(choice))

        self.assertEqual(result.returncode, 0, result.stderr)
        for destination in destinations:
            self.assertEqual(Path(str(destination) + ".backup").read_text(), "keep local settings\n")
        self.assertTrue(destinations[0].is_symlink())
        self.assertTrue(destinations[1].is_symlink())
        self.assertTrue(destinations[2].is_symlink())
        self.assertEqual(destinations[3].read_bytes(),
                         (self.root / "ai-configs" / "opencode" / "opencode.jsonc").read_bytes())
        self.assertEqual(destinations[4].read_bytes(),
                         (self.root / "ai-configs" / "opencode" / "cli.json").read_bytes())
        self.assertEqual(destinations[5].read_bytes(),
                         (self.root / "ai-configs" / "pi/keybindings.json").read_bytes())
        self.assertEqual(destinations[6].read_bytes(),
                         (self.root / "ai-configs/omp/keybindings.yml").read_bytes())
        for destination in models:
            self.assertEqual(destination.read_text(), "keep local settings\n")
            self.assertFalse(Path(str(destination) + ".backup").exists())
        self.assertEqual(fallback.read_text(), "app.plan.toggle: Ctrl+P\n")

    def test_tool_configs_leaves_separate_omp_legacy_keybindings_effective(self):
        agent = self.root / ".omp/agent"
        agent.mkdir(parents=True)
        legacy = agent / "keybindings.json"
        bindings = '{"togglePlanMode":"ctrl+p"}\n'
        legacy.write_text(bindings)

        result = self.run_tool_configs_installer()

        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(legacy.read_text(), bindings)
        self.assertFalse((agent / "keybindings.yml").exists())
        self.assertFalse((agent / "keybindings.yaml").exists())
        self.assertIn("Run OMP once to migrate", result.stdout)
        self.assertIn("rerun this installer", result.stdout)
        self.assertTrue((agent / "extensions/plan-badge.ts").is_symlink())

    def test_tool_configs_installs_omp_yaml_beside_shared_pi_json(self):
        agent = self.root / "shared agent"
        agent.mkdir()
        pi_keybindings = agent / "keybindings.json"
        bindings = '{"app.thinking.cycle":"ctrl+t"}\n'
        pi_keybindings.write_text(bindings)
        choice = self.root / "choice"
        choice.write_text("s\n")

        result = self.run_tool_configs_installer(PI_CODING_AGENT_DIR=str(agent),
                                                 DOTFILES_LINK_CHOICE_FILE=str(choice))

        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(pi_keybindings.read_text(), bindings)
        self.assertEqual((agent / "keybindings.yml").read_bytes(),
                         (REPO / "ai-configs/omp/keybindings.yml").read_bytes())

    def test_shell_installers_do_not_install_zoxide(self):
        commands = self.root / "commands"
        commands.mkdir()
        git = commands / "git"
        git.write_text('#!/usr/bin/env bash\nexit 0\n')
        git.chmod(0o755)
        for component, config in (("bash", "bashrc"), ("zsh", "zshrc")):
            with self.subTest(component=component):
                shutil.copytree(REPO / component, self.root / component)
                result = subprocess.run(
                    ["bash", str(self.root / component / "install.sh")],
                    capture_output=True, text=True, check=False,
                    env={**os.environ, "HOME": str(self.root),
                         "PATH": f"{commands}:{os.environ['PATH']}"})

                self.assertEqual(result.returncode, 0, result.stderr)
                self.assertEqual((self.root / f".{config}").resolve(),
                                 self.root / component / config)
                self.assertFalse((self.root / ".local" / "bin" / "zoxide").exists())

    def test_vim_links_full_config_by_default(self):
        result = self.run_vim_installer()

        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual((self.root / ".vimrc").resolve(), self.root / "vim" / "vimrc")
        self.assertFalse(self.log.exists())

    def test_vim_links_minimal_config_for_server(self):
        result = self.run_vim_installer(DOTFILES_PROFILE="server")

        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual((self.root / ".vimrc").resolve(), self.root / "vim" / "vimrc.minimal")
        self.assertIn("apprentice.vim", self.log.read_text())

    def test_zoxide_installed_version_skips_download_and_missing_history(self):
        self.prepare_zoxide()

        result = self.run_zoxide_installer()

        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertFalse(self.log.exists())
        self.assertFalse((self.root / "data" / ".dotfiles-z-imported").exists())

    def test_zoxide_bad_download_preserves_existing_binary(self):
        (self.root / ".z").write_text("/example|1|1234567890\n")

        result = self.run_zoxide_installer()

        self.assertNotEqual(result.returncode, 0)
        self.assertIn("Could not import", result.stderr)
        self.assertFalse(self.log.exists())
        self.assertFalse((self.root / "data" / ".dotfiles-z-imported").exists())

    def test_zoxide_imports_history_once_and_preserves_legacy_files(self):
        self.prepare_zoxide()
        history = "/home/example/Downloads|4|1234567890\n"
        (self.root / ".z").write_text(history)
        checkout = self.root / ".local" / "share" / "z"
        checkout.mkdir(parents=True)
        (checkout / "custom").write_text("keep me")

        for _ in range(2):
            result = self.run_zoxide_installer()
            self.assertEqual(result.returncode, 0, result.stderr)

        self.assertEqual(self.log.read_text().splitlines(), [
            f"import --merge z|{self.root / '.z'}|{self.root / 'data'}"])
        self.assertEqual((self.root / ".z").read_text(), history)
        self.assertEqual((checkout / "custom").read_text(), "keep me")
        self.assertTrue((self.root / "data" / ".dotfiles-z-imported").is_file())

    def test_zoxide_failed_import_can_be_retried(self):
        self.prepare_zoxide()
        (self.root / ".z").write_text("/example|1|1234567890\n")

        result = self.run_zoxide_installer(IMPORT_STATUS="1")

        self.assertNotEqual(result.returncode, 0)
        self.assertIn("Could not import", result.stderr)
        self.assertFalse((self.root / "data" / ".dotfiles-z-imported").exists())
        result = self.run_zoxide_installer()
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertTrue((self.root / "data" / ".dotfiles-z-imported").exists())

    def test_zoxide_installer_uses_custom_history_and_data_paths(self):
        self.prepare_zoxide()
        history = self.root / "old history"
        history.write_text("/example|1|1234567890\n")
        data = self.root / "new data"

        result = self.run_zoxide_installer(_Z_DATA=str(history), _ZO_DATA_DIR=str(data))

        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(self.log.read_text().strip(), f"import --merge z|{history}|{data}")
        self.assertTrue((data / ".dotfiles-z-imported").is_file())


if __name__ == "__main__":
    unittest.main()
