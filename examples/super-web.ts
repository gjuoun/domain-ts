import { makeDsl } from "../src/dsl.ts";

export const REPO = "~/code/gjuoun/super-web";

export const STATUSES = ["live", "stub", "debug"] as const;

export const LABELS: Record<(typeof STATUSES)[number], string> = {
	live: "available",
	stub: "placeholder",
	debug: "debug surface",
};

const { area, feature, defineMap } = makeDsl(STATUSES);

export const map = defineMap({
	shell: area("Shell", {
		terminal: feature({
			status: "live",
			does: "xterm.js renders PTY output, WebGL accelerated, the fit addon resizes to the container",
			ui: "src/client/app/app.tsx",
			at: "/",
			expect: "open / and get an input-capable terminal; typing echo hi and Enter prints hi",
		}),
		"tab-bar": feature({
			status: "live",
			does: "tab strip; a user rename wins over the OSC 0/2 title",
			ui: "src/client/app/tab-bar.tsx",
			at: "ctrl+shift+enter",
			fields: ["new_tab", "close_tab", "rename_tab", "goto_tab:1-9"],
			expect: "ctrl+shift+enter adds a tab; after a reload the tab list is restored",
			children: {
				persistence: feature({
					status: "live",
					does: "tab list stored in localStorage; only shapes the app can open survive",
					ui: "src/client/app/persistence.ts",
					at: "super-web.tabs",
					fields: ["tabs[].id", "tabs[].title", "tabs[].locked", "active"],
					expect: "hand-edit a tabs[].id to an invalid value and reload: that tab is dropped, the page does not crash",
				}),
				close: feature({
					status: "live",
					does: "closes a tab and detaches the session instead of killing the process",
					at: "ctrl+shift+x",
					expect: "after closing, the process lives for 120s; reopening the same id replays the backlog",
					see: ["session-detach"],
				}),
			},
		}),
		status: feature({
			status: "live",
			does: "status bar: connection state, font size, key hints",
			ui: "src/client/app/status.tsx",
			expect: "drop the network and the bar reports disconnected; it recovers on reconnect",
		}),
	}),
	palette: area("Palette", {
		open: feature({
			status: "live",
			does: "command palette; the action list comes from keymap's ACTION_NAMES",
			ui: "src/client/app/palette.tsx",
			at: "ctrl+k",
			fields: ["ACTION_NAMES"],
			expect: "ctrl+k opens the palette; typing ren narrows to rename_tab; Enter runs it",
		}),
		search: feature({
			status: "live",
			does: "in-terminal search built on addon-search",
			ui: "src/client/app/find-bar.tsx",
			at: "ctrl+shift+f",
			expect: "ctrl+shift+f shows the find bar; a matching query highlights hits and shows n/m",
		}),
		"paste-confirm": feature({
			status: "live",
			does: "confirms multi-line pastes before they reach the shell",
			ui: "src/client/app/paste-confirm.tsx",
			at: "ctrl+shift+v",
			expect: "pasting text with a newline shows the confirm dialog; cancel writes nothing to the PTY",
		}),
	}),
	session: area("Session", {
		ws: feature({
			status: "live",
			does: "WebSocket channel: same-origin check, then upgrade, bound to a session id",
			api: "/ws",
			at: "src/server.ts",
			expect: "no id or an invalid id → 400; a non-ws request → 426; cross-origin → 403",
			children: {
				protocol: feature({
					status: "live",
					does: "one type byte plus payload: client INPUT(0)/RESIZE(1), server OUTPUT(0)/EXIT(1)",
					ui: "src/protocol.ts",
					fields: ["INPUT", "RESIZE", "OUTPUT", "EXIT"],
					expect: "after a resize frame the PTY reports the new rows and cols from stty size",
				}),
			},
		}),
		health: feature({
			status: "debug",
			does: "machine surface: hostname, port, shell, cwd, session list",
			api: "/health",
			expect: "curl /health returns ok:true with sessions as an array",
		}),
		detach: feature({
			status: "live",
			does: "a disconnected session survives a grace period; the backlog has a byte ceiling",
			at: "src/session.ts",
			fields: ["DETACH_GRACE_MS", "MAX_BACKLOG_BYTES"],
			expect: "reconnect within two minutes and the output is still there; after that the process is killed",
		}),
	}),
	settings: area("Settings", {
		panel: feature({
			status: "live",
			does: "settings panel: key overrides, theme, font",
			ui: "src/client/app/settings-panel.tsx",
			at: "ctrl+shift+s",
			expect: "a key change takes effect immediately and survives a reload",
		}),
		keymap: feature({
			status: "live",
			does: "the only place that decides app action vs PTY; chords are canonical strings",
			ui: "src/client/keymap.ts",
			fields: ["ACTION_NAMES", "KeymapOverrides"],
			expect: "rebind ctrl+k to search and ctrl+k opens the find bar instead of the palette",
		}),
	}),
});