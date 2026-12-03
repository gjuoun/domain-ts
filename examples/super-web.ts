import { makeDsl } from "../src/dsl.ts";

export const REPO = "~/code/gjuoun/super-web";

export const LABELS = { live: "可用", stub: "占位", debug: "调试面" } as const;

const { area, feature, defineMap } = makeDsl(["live", "stub", "debug"] as const);

export const map = defineMap({
	shell: area("Shell", {
		terminal: feature({
			status: "live",
			does: "xterm.js 渲染 PTY 输出，WebGL 加速，fit 插件按容器缩放",
			ui: "src/client/app/app.tsx",
			at: "/",
			expect: "打开 / 出现可输入终端，键入 echo hi 回车显示 hi",
		}),
		"tab-bar": feature({
			status: "live",
			does: "标签栏，标题优先取用户 rename，其次 OSC 0/2",
			ui: "src/client/app/tab-bar.tsx",
			at: "ctrl+shift+enter",
			fields: ["new_tab", "close_tab", "rename_tab", "goto_tab:1-9"],
			expect: "ctrl+shift+enter 新开标签，标签数 +1；刷新后列表恢复",
			children: {
				persistence: feature({
					status: "live",
					does: "标签列表存 localStorage，只保留能打开的形状",
					ui: "src/client/app/persistence.ts",
					at: "super-web.tabs",
					fields: ["tabs[].id", "tabs[].title", "tabs[].locked", "active"],
					expect: "把 tabs[].id 手工改成非法值后刷新，该标签被丢弃而不是整页崩",
				}),
				close: feature({
					status: "live",
					does: "关标签并 detach 会话，不立刻杀进程",
					at: "ctrl+shift+x",
					expect: "关标签后进程存活 120s，期间重开同 id 能接上 backlog",
					see: ["session-detach"],
				}),
			},
		}),
		status: feature({
			status: "live",
			does: "状态栏：连接态、字体大小、快捷键提示",
			ui: "src/client/app/status.tsx",
			expect: "断网时显示断开，重连后恢复",
		}),
	}),
	palette: area("Palette", {
		open: feature({
			status: "live",
			does: "命令面板，动作表来自 keymap 的 ACTION_NAMES",
			ui: "src/client/app/palette.tsx",
			at: "ctrl+k",
			fields: ["ACTION_NAMES"],
			expect: "ctrl+k 打开面板，输入 ren 过滤到 rename_tab，回车执行",
		}),
		search: feature({
			status: "live",
			does: "终端内搜索，基于 addon-search",
			ui: "src/client/app/find-bar.tsx",
			at: "ctrl+shift+f",
			expect: "ctrl+shift+f 出查找条，输入匹配串高亮命中并显示 n/m",
		}),
		"paste-confirm": feature({
			status: "live",
			does: "多行粘贴前二次确认，避免直接执行",
			ui: "src/client/app/paste-confirm.tsx",
			at: "ctrl+shift+v",
			expect: "粘贴含换行的文本弹确认框，取消则不写入 PTY",
		}),
	}),
	session: area("Session", {
		ws: feature({
			status: "live",
			does: "WebSocket 通道，同源校验后 upgrade，按 id 绑定会话",
			api: "/ws",
			at: "src/server.ts",
			expect: "无 id 或 id 非法 → 400；非 ws 请求 → 426；跨源 → 403",
			children: {
				protocol: feature({
					status: "live",
					does: "一字节类型 + payload：客户端 INPUT(0)/RESIZE(1)，服务端 OUTPUT(0)/EXIT(1)",
					ui: "src/protocol.ts",
					fields: ["INPUT", "RESIZE", "OUTPUT", "EXIT"],
					expect: "resize 帧到达后 PTY 尺寸变化，stty size 输出新的 rows cols",
				}),
			},
		}),
		health: feature({
			status: "debug",
			does: "机器面健康检查，返回 hostname/port/shell/cwd/sessions",
			api: "/health",
			expect: "curl /health 返回 ok:true 且 sessions 是数组",
		}),
		detach: feature({
			status: "live",
			does: "断线后会话保留宽限期，backlog 有字节上限",
			at: "src/session.ts",
			fields: ["DETACH_GRACE_MS", "MAX_BACKLOG_BYTES"],
			expect: "断开后 2 分钟内重连历史输出仍在，超时后进程被杀",
		}),
	}),
	settings: area("Settings", {
		panel: feature({
			status: "live",
			does: "设置面板：键位覆盖、主题、字体",
			ui: "src/client/app/settings-panel.tsx",
			at: "ctrl+shift+s",
			expect: "改键位后立刻生效并写入 settings，刷新后仍在",
		}),
		keymap: feature({
			status: "live",
			does: "唯一决定 app 动作 vs PTY 的地方，chord 规范化字符串",
			ui: "src/client/keymap.ts",
			fields: ["ACTION_NAMES", "KeymapOverrides"],
			expect: "把 ctrl+k 改绑到 search 后，ctrl+k 打开查找条而不是面板",
		}),
	}),
});