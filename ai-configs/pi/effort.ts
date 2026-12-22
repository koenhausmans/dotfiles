import { getSupportedThinkingLevels } from "@earendil-works/pi-ai";
import type { ExtensionAPI } from "@earendil-works/pi-coding-agent";

export default function effortExtension(pi: ExtensionAPI) {
	pi.registerCommand("effort", {
		description: "Set the session thinking level",
		handler: async (args, ctx) => {
			if (!ctx.model) {
				ctx.ui.notify("Select a model before setting its thinking level.", "warning");
				return;
			}

			const levels = getSupportedThinkingLevels(ctx.model);
			let requested = args.trim().toLowerCase();
			if (!requested) {
				if (!ctx.hasUI) return;
				const selected = await ctx.ui.select(`Thinking level (current: ${pi.getThinkingLevel()})`, levels);
				if (selected === undefined) return;
				requested = selected;
			}

			const level = levels.find((candidate) => candidate === requested);
			if (level === undefined) {
				ctx.ui.notify(`Unsupported thinking level "${requested}". Available: ${levels.join(", ")}.`, "error");
				return;
			}
			pi.setThinkingLevel(level);
			ctx.ui.notify(`Thinking level: ${level}`, "info");
		},
	});
}
