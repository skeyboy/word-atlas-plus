# Books/Reading 数据版权与内容合规分析

> 目的：为「线上 Books/Reading 数据能否在 word-atlas-plus 中使用」提供事实梳理与风险分级，供产品/法务决策参考。
> **声明：本文不是法律意见，仅做事实盘点与风险分级，所有授权结论需由法务最终确认。**
> 调研日期：2026-12-01。取证方式：本地仓库文件阅读 + 线上资源实测（WebFetch；本机 curl TLS 失败）。

---

## 0. 结论更新（2026-12-01）：授权链已拆解 → 见 `docs/licensing/`

本文 §1–§5 的取证、风险分级与证伪记录**全部保留有效**。当前结论已从「风险提示」细化为可执行的授权链工作区：

- **授权链逐项拆解**（原著 / 英文文本 / 中文译文 / 音频 / 插画 / 商标 / 平台条款 / 既有资产，每项含所需文件、权利人、义务、归档位置）→ [`docs/licensing/rights-chain.md`](../licensing/rights-chain.md)。
- **分发矩阵**（内容类型 × 渠道的允许/禁止/需授权/替代方案）→ [`docs/licensing/distribution-matrix.md`](../licensing/distribution-matrix.md)。
- **上线前检查清单**（可勾选）→ [`docs/licensing/preflight-checklist.md`](../licensing/preflight-checklist.md)。
- **当前发布状态：阻断公开发布。** 仅内部技术验证可用、不分发；正式上架前须完成翻译权授权链 + 分辖区法务确认，或替换为自译公有领域原著（替代方案见分发矩阵 §2）。

### 代码闸门（`ContentPolicy`）

授权约束已落地为代码闸门 `packages/core/lib/src/licensing.dart`（纯 Dart，无 Flutter 依赖，API 面向构建期常量）：

| API | 行为 |
| --- | --- |
| `ContentLicense.internalOnly / granted` | 内容授权状态枚举，默认 `internalOnly` |
| `ContentPolicy.licenseEnv` | `String.fromEnvironment('CONTENT_LICENSE', defaultValue: 'internal')`，构建期注入 |
| `ContentPolicy.isProductBuild` | `bool.fromEnvironment('dart.vm.product')`，release/AOT 为 true |
| `ContentPolicy.isWebBuild` | `dart.library.js_interop` / `dart.library.html` 常量，Web 构建为 true（Web 无 AOT 标记，需单独判定） |
| `ContentPolicy.remoteCopyrightedEnabled` | `(!isProductBuild && !isWebBuild) \|\| license == granted`——debug/profile/测试放行；release/AOT 与 Web 构建默认**关闭**书房远程内容 |
| `ContentPolicy.distributionNoteZh` | 分发合规说明文案，供「我的 / 关于」与书房空态展示 |

即：release/AOT 构建默认关闭书房远程正文，显示授权说明而非内容；仅当授权链完成后，发布构建才允许显式传入 `--dart-define=CONTENT_LICENSE=granted` 开启。上线前的构建行为验证明细见 [`docs/licensing/preflight-checklist.md`](../licensing/preflight-checklist.md) §4。

---

## 1. 数据来源与授权声明盘点

| # | 资产 | 已知授权状态 | 证据位置 |
| --- | --- | --- | --- |
| 1 | 开源仓库代码（reference/word-atlas 及其衍生） | **MIT** | `reference/word-atlas/LICENSE`；README §授权 表 |
| 2 | 词库文本/释义/例句/译文/插画/词条录音（`data/`、`public/atlas/`） | **CC BY 4.0**（署名 Word Atlas contributors，注明是否修改） | `reference/word-atlas/CONTENT_LICENSE.md` |
| 3 | 界面声音/配乐（`public/sfx/`，22 个 mp3） | **仅「随应用一起提供」**，无独立开放许可 | `reference/word-atlas/README.md:100` |
| 4 | Fraunces 字体 | SIL Open Font License 1.1 | `CONTENT_LICENSE.md:5` |
| 5 | Books《小王子》正文（27 章 JSON：中英对照全文 + 句/词时间轴） | **无任何公开授权声明**；`credit: "据法文原作 · 本站新译"` | `https://0xlei.tech/words/books/index.json`；`ch-1.json` 实测 |
| 6 | Books 配套音频（英/中逐句 mp3）、封面、章节题图、`scenes.json` 插画 | **无任何公开授权声明** | `books/the-little-prince/` 各资源实测 200 |
| 7 | 8 本名著占位：元数据（书名/作者/年份/一句话简介）+ 封面图 | 元数据为**事实性信息**（不构成版权客体）；封面图无授权声明；**无正文/音频** | 线上 JS chunk 硬编码；`books/upcoming/*.webp` 实测 200；`books/the-old-man-and-the-sea/ch-1.json` 实测 404 |
| 8 | Reading 原创短文（271 篇分级短文，r0001–r0271） | **无任何公开授权声明**；站点文案称词库内容为「AI 生成」但未覆盖 readings | `atlas/extras/readings/index.json` 实测；线上 `#/about` 页 |
| 9 | 线上站点与开源仓库的关系 | 站点自述「免费开源 · GitHub」并链接 `github.com/designfuchen/word-atlas`，但**明确声明「在线网站独立迭代，功能与仓库可能不同」** | 线上首页 footer 与 `#/about`；`reference/word-atlas/README.md:28` |

