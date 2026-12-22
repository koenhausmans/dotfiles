import { CustomEditor, type ExtensionContext, type KeybindingsManager } from "@earendil-works/pi-coding-agent";
import { mixColors, parseColor, visibleWidth, type EditorTheme, type TUI, type TuiMouseEvent, type TuiMouseEventResult } from "@earendil-works/pi-tui";

const HALF_BLOCK = "▐";
const NORMAL_ACCENT = parseColor("#7e9cd8");
const PLAN_ACCENT = parseColor("#957fb8");
const DARK_FIELD = parseColor("#16161d");

export class PromptEditor extends CustomEditor {
	private gutter = 0;
	private topHidden = false;
	private bottomRow = 0;
	private bottomBorder = "";

	constructor(tui: TUI, theme: EditorTheme, keybindings: KeybindingsManager, private readonly ctx: ExtensionContext,
		private readonly isPlanning: () => boolean) {
		super(tui, theme, keybindings, { embedWorkingStatus: true });
	}

	protected renderTopBorder(width: number, hiddenLineCount: number): string {
		width += this.gutter;
		let badge = "";
		if (this.isPlanning()) {
			const theme = this.ctx.ui.theme;
			const inset = this.gutter ? theme.style(HALF_BLOCK, { fg: PLAN_ACCENT }) : "";
			const labelWidth = width - visibleWidth(inset);
			const label = (labelWidth >= 5 ? " PLAN " : "PLAN").slice(0, labelWidth);
			const cap = labelWidth - label.length >= visibleWidth("▌") ? theme.style("▌", { fg: PLAN_ACCENT }) : "";
			badge = inset + theme.style(label, { fg: DARK_FIELD, bg: PLAN_ACCENT, bold: true }) + cap;
			width -= visibleWidth(badge) + 1;
		}
		if (width < 1) return badge;
		const line = super.renderTopBorder(width, hiddenLineCount);
		if (!hiddenLineCount && line === this.borderColor("─".repeat(width))) return badge;
		return badge ? `${badge} ${line}` : line;
	}

	protected renderBottomBorder(width: number, hiddenLineCount: number): string {
		this.bottomBorder = hiddenLineCount ? super.renderBottomBorder(width, hiddenLineCount) : "";
		// Leave a marker in the base layout so input and autocomplete stay separate.
		return "";
	}

	render(width: number): string[] {
		if (width < 1) return [];
		const theme = this.ctx.ui.theme;
		const accent = this.isPlanning() ? PLAN_ACCENT : NORMAL_ACCENT;
		const bg = theme.appearance === "light"
			? mixColors(theme.colors.userMessageBg, theme.colors.text, 0.1)
			: DARK_FIELD;
		this.gutter = width >= 5 ? visibleWidth(HALF_BLOCK) + 1 : 0;
		const indent = " ".repeat(this.gutter);
		const rail = this.gutter ? theme.style(HALF_BLOCK, { fg: accent }) + theme.style(" ", { bg }) : "";

		// Reserve columns before base layout so wrapping and cursor movement agree.
		const lines = super.render(width - this.gutter);
		this.topHidden = !lines[0];
		const bottom = lines.indexOf("", 1);
		this.bottomRow = bottom - Number(this.topHidden);
		return lines.flatMap((line, row) => {
			if (row === 0) return line ? [line] : [];
			if (row === bottom) return this.bottomBorder ? [indent + this.bottomBorder] : [];
			if (row > bottom) return [indent + line];
			return [rail + theme.style(line, { fg: "text", bg })];
		});
	}

	handleMouse(event: TuiMouseEvent): TuiMouseEventResult | undefined {
		const bottomHidden = !this.bottomBorder;
		return super.handleMouse({
			...event,
			x: Math.max(0, event.x - this.gutter),
			y: event.y + Number(this.topHidden) + Number(bottomHidden && event.y >= this.bottomRow),
			width: event.width - this.gutter,
			height: event.height + Number(this.topHidden) + Number(bottomHidden),
		});
	}
}
