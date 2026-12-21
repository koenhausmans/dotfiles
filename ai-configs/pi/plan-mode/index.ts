/**
 * Plan Mode Extension
 *
 * Adapted from the Pi 1.10.0 plan-mode example (MIT; see LICENSE).
 * Planning disables built-in write tools but is not a security sandbox.
 *
 * Features:
 * - /plan or Shift+Tab to toggle; /plan execute to approve the latest plan
 * - Optional model and thinking profile for planning
 * - Bash restricted to allowlisted read-only commands
 * - Extracts numbered plan steps from "Plan:" sections
 * - Plain-text checkmarks to complete steps during execution
 * - Progress tracking widget during execution
 */

import type { AgentMessage } from "@earendil-works/pi-agent-core";
import type { AssistantMessage, TextContent } from "@earendil-works/pi-ai";
import type { ExtensionAPI, ExtensionContext } from "@earendil-works/pi-coding-agent";
import { Text } from "@earendil-works/pi-tui";
import { PlanEditor } from "./editor.ts";
import { captureProfile, readPlanningProfile, selectProfileModel, type ModelProfile } from "./profile.ts";
import { allStepsComplete, extractTodoItems, formatCompletedStep, isSafeCommand, markCompletedSteps, TODO_COMPLETE, type TodoItem } from "./utils.ts";

// Tools
const PLAN_MODE_TOOLS = ["read", "bash", "grep", "find", "ls", "questionnaire"];
const NORMAL_MODE_TOOLS = ["read", "bash", "edit", "write"];
const PLAN_MODE_DISABLED_TOOLS = new Set<string>(["edit", "write"]);
const PLAN_MANAGED_TOOLS = new Set<string>([...PLAN_MODE_TOOLS, ...NORMAL_MODE_TOOLS]);
const TODO_PENDING = "☐";
const COMPLETION_INSTRUCTION = `After completing a step, write "${TODO_COMPLETE} " followed by its exact text from the list, without the number or any completion label.`;

interface PlanModeState {
	enabled: boolean;
	todos?: TodoItem[];
	executing?: boolean;
	toolsBeforePlanMode?: string[];
	implementationProfile?: ModelProfile;
}

// Type guard for assistant messages
function isAssistantMessage(m: AgentMessage): m is AssistantMessage {
	return m.role === "assistant" && Array.isArray(m.content);
}

// Execution markers can appear in thinking blocks as well as visible text.
function getTextContent(message: AssistantMessage): string {
	return message.content
		.map((block) => {
			if (block.type === "text") return block.text;
			if (block.type === "thinking") return (block as { thinking?: string }).thinking ?? "";
			return "";
		})
		.join("\n");
}

