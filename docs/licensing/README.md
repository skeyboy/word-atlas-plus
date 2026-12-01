# 版权与合规（Licensing）

> 本目录是 word-atlas-plus 的**版权授权链与分发合规**工作区，可直接作为法务沟通材料。
> 声明：本文档整理事实与待办，不构成法律意见；所有授权结论需由法务最终确认。

## 定位

书房（Books）远程内容当前来自 `https://0xlei.tech/words/` 的公开静态 JSON（`books/index.json`、`books/<id>/ch-<n>.json`、`books/<id>/audio/...`）。其中《小王子》正文是「本站新译」的**演绎作品**（据法文原作翻译），其英文文本、中文译文、音频、插画均受著作权保护；此前「原创占位」的结论已被证伪（系 fixture 死代码），取证与证伪过程见 `docs/decisions/licensing.md` 与 `docs/research/atlas-books.md`。

因此「版权授权链」不是一句风险提示，而是一组可逐项完成的动作：拆解权利项 → 收集文件 → 验证覆盖 → 按分发矩阵放行。本目录给出：

1. **授权链**：每一项权利需要什么文件、谁提供、如何验证（`rights-chain.md`）。
2. **分发矩阵**：每个分发渠道对每类内容的放行状态与替代方案（`distribution-matrix.md`）。
3. **上线前检查清单**：发布前逐项勾选（`preflight-checklist.md`）。

## 适用对象

| 场景 | 是否适用本目录 |
| --- | --- |
| 内部技术验证构建（debug / 测试，不分发） | 适用：允许加载远程内容，无需授权文件 |
| 内测分发（TestFlight、企业签名、内测包） | 适用：进入矩阵「内测」列，逐项核对 |
| 公开发布（App Store、Google Play、国内安卓商店、Web 公开预览） | 适用：**当前被阻断**，须先完成授权链 |
| 仅词库（CC BY 4.0）/ 自译公有领域原著的内容 | 适用：替代路径同样在矩阵中登记 |

## 当前结论

- **内部可用**：未授权构建可加载书房远程内容，仅限内部技术验证，不分发、不上架。
- **公开发布阻断**：正式上架前必须完成翻译权授权链 + 分辖区法务确认，或替换为自译公有领域原著；在此之前 release 构建的远程书房内容默认关闭。

## 与代码闸门（`ContentPolicy`）的对应关系

代码闸门位于 `packages/core/lib/src/licensing.dart`，与本目录术语一一对应：

| 文档术语 | 代码对应 |
| --- | --- |
| 仅内部技术验证 | `ContentLicense.internalOnly`（默认） |
| 已完成授权链，允许分发 | `ContentLicense.granted` |
| 构建期授权声明 | `ContentPolicy.licenseEnv`（`--dart-define=CONTENT_LICENSE=granted`，默认 `internal`） |
| 是否分发构建 | `ContentPolicy.isProductBuild`（release/AOT 为 true） |
| 远程受版权保护内容放行 | `ContentPolicy.remoteCopyrightedEnabled = !isProductBuild || license == granted` |
| 对用户的合规说明文案 | `ContentPolicy.distributionNoteZh` |

行为：debug/profile/测试构建始终放行；release/AOT 构建默认**关闭**书房远程正文，显示授权说明而非内容；仅当显式传入 `--dart-define=CONTENT_LICENSE=granted`（且前提是授权链完成）时才放行。上线前验证明细见 `preflight-checklist.md` §4。

## 目录索引

| 文件 | 内容 |
| --- | --- |
| [rights-chain.md](rights-chain.md) | 授权链逐项拆解：原著 / 译文 / 音频 / 插画 / 商标 / 平台条款，每项含所需文件、权利人、义务、归档位置 |
| [distribution-matrix.md](distribution-matrix.md) | 分发矩阵：内容类型 × 分发渠道的允许/禁止/需授权/替代方案 |
| [preflight-checklist.md](preflight-checklist.md) | 上线前检查清单（可勾选），含 release 行为验证与撤回流程 |

## 相关文档

- `docs/decisions/licensing.md`：授权链决策记录、取证与证伪过程、代码闸门说明。
- `docs/research/atlas-books.md`：线上数据一手取证（接口可得性、内容现状、风险分级表）。
