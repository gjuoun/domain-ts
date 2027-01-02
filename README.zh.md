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
npx domain-ts export --map docs/features/map.ts --out map.json # canonical JSON（不带 --out 则打到 stdout）
npx domain-ts query session-ws-protocol --map docs/features/map.ts
npx domain-ts query ws-protocol --map docs/features/map.ts # 部分匹配 → 直接给节点，或候选列表
npx domain-ts list --map docs/features/map.ts              # 全部 key：key [status] — does
npx domain-ts check  --map map.json                        # canonical JSON 输入 —— 所有命令都能读
```

三个闸：`check`（status、`entry`、`expect`、悬空的 `dependsOn`）、`drift`（`entry` 文件存在）、`tsc`（map 是有类型的模块：`MapKeys<typeof map>` 是所有 key 路径的联合类型，`Def<MyFields>` 让每个节点——含 children——都带上你的字段）。

`render` 写出生成视图：按声明顺序打全部字段 —— core 三个加上你自己的 repo 词汇。对象数组打成子条目，标量用 ` · ` 连接，`entry` 打成 `file#symbol`。

`query <term>` 接受一个或多个词：精确命中 key 就打节点块；否则拿词去匹配 key 和所有字段值（空白分隔的多个词要全部命中）—— 单命中打节点，多命中打候选列表（`key [status] — does`），零命中退出码 1。`--json` 打结构化 `{ key, area, depth, def, parent, ancestors }` 命中（一个词多命中时是数组）。`list`（或 `query` 不带 key）打全量索引；`--status <s>` 过滤。

**JSON 进 / 出。** `export --map <map.ts> [--out <path>]` 把 canonical JSON 文档（[`spec/README.md`](spec/README.md)）打到 stdout，或用 `--out` 写文件；labels 和 statuses 来自 map 模块（`LABELS` / `STATUSES`）或 `--statuses`。每条命令的 `--map` 都同时接受 `.ts` map 模块和 canonical `.json` 文档 —— `render`、`check`、`drift`、`export`、`query`、`list` —— 所以 TypeScript 导出的 map 就是其他语言包消费的同一份 JSON。

## 例子

[`packages/ts/examples/fish-shop.ts`](packages/ts/examples/fish-shop.ts) —— 一份全栈 map：storefront、checkout、account、staff admin，以及它们背后的 API 和表，全在一棵树里。抄过去把字段名换成你领域的词；留下的是 generic core。

## 编写界面（authoring surface）

同一段 fish-shop 切片 —— `storefront.catalog` 及其 `filter` 子节点 —— 在五种语言里的写法。下面每一段都抄自该包已落地的示例，不是编造的。TypeScript 的记录字面量是要对齐的形状；某种语言对不上的地方，说明照实写。

**TypeScript** —— [`packages/ts/examples/fish-shop.ts`](packages/ts/examples/fish-shop.ts)（参考实现）：每个节点一个记录字面量，可选 key 省略，`children` 内联。

```ts
storefront: area("Storefront", {
  catalog: feature({
    status: "live",
    does: "browse every fish the shop sells, filterable and sortable",
    entry: "src/pages/catalog.tsx",
    expect: "an empty filter result shows the empty state, not a blank page",
    children: {
      filter: feature({
        status: "live",
        does: "narrows the catalog by species and by availability",
        entry: "src/components/CatalogFilters.tsx",
        expect: "choosing salmon drops the URL into the filter and the grid to salmon only",
      }),
    },
  }),
}),
```

**Python** —— [`packages/py/examples/sample.py`](packages/py/examples/sample.py)：关键字参数调用按同样方式嵌套（`area(..., catalog=feature(..., children=nodes(...)))`）；指针和 checks 是 dict/list 字面量，`children` 用 `nodes(...)` 辅助函数而不是内联 `{ ... }`。同一棵树，但没有静态类型闸（`tsc` 只有 TS 有）。

```python
storefront=area(
    "Storefront",
    catalog=feature(
        status="live",
        does="browse every fish the shop sells, filterable and sortable",
        entry={"file": "src/catalog.ts", "symbol": "Catalog"},
        checks=[
            {
                "file": "src/filter.ts",
                "assertion": "an empty filter result shows the empty state",
            }
        ],
        expect="an empty filter result shows the empty state, not a blank page",
        children=nodes(
            filter=feature(
                status="live",
                does="narrows the catalog by species and availability",
                entry="src/filter.ts",
                dependsOn=["storefront-catalog"],
                expect="choosing salmon shows only salmon",
            ),
        ),
    ),
),
```

