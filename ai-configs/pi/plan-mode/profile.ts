import { readFileSync } from "node:fs";
import { join } from "node:path";
import { getAgentDir, type ExtensionAPI, type ExtensionContext } from "@earendil-works/pi-coding-agent";

type ThinkingLevel = ReturnType<ExtensionAPI["getThinkingLevel"]>;

export interface ModelProfile {
	provider?: string;
	model?: string;
	thinkingLevel: ThinkingLevel;
}

const THINKING_LEVELS: readonly ThinkingLevel[] = ["off", "minimal", "low", "medium", "high", "xhigh", "max"];

export function readPlanningProfile(ctx: ExtensionContext): ModelProfile {
	const fallback: ModelProfile = { thinkingLevel: "high" };
	try {
		const config = JSON.parse(readFileSync(join(getAgentDir(), "plan-mode.json"), "utf8"));
		if (!config || typeof config !== "object" || Array.isArray(config)) {
			throw new Error("expected a JSON object");
		}
		const { provider, model, thinkingLevel = fallback.thinkingLevel } = config;
		if ((provider !== undefined && (typeof provider !== "string" || !provider.trim())) ||
			(model !== undefined && (typeof model !== "string" || !model.trim())) ||
			!THINKING_LEVELS.includes(thinkingLevel)) {
			throw new Error("invalid provider, model, or thinkingLevel");
		}
		return { provider, model, thinkingLevel };
	} catch (error) {
		if ((error as NodeJS.ErrnoException).code !== "ENOENT") {
			ctx.ui.notify(`Cannot load plan-mode.json: ${(error as Error).message}. Using defaults.`, "warning");
		}
		return fallback;
	}
}

export function captureProfile(pi: ExtensionAPI, ctx: ExtensionContext): ModelProfile {
	return { provider: ctx.model?.provider, model: ctx.model?.id, thinkingLevel: pi.getThinkingLevel() };
}

export async function selectProfileModel(pi: ExtensionAPI, ctx: ExtensionContext, profile: ModelProfile): Promise<boolean> {
	const provider = profile.provider ?? ctx.model?.provider;
	const id = profile.model ?? ctx.model?.id;
	if ((!profile.provider && !profile.model) || (provider === ctx.model?.provider && id === ctx.model?.id)) return true;

	const model = provider && id ? ctx.modelRegistry.find(provider, id) : undefined;
	try {
		if (model && await pi.setModel(model)) return true;
	} catch {
		// An unavailable model must not prevent planning with the current one.
	}
	ctx.ui.notify(`Model unavailable: ${provider ?? "?"}/${id ?? "?"}. Keeping the current model.`, "warning");
	return false;
}
