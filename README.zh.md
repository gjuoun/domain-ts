# domain-ts

Feature map 写成 TS 领域语言：**嵌套对象派生 key**，三道闸证明地图仍然指着代码。

```ts
session: area("Session", {
  ws: feature({
    api: "/ws",
    expect: "无 id 或 id 非法 → 400；非 ws 请求 → 426；跨源 → 403",
    children: {
      protocol: feature({ ui: "src/protocol.ts", fields: ["INPUT", "RESIZE"], expect: "…" }),
    },
  }),
}),
```

得到 `session-ws` 和 `session-ws-protocol` —— 重复 key 在结构上不可能存在。

## 为什么不是 markdown

地图会腐烂，**腐烂的地图比没有地图更危险**（agent 会拿错误前提自信行动）。所以三件事必须成立：

1. **key 由嵌套派生**，不是手写字符串 → 撞名不可能发生
2. **字段绑符号或可验证指针** → `ui` 指向的文件消失、`api` 在 repo 里搜不到，闸就红
3. **每个节点有 `expect`** → 记录"应该看到什么"，而不只是"它是什么"

## API

```ts
import { makeDsl, flatten, type MapKeys, type FeatureMap } from "@gjuoun/domain-ts";
import { check, drift, render, query } from "@gjuoun/domain-ts/gates";
```

一个 map 文件（放在目标 repo 的 `docs/features/map.ts`）：

```ts
export const STATUSES = ["live", "stub", "debug"] as const;   // 词表按 repo 定义
export const LABELS = { live: "可用", stub: "占位", debug: "调试面" } as const;
const { area, feature, defineMap } = makeDsl(STATUSES);
export const map = defineMap({ /* areas */ });
```

## CLI

```bash
bunx domain-ts render --map docs/features/map.ts
bunx domain-ts check  --map docs/features/map.ts          # 结构闸
bunx domain-ts drift  --map docs/features/map.ts --repo . # 指针闸
bunx domain-ts query session-ws-protocol --map docs/features/map.ts
```

三个闸：`check`（status/does/expect/指针/see）、`drift`（ui 文件存在、api 可搜到）、`tsc`（符号绑定与 key 联合类型）。

## 不属于 SDK 的部分

**生成流程**（面试 repo、枚举 surface、写节点、处理 corrections）是 `/jun` skill 的活，不是代码。SDK 只提供契约 + 闸 + 视图。

## 消费与版本

- 开发期：`file:../domain-ts` 或 `bun link`
- CI：git 依赖（`github:gjuoun/domain-ts`）
- npm 发布需要 token，未做
- 0.x：`Def` 形状变更 = major，新增闸 = minor
## init：往一个 repo 落地

```bash
cd <target-repo>
bun add -d github:gjuoun/domain-ts     # 或 file:../domain-ts
bunx domain-ts init --repo .           # 写 docs/features/map.ts + 三个 package scripts
```

`init` 幂等：已有 `docs/features/map.ts` 时拒绝覆盖（`--force` 才盖），只补缺失的 scripts。
脚手架落地后 `features:check` 会以 `empty map: no nodes` 失败 —— 这是有意的：空地图不是"通过"，是"还没写"。

实测（`/tmp/jun/init-probe`）：`bun add` → `init` → 写一个节点 → `features:check` 输出 `ok: 1 nodes, 1 areas`。

## CI

`.github/workflows/ci.yml`：`bun install --frozen-lockfile` → `bunx tsc --noEmit` → `bun test`。

`drift` 那条测试依赖本机存在 `~/code/gjuoun/super-web`，所以用 `test.skipIf(!existsSync(root))` 在 CI 上跳过 —— 闸本身不跳过，跳过的是示例数据的断言。