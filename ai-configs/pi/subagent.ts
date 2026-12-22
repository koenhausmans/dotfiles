import { getAgentDir, truncateHead, type ExtensionAPI } from "@earendil-works/pi-coding-agent";
import { Type } from "typebox";

function result(text: string, isError = false) {
	const output = truncateHead(text, { maxBytes: 16 * 1024, maxLines: 400 });
	return {
		content: [{ type: "text" as const, text: output.content + (output.truncated ? "\n[Subagent output truncated]" : "") }],
		details: undefined,
		isError,
	};
}

export default function (pi: ExtensionAPI): void {
	pi.registerTool({
		name: "subagent",
		label: "Read-only Subagent",
		description: "Delegate one bounded codebase question to a separate read-only Pi session. Returns up to 16 KiB or 400 lines.",
		promptSnippet: "Optionally delegate a bounded read-only investigation or independent review",
		promptGuidelines: [
			"Work directly by default. Use subagent if the user requests delegation or if a separate read-only investigation or independent review would materially help. Do not use subagent if the user asks you not to delegate.",
			"Give subagent one specific question with only the context it needs, no credentials. Check its findings before relying on them; if it fails, continue directly when possible.",
		],
		parameters: Type.Object({
			task: Type.String({ minLength: 1, maxLength: 8000, description: "Specific question and any relevant paths or context the helper needs." }),
		}),
		async execute(_id, { task }, signal, onUpdate, ctx) {
			if (signal?.aborted) return result("Subagent cancelled.", true);
			if (!ctx.model) return result("Subagent needs an active model.", true);
			if (!task.trim()) return result("Subagent needs a specific question.", true);

			onUpdate?.(result("Subagent investigating…"));
			try {
				const child = await pi.exec("pi", [
					"--print", "--no-session", "--offline", "--no-approve",
					"--no-extensions", "--no-mcp", "--no-skills", "--no-prompt-templates", "--no-context-files", "--no-themes",
					"--tools", "read,grep,find,ls", "--agent-dir", getAgentDir(),
					"--provider", ctx.model.provider, "--model", ctx.model.id, "--thinking", ctx.thinkingLevel,
					"--append-system-prompt", "Answer only the delegated question. Return concise findings with file paths and line numbers. Do not read or reveal credentials.",
					"--", `Task: ${task}`,
				], { cwd: ctx.cwd, signal, timeout: 180_000, maxBuffer: 128 * 1024 });

				if (signal?.aborted) return result("Subagent cancelled.", true);
				if (child.truncated) return result("Subagent exceeded its output limit.", true);
				if (child.killed) return result("Subagent timed out.", true);
				if (child.code !== 0) {
					const diagnostic = child.stderr.trim();
					return result(`Subagent failed (exit ${child.code}).${diagnostic ? `\n${diagnostic}` : ""}`, true);
				}
				return child.stdout.trim() ? result(child.stdout.trim()) : result("Subagent returned no findings.", true);
			} catch (error) {
				if (signal?.aborted) return result("Subagent cancelled.", true);
				return result(`Could not run subagent: ${error instanceof Error ? error.message : String(error)}`, true);
			}
		},
	});
}