**关键覆盖缺口**：开源仓库的 MIT/CC BY 4.0 授权**只覆盖词库**（`data/` + `public/atlas/`）。仓库内**不存在** readings 与 books 数据（已核实 `public/atlas/` 下无 extras、全仓库无 books 文件）。即第 5–8 项资产在仓库授权体系之外，线上也无任何许可声明。

### 补充：submodule 化后的许可边界

参考仓库现以 **git submodule** 形式纳入主仓，固定到 `https://github.com/designfuchen/word-atlas.git` 的 `main` 分支 commit `c7bc4eef9fd93a09e84be584044ec441bac0b47b`。submodule URL 记录在根 `.gitmodules`，固定 commit 记录在主仓的 **gitlink**（`reference/word-atlas` 条目，可用 `git submodule status` 查看）；两者仅是仓库引用信息，**不构成任何新的授权声明**。

- **许可归属不变**：上表第 1–3 项（MIT 代码 / CC BY 4.0 词库 / sfx 仅「随应用一起提供」）与上述「关键覆盖缺口」结论继续适用；submodule 化只改变仓库的组织与引用方式，不扩大也不缩小授权范围。
- **路径不变**：`reference/word-atlas/...` 引用（含本文证据位置列）继续有效。
- **线上私有数据不在范围内**：线上站点 `https://0xlei.tech/words` 与开源仓库已独立迭代（上表第 9 项），**完整私有英美变体表等线上私有数据**不在该开源仓库内，也不属于 MIT / CC BY 4.0 许可范围；沿用 §2.3 与 §3 的风险分级，不得因 submodule 化而推定可用。

---

## 2. 关键事实核实（一手验证）

### 2.1 《小王子》「原创占位」标注**不是**线上现状（纠正此前的关键事实）

- 「预览样章 · 中英文均为原创占位，非《小王子》原文或正式译文。」这条文案确实存在于线上 JS chunk 中，但它属于 **fixture（预览）分支**。
- 实测生产 chunk（`Books-COlpSw27.js`）加载逻辑：`let n=await ys("books/index.json",e),t=!1; ... return{data:n,fixture:t}` —— **`fixture` 在所有生产路径中恒为 `false`**，chunk 中没有任何路径将其置 `true`。「原创占位」三处文案（版本说明、阅读器页头 `books-preview-note`、书架列表标注）均为**生产环境的死代码**。
- 生产环境实际渲染的版本说明是 `Ns()` 的非 fixture 分支：`{author} 原著 · {credit}` = **「Antoine de Saint-Exupéry 原著 · 据法文原作 · 本站新译」**。
- 内容实测佐证：`ch-1.json` 的 `en/zh` 文本是《小王子》**真实故事内容**（献词 TO LÉON WERTH、第一章蟒蛇与帽子等），与原著情节一一对应，**不是占位文字**。

**结论**：线上《小王子》是对原著的**真实新译本**（原文+中译均为该站自行翻译），而非原创占位。因此它是受著作权法保护的演绎作品，其授权链条必须按「翻译作品」评估，风险等级高于此前假设的「原创占位文本」。

### 2.2 8 本名著确无正文/音频（已验证）

- `books/the-old-man-and-the-sea/ch-1.json` 实测返回 404 兜底页（「这页跑丢了」）。
- JS chunk 中 8 本书仅硬编码元数据 + 点击 toast「正在准备中，敬请期待」；封面 `books/upcoming/*.webp` 存在（200）。
- 与此前调研结论一致：仅可作 UI 占位，不可作数据源。

### 2.3 线上与开源仓库授权**不一致**

