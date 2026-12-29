# domain-ts

Feature map 写成 TS 领域语言：**嵌套对象派生 key**，三道闸证明地图仍然指着代码。

```ts
import { makeDsl } from "@gjuoun/domain-ts";

const { area, feature, defineMap } = makeDsl();

export const map = defineMap({
  session: area("Session", {
    ws: feature({
      status: "live",
      entry: "src/server.ts",
      expect: "无 id 或 id 非法 → 400；非 ws 请求 → 426；跨源 → 403",
      children: {
        protocol: feature({
          status: "live",
          entry: "src/protocol.ts",
          expect: "resize 帧之后 PTY 报出新的 rows 和 cols",
        }),
      },
    }),
  }),
});
```

得到 `session-ws` 和 `session-ws-protocol` —— 重复 key 在结构上不可能存在，不是约定，是形状。

## 为什么不是 markdown

地图会腐烂，**腐烂的地图比没有地图更危险**（agent 会拿错误前提自信行动）。所以三件事必须成立：

1. **key 由嵌套派生**，不是手写字符串 —— 撞名不可能发生
2. **字段绑可验证指针** —— `entry` 指向的文件消失，闸就红
3. **每个节点有 `expect`** —— 记录"应该看到什么"，而不只是"它是什么"

Markdown 只是*生成的视图*，永远不做源头。

## 安装

```bash
npm i -D @gjuoun/domain-ts     # Node ≥ 22.18
bun add -d @gjuoun/domain-ts   # Bun ≥ 1.3
```

包里带 `domain-ts` CLI。在装了包的项目里运行（`npx domain-ts …` 或 `bunx domain-ts …`）—— npm 上还有一个无关的同名未加 scope 的 `domain-ts` 包，没有本地安装时裸跑 `bunx domain-ts` 会装错东西。

`npx domain-ts init --repo .` 写出 `docs/features/map.ts`，并加三条 package scripts（`features`、`features:check`、`features:drift`）。`init` 幂等：已有 map 不覆盖（`--force` 才盖），只补缺失的 scripts。脚手架落地后 `features:check` 会以 `empty map: no nodes` 失败 —— 空地图不是"通过"，是"还没写"。

map 是 TypeScript 模块，加载它需要能读 `.ts` 的运行时：Bun 原生支持，Node 22.18 起默认开启 type stripping。

## map 文件

core 只认三个字段 —— `entry`、`dependsOn`、`expect` —— 加上你自己字段类型里的 `status`：

- `entry` —— 每个节点必填：节点在代码里的入口。字符串或 `{ file, symbol? }`；`drift` 检查文件存在。
- `expect` —— 必有：它正常工作时应观察到什么。
- `dependsOn` —— 可校验的依赖边；悬空引用让 `check` 失败。
- `status` —— 词表按 repo 定义：直接写在节点字面量里，不要通用化。

其余字段（`does`、`ui`、`api`、`kind`、`test`、`fields`、`see`、`gaps`）都是 repo 词汇：写在自己的字段类型上，用 `makeDsl<MyFields>()`。`export const LABELS`（status → 显示名）存在时 CLI 会自动接走。

## CLI

```bash
npx domain-ts render --map docs/features/map.ts            # markdown 视图 —— 所有字段
npx domain-ts check  --map docs/features/map.ts            # 结构闸
npx domain-ts drift  --map docs/features/map.ts --repo .   # 指针闸
npx domain-ts query session-ws-protocol --map docs/features/map.ts
npx domain-ts query ws-protocol --map docs/features/map.ts # 部分匹配 → 直接给节点，或候选列表
npx domain-ts list --map docs/features/map.ts              # 全部 key：key [status] — does
```

三个闸：`check`（status、`entry`、`expect`、悬空的 `dependsOn`）、`drift`（`entry` 文件存在）、`tsc`（map 是有类型的模块：`MapKeys<typeof map>` 是所有 key 路径的联合类型，`Def<MyFields>` 让每个节点——含 children——都带上你的字段）。

`render` 写出生成视图：按声明顺序打全部字段 —— core 三个加上你自己的 repo 词汇。对象数组打成子条目，标量用 ` · ` 连接，`entry` 打成 `file#symbol`。

`query <term>` 接受一个或多个词：精确命中 key 就打节点块；否则拿词去匹配 key 和所有字段值（空白分隔的多个词要全部命中）—— 单命中打节点，多命中打候选列表（`key [status] — does`），零命中退出码 1。`--json` 打结构化 `{ key, area, depth, def, parent, ancestors }` 命中（一个词多命中时是数组）。`list`（或 `query` 不带 key）打全量索引；`--status <s>` 过滤。

## 例子

[`examples/fish-shop.ts`](examples/fish-shop.ts) —— 一份全栈 map：storefront、checkout、account、staff admin，以及它们背后的 API 和表，全在一棵树里。抄过去把字段名换成你领域的词；留下的是 generic core。

## 不属于 SDK 的部分

**生成流程**（面试 repo、枚举 surface、写节点、处理 corrections）是判断，不是代码，住在 `feature-map` skill 里，不在这个包里。SDK 只保证写下的 map 不会悄悄变成谎话。

## 版本

- 0.x：`Def` 形状变更 = major，新增闸 = minor。
- 0.4.0：`render` 打全部字段（含 repo 词汇）；`query` 支持部分词并搜字段文本，默认打节点块、`--json` 给结构化命中；新增 `list` 索引。
- 0.3.0：**破坏性变更** —— core 收缩为 `entry` / `dependsOn` / `expect`；`status` 留在 `NodeFields`；其余字段移入各 repo 的字段类型。`entry` 每个节点必填并被 drift 校验。
- 0.2.0：纯增量 —— 指针对象形态、`dependsOn`。

---

English: [README.md](./README.md)
