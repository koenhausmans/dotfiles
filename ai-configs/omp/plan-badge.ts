import type { ExtensionAPI, ExtensionContext } from "@oh-my-pi/pi-coding-agent";

const planField = "dotfiles-plan-field";

function syncPlanAppearance(ctx: ExtensionContext): void {
	if (!ctx.sessionModes) return;

	const active = ctx.sessionModes.getState().plan.status === "active";
	const theme = ctx.ui.theme;
	ctx.ui.setWidget(
		"dotfiles-plan-badge",
		active ? () => ({
			render: () => [
				theme.fg("customMessageLabel", "▐") +
					theme.style("customMessageLabel statusLineBg strong inverse", " PLAN ") +
					theme.fg("customMessageLabel", "▌"),
			],
			invalidate() {},
		}) : undefined,
		{ placement: "aboveEditor" },
	);
	ctx.ui.composer?.setShape(active ? planField : undefined);
}

export default function (pi: ExtensionAPI): void {
	pi.registerComposerShape({
		id: planField,
		label: "Plan Field",
		bottomBar: "full",
		bottomBarGap: true,
		filled: true,
		sideBorders: true,
		paddingX: 1,
		sideWidth: paddingX => paddingX + 1,
		row(cx) {
			const left = cx.theme.fg("customMessageLabel", "▐");
			const content = " ".repeat(cx.paddingX) + cx.gutter + cx.text;
			if (cx.imeSafeCursorTail) return [left + cx.surface(content)];
			const tail = " ".repeat(Math.max(0, cx.paddingX - cx.overflow));
			return [left + cx.surface(content + cx.pad + tail) + cx.theme.fg("customMessageLabel", "▌")];
		},
	});

	pi.on("session_start", (_event, ctx) => syncPlanAppearance(ctx));
	pi.on("session_switch", (_event, ctx) => syncPlanAppearance(ctx));
	pi.on("mode_changed", ({ previous, state }, ctx) => {
		if (previous.plan.status !== state.plan.status) syncPlanAppearance(ctx);
	});
}