- 仓库授权（MIT + CC BY 4.0）明确限于词库代码与数据。
- 线上站点自述开源并指向同一 GitHub 仓库，但同时声明「在线网站独立迭代」；Books/Readings 模块的数据**不在仓库内、不在任何公开许可覆盖范围内**。
- 线上 `#/about` 页的开发者说明也只提到词库文件与 `public/atlas` 的许可，未提及 Books/Readings。

---

## 3. 风险分级表

> 分级定义：
> - **技术验证可用**：内部 demo/开发期使用，不分发、不上架，风险低。
> - **需授权确认**：涉及对外分发或上架前，必须先完成授权/署名/确认动作。
> - **高风险勿用**：存在明确权利瑕疵，直接使用可能构成侵权，上架前必须替换或取得授权。

| 资产 | 技术验证/内部 demo | 测试分发 | 正式上架 | 说明 |
| --- | --- | --- | --- | --- |
| 仓库代码（MIT） | ✅ 可用 | ✅ 可用（保留版权声明） | ✅ 可用（保留 LICENSE） | 低风险 |
| 词库文本/插画/录音（CC BY 4.0） | ✅ 可用 | ✅ 可用（需署名） | ✅ 可用（需署名 + 修改声明） | 按 CONTENT_LICENSE.md 署名即可 |
| Reading 271 篇短文 | ⚠️ 可用（若项目方即站点权利人） | ⚠️ 需授权确认 | ⚠️ 需授权确认 | 无公开许可；若我方即作者则自持权利，否则不可直接使用 |
| Books《小王子》正文+音频+封面+插画 | ⚠️ 可用（仅内部验证，不分发） | ❌ 需授权确认 | ❌ **高风险勿用**（未完成授权链前） | 演绎作品；「本站新译」的翻译权链条未经证实 |
| 8 本名著占位（元数据） | ✅ 可用 | ✅ 可用 | ✅ 可用（元数据） | 书名/作者/年份为事实信息；一句话简介建议自行改写 |
| 8 本名著封面图 | ⚠️ 可用（内部） | ⚠️ 需授权确认 | ⚠️ 需授权确认/自绘替换 | 无授权声明 |
| 界面声音 sfx | ✅ 可用（仓库内） | ⚠️ 需授权确认 | ⚠️ 需授权确认 | 仅「随应用一起提供」，未见允许二次分发/集成到其他应用的明确条款 |
| 未来上架名著的正文 | — | — | ⚠️ 分书评估 | 见 §3.1 逐书分析 |

### 3.1 8 本名著的公有领域状态速查（供未来排期参考，非法律结论）

| 书 | 首版年份 | 原著（美国） | 说明 |
| --- | --- | --- | --- |
| 傲慢与偏见 | 1813 | 公有领域 | |
| 圣诞颂歌 | 1843 | 公有领域 | |
| 爱丽丝漫游奇境 | 1865 | 公有领域 | |
| 福尔摩斯探案集 | 1892 | 公有领域（末批 1927 年作品已于 2023 年进入公有领域） | |
| 时间机器 | 1895 | 公有领域 | |
| 野性的呼唤 | 1903 | 公有领域 | |
| 了不起的盖茨比 | 1925 | 公有领域（2021 年起） | |
| 老人与海 | 1952 | **仍在版权期内**（美国 95 年，至 2048） | 原著本身即不可自由使用，上架需取得授权 |

**注意**：即使原著公有领域，**现成的中译本/英译本仍各有独立版权**（译者权利）。直接复制市面译本属于高风险；可行路径是自行翻译公有领域原著或取得译本授权。各国版权期限不同，分发地域需逐项确认（本表仅按美国规则粗略估算）。

---

## 4. 分阶段行动项

### 阶段 A：当前技术验证 / 内部 demo

**可放心使用**：
- 开源仓库代码、词库数据、插画、词条录音（CC BY 4.0，注意在应用内 About/设置页保留署名）。
- Books《小王子》全部数据（正文/音频/封面/scenes）：**仅限内部验证与开发调试**，不对外分发。
- Reading 短文索引与内容：同样仅限内部验证。
- 8 本名著元数据与占位 UI。

**建议动作**：
1. 数据获取做成可切换/隔离的 `BooksSource`（fixture 与 remote 分离，正好与线上 chunk 的 fixture 设计一致），线上数据不硬编码进正式构建产物。
2. 内部包中标注数据来源与「仅供技术验证」注释，避免后续误发布。

### 阶段 B：测试分发（TestFlight / 内测包 / 小范围公测）