export default function planModeExtension(pi: ExtensionAPI): void {
	let planModeEnabled = false;
	let executionMode = false;
	let todoItems: TodoItem[] = [];
	let finishedPlanningReply: AssistantMessage | undefined;
	let toolsBeforePlanMode: string[] | undefined;
	let implementationProfile: ModelProfile | undefined;
	let switchingMode = false;
	type EditorFactory = NonNullable<ReturnType<ExtensionContext["ui"]["getEditorComponent"]>>;
	let planEditor: EditorFactory | undefined;
	let previousEditor: EditorFactory | undefined;

	pi.registerMessageRenderer("plan-complete", (message, { outputPad }) => {
		if (typeof message.content === "string" && message.content.startsWith(`${TODO_COMPLETE} `)) {
			return new Text(message.content, outputPad, 0);
		}
		return undefined;
	});

	pi.registerFlag("plan", {
		description: "Start in plan mode (read-only exploration)",
		type: "boolean",
		default: false,
	});

	function updateStatus(ctx: ExtensionContext): void {
		if (!ctx.hasUI) return;
		const currentEditor = ctx.ui.getEditorComponent();
		if (planModeEnabled && (!planEditor || currentEditor !== planEditor)) {
			previousEditor = currentEditor;
			planEditor = (tui, theme, keybindings) => new PlanEditor(tui, theme, keybindings, ctx);
			ctx.ui.setEditorComponent(planEditor);
		} else if (!planModeEnabled && planEditor) {
			if (currentEditor === planEditor) ctx.ui.setEditorComponent(previousEditor);
			planEditor = undefined;
			previousEditor = undefined;
		}

		// Footer status shows execution progress only.
		if (executionMode && todoItems.length > 0) {
			const completed = todoItems.filter((t) => t.completed).length;
			ctx.ui.setStatus("plan-mode", ctx.ui.theme.fg("accent", `📋 ${completed}/${todoItems.length}`));
		} else {
			ctx.ui.setStatus("plan-mode", undefined);
		}

		// Widget showing todo list
		if (executionMode && todoItems.length > 0) {
			const lines = todoItems.map((item) => {
				const text = item.text.length > 60 ? `${item.text.slice(0, 57)}...` : item.text;
				if (item.completed) {
					return `${TODO_COMPLETE} ${ctx.ui.theme.fg("muted", ctx.ui.theme.strikethrough(text))}`;
				}
				return `${TODO_PENDING} ${text}`;
			});
			ctx.ui.setWidget("plan-todos", lines);
		} else {
			ctx.ui.setWidget("plan-todos", undefined);
		}
	}

	function uniqueToolNames(toolNames: string[]): string[] {
		return [...new Set(toolNames)];
	}

	function getPlanModeTools(activeToolNames: string[]): string[] {
		return uniqueToolNames([
			...activeToolNames.filter((name) => !PLAN_MODE_DISABLED_TOOLS.has(name)),
			...PLAN_MODE_TOOLS,
		]);
	}

	function getNormalModeTools(activeToolNames: string[]): string[] {
		return uniqueToolNames([
			...NORMAL_MODE_TOOLS,
			...activeToolNames.filter((name) => !PLAN_MANAGED_TOOLS.has(name)),
		]);
	}

	function enablePlanModeTools(): void {
		if (toolsBeforePlanMode === undefined) {
			toolsBeforePlanMode = pi.getActiveTools();
		}
		pi.setActiveTools(getPlanModeTools(toolsBeforePlanMode));
	}

	function restoreNormalModeTools(): void {
		const activeTools = pi.getActiveTools();
		pi.setActiveTools(toolsBeforePlanMode
			? uniqueToolNames([...toolsBeforePlanMode, ...activeTools.filter((name) => !PLAN_MANAGED_TOOLS.has(name))])
			: getNormalModeTools(activeTools));
		toolsBeforePlanMode = undefined;
	}

	function persistState(): void {
		pi.appendEntry("plan-mode", {
			enabled: planModeEnabled,
			todos: todoItems,
			executing: executionMode,
			toolsBeforePlanMode,
			implementationProfile,
		} satisfies PlanModeState);
	}

	async function enterPlanMode(ctx: ExtensionContext): Promise<void> {
		planModeEnabled = true;
		enablePlanModeTools();
		implementationProfile = captureProfile(pi, ctx);
		const profile = readPlanningProfile(ctx);
		await selectProfileModel(pi, ctx, profile);
		pi.setThinkingLevel(profile.thinkingLevel);
	}

	async function leavePlanMode(ctx: ExtensionContext): Promise<boolean> {
		if (implementationProfile) {
			if (!(await selectProfileModel(pi, ctx, implementationProfile))) {
				ctx.ui.notify("Could not restore the implementation model. Staying in plan mode.", "warning");
				return false;
			}
			pi.setThinkingLevel(implementationProfile.thinkingLevel);
			implementationProfile = undefined;
		}
		planModeEnabled = false;
		restoreNormalModeTools();
		return true;
	}

	async function togglePlanMode(ctx: ExtensionContext): Promise<void> {
		if (switchingMode || !ctx.isIdle()) {
			ctx.ui.notify("Wait until Pi is idle to switch modes.", "warning");
			return;
		}
		switchingMode = true;
		try {
			if (planModeEnabled) {
				if (!(await leavePlanMode(ctx))) return;
				ctx.ui.notify("Plan mode disabled. Implementation tools restored.");
			} else {
				await enterPlanMode(ctx);
				ctx.ui.notify("Plan mode enabled. Built-in write tools disabled.");
			}
			executionMode = false;
			todoItems = [];
			updateStatus(ctx);
			persistState();
		} finally {
			switchingMode = false;
		}
	}

	async function executePlan(ctx: ExtensionContext): Promise<void> {
		if (switchingMode || !ctx.isIdle()) {
			ctx.ui.notify("Wait until Pi is idle to execute the plan.", "warning");
			return;
		}
		if (!planModeEnabled || todoItems.length === 0) {
			ctx.ui.notify("No completed plan to execute in plan mode.", "info");
			return;
		}

		switchingMode = true;
		try {
			if (!(await leavePlanMode(ctx))) return;
			executionMode = true;
			updateStatus(ctx);
			persistState();

			const todoList = todoItems.map((t) => `${t.step}. ${TODO_PENDING} ${t.text}`).join("\n");
			pi.sendMessage({
				customType: "plan-todo-list",
				content: `**Plan Steps (${todoItems.length}):**\n\n${todoList}`,
				display: true,
			}, { triggerTurn: false });
			pi.sendMessage({
				customType: "plan-mode-execute",
				content: `Execute the approved plan in order, starting with step 1.\n${COMPLETION_INSTRUCTION}`,
				display: true,
			}, { triggerTurn: true });
		} finally {
			switchingMode = false;
		}
	}

	pi.registerCommand("plan", {
		description: "Toggle plan mode or use /plan execute to approve the latest plan",
		handler: async (args, ctx) => {
			switch (args.trim()) {
				case "": return togglePlanMode(ctx);
				case "execute": return executePlan(ctx);
				default: ctx.ui.notify("Usage: /plan or /plan execute", "warning");
			}
		},
	});

	pi.registerCommand("todos", {
		description: "Show current plan todo list",
		handler: async (_args, ctx) => {
			if (todoItems.length === 0) {
				ctx.ui.notify("No todos. Create a plan first with /plan", "info");
				return;
			}
			const list = todoItems.map((item, i) => `${i + 1}. ${item.completed ? TODO_COMPLETE : TODO_PENDING} ${item.text}`).join("\n");
			ctx.ui.notify(`Plan Progress:\n${list}`, "info");
		},
	});

	pi.registerShortcut("shift+tab", {
		description: "Toggle plan mode",
		handler: async (ctx) => togglePlanMode(ctx),
	});

	// Block destructive bash commands in plan mode
	pi.on("tool_call", async (event) => {
		if (!planModeEnabled || event.toolName !== "bash") return;

		const command = event.input.command as string;
		if (!isSafeCommand(command)) {
			return {
				block: true,
				reason: `Plan mode: command blocked (not allowlisted). Use /plan to disable plan mode first.\nCommand: ${command}`,
			};
		}
	});

	// Filter out stale plan mode context when not in plan mode
	pi.on("context", async (event) => {
		if (planModeEnabled) return;

		return {
			messages: event.messages.filter((m) => {
				const msg = m as AgentMessage & { customType?: string };
				if (msg.customType === "plan-mode-context") return false;
				if (msg.role !== "user") return true;

				const content = msg.content;
				if (typeof content === "string") {
					return !content.includes("[PLAN MODE ACTIVE]");
				}
				if (Array.isArray(content)) {
					return !content.some(
						(c) => c.type === "text" && (c as TextContent).text?.includes("[PLAN MODE ACTIVE]"),
					);
				}
				return true;
			}),
		};
	});

	// Inject plan/execution context before a user prompt. Runs started by custom messages, such as
	// background task notifications, skip it: the context from the last prompt is still in the
	// conversation, and adding it again on every notification would only repeat it.
	pi.on("before_agent_start", async (event) => {
		if (event.messageType !== "user") return;

		if (planModeEnabled) {
			return {
				message: {
					customType: "plan-mode-context",
					content: `[PLAN MODE ACTIVE]
You are in plan mode - a read-only exploration mode for safe code analysis.

Restrictions:
- Built-in edit and write tools are disabled
- Other currently active tools remain available
- Bash is restricted to an allowlist of read-only commands

Answer ordinary questions directly. Ask clarifying questions when requirements are unclear.
Only use a "Plan:" header when presenting a complete plan or revision. Put all numbered steps in the visible reply, one step per line:

Plan:
1. First step description
2. Second step description
...

Do NOT attempt to make changes - just describe what you would do.`,
					display: false,
				},
			};
		}

		if (executionMode && todoItems.length > 0) {
			const remaining = todoItems.filter((t) => !t.completed);
			const todoList = remaining.map((t) => `${t.step}. ${t.text}`).join("\n");
			return {
				message: {
					customType: "plan-execution-context",
					content: `[EXECUTING PLAN - Full tool access enabled]

Remaining steps:
${todoList}

Execute each step in order.
${COMPLETION_INSTRUCTION}`,
					display: false,
				},
			};
		}
	});

	// Track progress after each turn
	pi.on("turn_end", async (event, ctx) => {
		if (!executionMode || todoItems.length === 0) return;
		if (!isAssistantMessage(event.message)) return;

		markCompletedSteps(getTextContent(event.message), todoItems);
		// Always refresh: cheap, keeps the widget consistent even when nothing matched.
		updateStatus(ctx);
		persistState();
	});

	// Capture only the current low-level run's final reply. Wait to prompt until
	// retries and queued follow-ups have finished.
	pi.on("agent_end", async (event, ctx) => {
		const lastAssistant = event.messages.findLast(isAssistantMessage);
		finishedPlanningReply = planModeEnabled ? lastAssistant : undefined;

		// Check if execution is complete
		if (executionMode && todoItems.length > 0) {
			// Fallback: the model wrapped up without individual step markers.
			if (lastAssistant && allStepsComplete(getTextContent(lastAssistant), todoItems)) {
				for (const t of todoItems) t.completed = true;
			}
			if (todoItems.every((t) => t.completed)) {
				const completedList = todoItems.map((t) => formatCompletedStep(t.text)).join("\n");
				pi.sendMessage(
					{ customType: "plan-complete", content: completedList, display: true },
					// nextTurn: delivered with the next user prompt instead of triggering an
					// extra (expensive, reasoning-max) LLM turn to acknowledge the card.
					{ deliverAs: "nextTurn" },
				);
				executionMode = false;
				todoItems = [];
				updateStatus(ctx);
				persistState(); // Save cleared state so resume doesn't restore old execution mode
			}
		}
	});

	pi.on("agent_settled", async (event, ctx) => {
		const reply = finishedPlanningReply;
		finishedPlanningReply = undefined;
		if (!planModeEnabled || event.aborted || reply?.stopReason !== "stop") return;

		const visibleText = reply.content.flatMap((block) => block.type === "text" ? [block.text] : []).join("\n");
		const extracted = extractTodoItems(visibleText);
		if (extracted.length === 0) return;

		todoItems = extracted;
		persistState();
		if (!ctx.hasUI) return;

		const execute = "Exit plan mode and execute";
		const choice = await ctx.ui.select("Plan ready — what next?", ["Keep planning", execute]);
		if (choice === execute && todoItems === extracted) await executePlan(ctx);
	});

	// Restore state on session start/resume
	pi.on("session_start", async (_event, ctx) => {
		const entries = ctx.sessionManager.getEntries();

		// Restore persisted state
		const planModeEntry = entries
			.filter((e: { type: string; customType?: string }) => e.type === "custom" && e.customType === "plan-mode")
			.pop() as { data?: PlanModeState } | undefined;

		const state = planModeEntry?.data;
		planModeEnabled = state?.enabled ?? (pi.getFlag("plan") === true);
		todoItems = state?.todos ?? [];
		executionMode = state?.executing ?? false;
		toolsBeforePlanMode = state?.toolsBeforePlanMode;
		implementationProfile = state?.implementationProfile;

		// On resume: re-scan messages to rebuild completion state
		// Only scan messages after the last "plan-mode-execute" to ignore markers from previous plans.
		const isResume = planModeEntry !== undefined;
		if (isResume && executionMode && todoItems.length > 0) {
			// Find the index of the last plan-mode-execute entry (marks when current execution started)
			let executeIndex = -1;
			for (let i = entries.length - 1; i >= 0; i--) {
				const entry = entries[i] as { type: string; customType?: string };
				if (entry.customType === "plan-mode-execute") {
					executeIndex = i;
					break;
				}
			}

			// Only scan messages after the execute marker
			const messages: AssistantMessage[] = [];
			for (let i = executeIndex + 1; i < entries.length; i++) {
				const entry = entries[i];
				if (entry.type === "message" && "message" in entry && isAssistantMessage(entry.message as AgentMessage)) {
					messages.push(entry.message as AssistantMessage);
				}
			}
			const allText = messages.map(getTextContent).join("\n");
			markCompletedSteps(allText, todoItems);
		}

		if (planModeEnabled) {
			// Pi restores the active model and thinking level from session history.
			// Keep the saved implementation profile instead of capturing the planning model.
			if (implementationProfile) {
				enablePlanModeTools();
			} else {
				await enterPlanMode(ctx);
				persistState();
			}
		}
		updateStatus(ctx);
	});
}
