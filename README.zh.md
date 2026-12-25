# domain-ts

Feature map 写成 TS 领域语言：**嵌套对象派生 key**，三道闸证明地图仍然指着代码。

```ts
import { makeDsl } from "@gjuoun/domain-ts";

const { area, feature, defineMap } = makeDsl();

export const map = defineMap({
  session: area("Session", {
    ws: feature({
      entry: "src/server.ts",
      expect: "无 id 或 id 非法 → 400；非 ws 请求 → 426；跨源 → 403",
      children: {
        protocol: feature({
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

`npx domain-ts init --repo .`（或 `bunx`）写出 `docs/features/map.ts`，并加三条 package scripts（`features`、`features:check`、`features:drift`）。`init` 幂等：已有 map 不覆盖（`--force` 才盖），只补缺失的 scripts。脚手架落地后 `features:check` 会以 `empty map: no nodes` 失败 —— 空地图不是"通过"，是"还没写"。

map 是 TypeScript 模块，加载它需要能读 `.ts` 的运行时：Bun 原生支持，Node 22.18 起默认开启 type stripping。

## map 文件

core 只认三个字段 —— `entry`、`dependsOn`、`expect`：

- `entry` —— 每个节点必填：节点在代码里的入口。字符串或 `{ file, symbol? }`；`drift` 检查文件存在。
- `expect` —— 必有：它正常工作时应观察到什么。
- `dependsOn` —— 可校验的依赖边；悬空引用让 `check` 失败。

`status` 词表按 repo 定义 —— 直接写在节点字面量里，不要通用化。其余字段（`does`、`ui`、`api`、`kind`、`test`、`fields`、`see`、`gaps`）都是 repo 词汇：写在自己的字段类型上，用 `makeDsl<MyFields>()`。`export const LABELS`（status → 显示名）和 `export const PROFILE` 存在时 CLI 会自动接走。

## CLI

```bash
bunx domain-ts render --map docs/features/map.ts            # markdown 视图
bunx domain-ts check  --map docs/features/map.ts            # 结构闸
bunx domain-ts drift  --map docs/features/map.ts --repo .   # 指针闸
bunx domain-ts query session-ws-protocol --map docs/features/map.ts
```

三个闸：`check`（status、`entry`、`expect`、PROFILE 必填/列表字段、悬空的 `dependsOn`）、`drift`（`entry` 文件存在，加上 PROFILE 里声明为 `exists`/`rg` 的字段）、`tsc`（符号绑定与 key 联合类型）。

## 扩展 core（PROFILE）

repo 用自己的字段时，声明一份 PROFILE —— 纯数据，gates 读它来校验、drift 和渲染这些字段：

```ts
export const PROFILE = {
  ui: { kind: "file", drift: "exists", required: true },
  config: { kind: "symbol", drift: "rg" },
} as const;
```

从 map 模块导出，CLI 自动接走；编程式调用传 `check(map, { isStatus, profile: PROFILE })`、`drift(map, repo, PROFILE)`、`render(map, labels, PROFILE)`。要类型级字段，用单参数形式 `Def<MyFields>`，`MyFields` 里是 `status` 加你自己的字段。

## 例子

[`examples/fish-shop.ts`](examples/fish-shop.ts) —— 一份全栈 map：storefront、checkout、account、staff admin，以及它们背后的 API 和表，全在一棵树里。抄过去把字段名换成你领域的词；留下的是 generic core。

## 不属于 SDK 的部分

**生成流程**（面试 repo、枚举 surface、写节点、处理 corrections）是判断，不是代码，住在 `/jun` skill 里。SDK 只保证写下的 map 不会悄悄变成谎话。

## 版本

- 0.x：`Def` 形状变更 = major，新增闸 = minor。
- 0.3.0：**破坏性变更** —— core 收缩为 `entry` / `dependsOn` / `expect`；`status` 留在 `NodeFields`；其余字段移入各 repo 的字段类型。`entry` 每个节点必填并被 drift 校验。
- 0.2.0：纯增量 —— 指针对象形态、`dependsOn`、PROFILE 驱动的门禁。

---

English: [README.md](./README.md)