**Go** —— [`packages/go/examples/sample/main.go`](packages/go/examples/sample/main.go)：同样一棵树的嵌套 struct 字面量；每个非空字段都以 Go struct 字段写出，空字段作为零值省略（示例字面量在 catalog/filter 上省略了 `Fields`/`Extra` 等），`Key:` 代替 map key，`entry` 用 `domaints.File` / `domaints.Symbol` 构造器，repo 字段放进 `Extra`。

```go
{
	Key:  "storefront",
	Name: "Storefront",
	Nodes: []domaints.Node{
		{
			Key:       "catalog",
			Status:    "live",
			Does:      "browse every fish",
			Entry:     domaints.Symbol("src/catalog.ts", "Catalog"),
			DependsOn: []string{"storefront-home"},
			Expect:    "an empty filter result shows the empty state",
			Children: []domaints.Node{
				{
					Key:       "filter",
					Status:    "live",
					Does:      "narrows the catalog",
					Entry:     domaints.File("src/filter.ts"),
					DependsOn: []string{"storefront-catalog"},
					Expect:    "choosing salmon keeps only salmon",
				},
			},
		},
	},
},
```

**Rust** —— [`packages/rust/examples/sample.rs`](packages/rust/examples/sample.rs)：`feature_map!` 宏最接近 TS 字面量 —— `children: { ... }` 内联，`entry: { file, symbol }` 映射字面量；条目之间必须写逗号，末尾逗号可省。

```rust
storefront: "Storefront" {
    catalog: {
        status: "live",
        does: "browse every fish the shop sells, filterable and sortable",
        entry: {
            file: "src/catalog.ts",
            symbol: "Catalog"
        },
        checks: [
            {
                file: "src/filter.ts",
                assertion: "an empty filter result shows the empty state"
            }
        ],
        expect: "an empty filter result shows the empty state, not a blank page",
        children: {
            filter: {
                status: "live",
                does: "narrows the catalog by species and availability",
                entry: "src/filter.ts",
                dependsOn: ["storefront-catalog"],
                expect: "choosing salmon shows only salmon"
            }
        }
    }
}
```

**Grace** —— [`packages/grace/examples/sample.grace`](packages/grace/examples/sample.grace)：下面是该示例的完整逐字拷贝（注释、`use`、`build()` 和 `main()`）—— `MapDoc` struct 字面量里每个节点是一个 `feature(segment, Shape { ... })` 调用：节点字段写成 shape struct 字面量，由 `feature[T]` 在 comptime 反射，`children` 内联嵌套。Grace 表达不了 TS 记录字面量 —— 没有可省略可选字段的 struct 字面量、没有字段默认值、没有 struct spread、没有具名参数或默认参数语义（在 grace 0.5.7 上实测；证据在 `packages/grace/probes/must_fail/`，见 [`packages/grace/README.md`](packages/grace/README.md) 的 floor 说明）：struct 字面量必须写全每个已声明字段（`error[missing_field]`），调用标签只是位置参数（`error[arity_mismatch]`），所以 C6 为每种 key 组合用一个 shape struct —— `lib` 自带常用 `Shape*` 形状，新 key 组合需要新 shape，新词汇可能需要在 `feature[T]` 里新增 comptime 分支。shape 名本身也是 floor 的代价：catalog 节点必须写 `ShapeWithEntrySymbolDependsOnChildren { ... }`，而 TS 写的是 `feature({ ... })` —— 名字复述了下面的 key；系统化、无歧义，但偏啰嗦。不声称与 TS 形状对齐 —— 这就是 Grace 的 floor。