需要完成：
1. **确认权利归属关系**（最高优先级，见 §5 问题 1）：项目方是否与线上站点/仓库作者（designfuchen）为同一主体。若是，多数「授权确认」实为自持权利的自查；若否，所有线上独有数据都需要书面授权。
2. 书面化 Books/Readings 内容授权：若为自持，建议仿照 `CONTENT_LICENSE.md` 新增 books/readings 的授权说明文件（哪怕仅声明版权所有）。
3. 确认 sfx 「随应用一起提供」是否允许集成到独立 Flutter 应用再分发；不明确则替换或取得明确许可。
4. 若 Books 音频使用 ElevenLabs 等合成语音：确认订阅计划的**商用授权条款**覆盖「应用内分发」（仓库词库录音已声明只授权成品音频文件，books 音频无对应声明）。
5. 测试分发包内保留 CC BY 4.0 署名（词库部分）。

### 阶段 C：正式上架（App Store / 各应用市场）

必须完成：
1. **《小王子》授权链**（高风险项）：
   - 原著权利地域分析：作者 Saint-Exupéry 卒于 1944 年——按中国大陆规则（死后 50 年）原著已进入公有领域（1995 年起）；但法国/欧盟因「战时延长 + Mort pour la France 加 30 年」可能保护至约 2032 年；美国 1943 年版权利状态需单独核查。**分发地域决定结论，必须由法务逐辖区确认。**
   - 「本站新译」的翻译行为本身需在原著仍受保护的辖区获得翻译权许可。
   - 排查译文是否与现存受版权保护的英译本（Katherine Woods 1943 / Richard Howard 2000 等）存在实质性相似。
   - 若无法完成确认：替换为「自译公有领域原著（仅限原著已 PD 的辖区）」或取得正式授权，或暂不提供该书面市。
2. ** Books 音频/封面/插画/scenes 素材**：取得明确书面授权或自行重制（AI 生成素材需记录生成工具及其商用条款）。
3. ** Reading 短文**：书面授权或权利声明（自持则内部确认）。
4. 应用商店版权声明页：如实列明 MIT 代码、CC BY 4.0 词库（含署名与修改说明）、Books 内容来源与授权方式。
5. 后续每本名著上架前按 §3.1 逐书评估（《老人与海》原著仍在版权期，需出版方授权，建议调整排期或替换书目）。

---

## 5. 待产品/法务确认的清单

1. **权利归属（决定后续所有路径）**：word-atlas-plus 项目方与线上站点（0xlei.tech/words）及 GitHub 仓库（designfuchen/word-atlas）的作者是否为同一主体？线上独有数据（Books/Readings）是否由我方创作并自持版权？
2. **「本站新译」的权利证明**：该译本由谁翻译？是否签有职务/委托创作协议？能否出具「原创翻译、未复制现有译本」的声明？
3. **《小王子》地域性结论**：计划上架的辖区（中国大陆、美国、欧盟…）中，原著分别在哪些辖区已进入公有领域？法务对法国战时延长条款的适用结论？
4. **Books 音频声音授权**：中文/英文朗读音频由何种 TTS/真人录制？相应服务（如 ElevenLabs）的商用条款是否覆盖「打包进移动应用分发」？
5. **sfx 复用条款**：「界面声音和配乐随应用一起提供」是否构成允许第三方应用集成再分发的许可？还是仅指原站 web 应用？
6. **AI 生成素材（封面/插画/scenes）**：生成工具的商用条款；按现行 AI 生成物可版权性口径，如何固定权利与避免与现有作品巧合相似。
7. **分发形态的责任差异**：把 Books 数据**打包离线内置**进应用 vs **运行时热拉取**线上接口——两种形态在著作权（复制权/信息网络传播权）上的定性，请法务给出意见。
8. **《老人与海》替换决策**：原著仍在版权期内，是否从「即将上架」名单移除，或改为取得授权后上架？

---

## 附：本次核实新增/纠正的事实清单

1. **纠正**：此前依据 atlas-books.md §2.7 认为「线上页面明确标注《小王子》为原创占位」——实测生产 chunk 中 `fixture` 恒为 `false`，该标注是 fixture 分支死代码，**线上并未显示**；线上显示的是「原著 · 据法文原作 · 本站新译」，且正文为真实故事内容的新译。
2. **确认**：8 本名著无正文/音频（`the-old-man-and-the-sea/ch-1.json` 实测 404 兜底页）。
3. **确认**：开源仓库授权（MIT + CC BY 4.0）仅覆盖词库；`readings/` 与 `books/` 数据不在仓库内，也无任何公开许可。
4. **确认**：线上站点 footer 自述「免费开源」并链接 GitHub 仓库，但 `#/about` 页的许可说明未覆盖 Books/Readings。
