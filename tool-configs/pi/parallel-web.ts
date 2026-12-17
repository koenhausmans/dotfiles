import type { ExtensionAPI } from "@earendil-works/pi-coding-agent";

export default function (pi: ExtensionAPI): void {
	pi.registerMcpServer("parallel_web", {
		url: "https://mcp.parallel.ai/mcp?tools=web_search,web_fetch",
		exposure: "direct",
		description: "Search the web and fetch pages with Parallel.",
	});
}