```grace
// Native Grace feature-map example: emits packages/grace/examples/sample.json.
// Run from packages/grace: grace run examples/sample.grace > examples/sample.json
// Nodes are generic shape struct literals: feature(segment, Shape { key: value, ... }).

use std.io
use lib.{MapDoc, EntrySymbol, ShapeBase, ShapeWithDependsOn, ShapeWithFields, ShapeWithEntrySymbolDependsOnChildren, area, feature, label}

fn build() -> MapDoc {
    MapDoc {
        statuses: ["live", "wip", "stub"],
        labels: [
            label("live", "可用"),
            label("wip", "进行中"),
            label("stub", "占位"),
        ],
        areas: [
            area("storefront", "Storefront", [
                feature("home", ShapeBase {
                    status: "live",
                    does: "landing page",
                    entry: "src/home.ts",
                    expect: "the landing page renders",
                }),
                feature("catalog", ShapeWithEntrySymbolDependsOnChildren {
                    status: "live",
                    does: "browse every fish",
                    entrySymbol: EntrySymbol {
                        file: "src/catalog.ts",
                        symbol: "Catalog",
                    },
                    dependsOn: ["storefront-home"],
                    expect: "an empty filter result shows the empty state",
                    children: [
                        feature("filter", ShapeWithDependsOn {
                            status: "live",
                            does: "narrows the catalog",
                            entry: "src/filter.ts",
                            dependsOn: ["storefront-catalog"],
                            expect: "choosing salmon keeps only salmon",
                        }),
                        feature("sort", ShapeWithDependsOn {
                            status: "wip",
                            does: "orders the grid",
                            entry: "src/sort.ts",
                            dependsOn: ["storefront-catalog-filter"],
                            expect: "switching sort reorders the grid",
                        }),
                    ],
                }),
                feature("promo", ShapeBase {
                    status: "stub",
                    does: "seasonal banner",
                    entry: "src/promo.ts",
                    expect: "the banner hides when there is no promotion",
                }),
            ]),
            area("data", "Data", [
                feature("schema", ShapeWithFields {
                    status: "live",
                    does: "the tables behind the shop",
                    entry: "src/schema.sql",
                    fields: ["fish", "stock"],
                    expect: "orders keep the price at the time of sale",
                }),
            ]),
        ],
    }
}

fn main() -> i64 {
    let doc = build()
    io.print(doc.canonical_json())
    0
}
```

