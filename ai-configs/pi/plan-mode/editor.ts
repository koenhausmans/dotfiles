import { CustomEditor, type ExtensionContext, type KeybindingsManager } from "@earendil-works/pi-coding-agent";
import type { EditorTheme, TUI, TuiMouseEvent, TuiMouseEventResult } from "@earendil-works/pi-tui";

function planPrefix(width: number): string {
	if (width >= 16) return "PLAN › ";
	return width >= 8 ? "› " : "";
}

export class PlanEditor extends CustomEditor {
	constructor(tui: TUI, theme: EditorTheme, keybindings: KeybindingsManager, private readonly ctx: ExtensionContext) {
		super(tui, theme, keybindings, { embedWorkingStatus: true });
	}

	render(width: number): string[] {
		const prefix = planPrefix(width);
		if (!prefix) return super.render(width);

		// Reserve the prefix before layout so wrapping and keyboard navigation agree.
		const indent = " ".repeat(prefix.length);
		return super.render(width - prefix.length).map((line, row) =>
			(row === 1 ? this.ctx.ui.theme.fg("warning", prefix) : indent) + line,
		);
	}

	handleMouse(event: TuiMouseEvent): TuiMouseEventResult | undefined {
		const indent = planPrefix(event.width).length;
		return super.handleMouse({ ...event, x: Math.max(0, event.x - indent), width: event.width - indent });
	}
}