Grace 在 conformance 里同样是可选语言：`conformance/run-grace.sh` 已接入 `run-all.sh`，但只有 `GRACE` 指向已构建的编译器时才跑，且它的 Tier 2 视图只做冒烟测试、没有 golden diff（见[各语言包](#各语言包)）。

## 各语言包

canonical JSON 契约（[`spec/README.md`](spec/README.md)）在 TypeScript 之外也有原生实现 —— 不需要 TS 运行时。`bash conformance/run-all.sh` 是基线：它发现 `conformance/run-*.sh`，把 **ts、py、go、rust 当作必需语言**（缺 runner 或任何一步失败立即非零退出），把 **grace 当作可选语言** —— `GRACE` 未设置或找不到 grace 编译器时打印 `SKIP` 行并以 0 退出，绝不会给它报通过。每个 `run-<lang>.sh` 自己跑该语言的原生测试和 fmt/lint（`run-ts.sh` 跑 `bun test` + `bunx tsc --noEmit`，`run-py.sh` 跑 `python3 -m unittest`，`run-go.sh` 跑 `gofmt -l` / `go vet` / `go test`，`run-rust.sh` 跑 `cargo test`）；`run-all.sh` 只额外补 `cargo clippy -- -D warnings`。

### Tier 1 对齐（conformance 把关）

每个 runner 读取 `conformance/fixtures/<name>.json`，把 `flatten`（严格顺序）、`keys`（排序去重）、`check` 和 `drift`（排序、保留重复）与 `<name>.expected.json` 比较，且都由 `run-all.sh` 执行：

| 包 | 语言 | Tier 1 fixture | Runner | 原生测试 + fmt/lint | `run-all.sh` |
| --- | --- | --- | --- | --- | --- |
| `packages/ts` | TypeScript | 参考实现 | `conformance/run-ts.sh` | `bun test`、`bunx tsc --noEmit` | 必需 |
| `packages/py` | Python | 与 fixture 一致 | `conformance/run-py.sh` | `python3 -m unittest` | 必需 |
| `packages/go` | Go | 与 fixture 一致 | `conformance/run-go.sh` | `gofmt -l`、`go vet`、`go test` | 必需 |
| `packages/rust` | Rust | 与 fixture 一致 | `conformance/run-rust.sh` | `cargo test`、`cargo clippy -- -D warnings` | 必需 |
| `packages/grace` | Grace（egoist/grace） | 已实现；`GRACE` 指向已构建的编译器时通过 | `conformance/run-grace.sh` | 由 runner 覆盖 | 可选 —— 只有 `GRACE` 指向 grace 编译器时才跑，否则 `SKIP` |

Grace 是可选语言：`conformance/run-grace.sh` 已接入 `run-all.sh`，当 `GRACE` 未设置或找不到 grace 二进制时，`run-all.sh` 打印 `SKIP: conformance/run-grace.sh (... optional language)` 并以 0 退出。当 `GRACE` 指向已构建的 grace 编译器（从源码构建：`git clone https://github.com/egoist/grace && cd grace && sh bootstrap/build.sh`，产物为 `build/grace`）时，`run-all.sh` 会运行该 runner 并通过：Tier 1 fixture、示例 builder（`sample.json` 逐字节重新生成）以及 `sample.json` 上的 CLI `check`/`drift`/`render`/`list`/`flatten`。

### Tier 2 对齐（不经 conformance 把关 —— 缺口照实列出）

Tier 2（render / query / list / export）没有跨语言 fixture 契约；`spec/README.md` §6 明确它不属于 Tier 1 conformance。各包覆盖度不同，缺失的部分照实列为缺口：

| 包 | render | list | query / search | export（`map → JSON`） | `init` | Tier 2 如何检查 |
| --- | --- | --- | --- | --- | --- | --- |
| `packages/ts` | 有（参考） | 有 | 有（部分词、字段搜索、`--json`） | 有（`export`、`--out`） | 有 | TS 单元测试（`packages/ts/test`） |
| `packages/py` | 有 | 有 | **缺口 —— 未实现** | 不适用 —— 读 canonical JSON；原生 builder 负责产出 | **缺口** | unittest 里对照 TS 生成的 golden 检查 `render`/`list` |
| `packages/go` | 有 | 有 | **缺口 —— 未实现** | 不适用 | **缺口** | `go test` 里对照参考输出检查 `render`/`list`；`run-go.sh` 做冒烟 |
| `packages/rust` | 有 | 有 | **缺口 —— 未实现** | 不适用 | **缺口** | `cargo test` 里对照 TS 生成的 golden 检查 `render`/`list`（另有 `flatten` CLI） |
| `packages/grace` | 包 README 称已实现 | 包 README 称已实现 | **缺口 —— 未实现** | 不适用 | **缺口** | 由 `run-grace.sh` 冒烟测试（在 `sample.json` 上跑 `render`/`list`/`flatten`，没有 golden diff）；需要 `GRACE` |

已知 Tier 2 缺口，直说：`query`/搜索、`export`、`init` 只有 TypeScript 实现；Python、Go、Rust、Grace 都没有 query 搜索，所以部分词查找和 `--json` 结构化命中是 TS 独有。Go 没有 `flatten` 子命令（flatten 在它的库和 fixture 里）；Python、Rust、Grace 额外提供 `flatten --map` 输出 JSON 行。Grace 的 Tier 2 在 `GRACE` 指向已构建的编译器时会做冒烟测试（没有 golden diff）。Python 和 Rust 的 render/list 用 TS 生成的 golden 钉住；Go 在 `go test` 里钉住；目前还没有跨语言的 Tier 2 conformance 套件。

## 不属于 SDK 的部分

**生成流程**（面试 repo、枚举 surface、写节点、处理 corrections）是判断，不是代码，住在 `feature-map` skill 里，不在这个包里。SDK 只保证写下的 map 不会悄悄变成谎话。

## 版本

- 0.x：`Def` 形状变更 = major，新增闸 = minor。
- 0.4.0：`render` 打全部字段（含 repo 词汇）；`query` 支持部分词并搜字段文本，默认打节点块、`--json` 给结构化命中；新增 `list` 索引。
- 0.3.0：**破坏性变更** —— core 收缩为 `entry` / `dependsOn` / `expect`；`status` 留在 `NodeFields`；其余字段移入各 repo 的字段类型。`entry` 每个节点必填并被 drift 校验。
- 0.2.0：纯增量 —— 指针对象形态、`dependsOn`。

---

English: [README.md](./README.md)
