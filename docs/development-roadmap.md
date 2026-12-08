# 功能开发任务总表（线上对齐路线图）

> 本文是对 `docs/research/` 四份模块调研文档的**综合与排序**，用于决策"先做什么、依赖是什么、每阶段交付什么"。
> 详细规格（数据 schema、交互状态机、逐字文案、验收标准）见各模块调研文档，本文不重复。
>
> 调研对象：线上产品 `https://0xlei.tech/words/`（一手 JS chunk 取证）；对照当前 Flutter 实现。
> 优先级：**P0** = 首版最小闭环；**P1** = 完整体验；**P2** = 增强/polish；**P3** = 仅占位。

---

## 1. 核心结论：线上 vs 当前的结构性差距

线上导航五项为 **今日 / 图鉴 / 书房 / 练习 / 我的**，异步 chunk 另有 `Learn`、`ReadingPage`、`About`。当前 Flutter 实现以开源基础版为蓝本，存在三类差距：

| 类别 | 模块 | 差距 |
| --- | --- | --- |
| **全新模块（当前无）** | 书房 Books | 文学名著分级阅读器：书架、章节星图、中英对照、点词查义、逐句朗读（变速/英美）、阅读设置、全屏聆听模式。数据接口已验证公开可得 |
| **全新模块（当前无）** | 阅读 Reading | 词光短文 + T/F/NG 判断题；答题写入独立 `progress.drills`，**不计入单词复习进度**。270+ 篇数据接口已验证公开可得 |
| **有但需对齐** | Today / Learn / Atlas / Practice / Me | 交互与文案细节差异：自动评分闭环、反馈卡、拼写字母槽、三视图+虚拟滚动、五档状态筛选、20×7 热力图、考试计划等 |
| **当前多余** | 星图 Galaxy（独立 Tab） | 线上无独立星图导航，星图是图鉴内的"星图视图"。建议并入 Atlas，让出第 3 位 Tab 给书房 |

**数据可行性已实测确认**：`books/index.json`（小王子 27 章全文/音频/插画）、`atlas/extras/readings/index.json`（270+ 篇）均公开 200。内容版权需产品/法务确认（详见 §5 风险）。

---

## 2. 任务总量与分布

| 模块文档 | 任务 ID 段 | 数量 | 首版闭环（P0）重点 |
| --- | --- | --- | --- |
| today-learn.md | TL-01~28 | 28 | Learn 自动评分闭环、反馈卡、拼写字母槽 |
| atlas-books.md | AT-01~06 / BK-01~21 | 27 | Books 数据/端口/书架/阅读器/朗读（BK-01~14）、Atlas 筛选与视图 |
| practice-reading.md | R1~9 / P1~4 / P3b | 14 | Reading 模型/数据源/骨架、T/F/NG 答题与 `drills` 记录 |
| me-galaxy.md | ME-01~12 / NAV-01~02 / GAL-01~05 | 19 | 统计/热力图/考试计划、导航改造、星图并入图鉴 |
| **合计** | — | **88** | — |

> 各任务的确切优先级（P0/P1/P2/P3）与验收标准见对应模块文档的 §6 任务表；本文按阶段而非优先级整合。

---

## 3. 分阶段交付路线

> 阶段按依赖关排序；同一阶段内任务可并行。跨文档的依赖（如 NAV-01 依赖书房、AT-06 与 GAL-01 联动）已在任务备注中标注。

### Phase 0 — 数据地基与公共底座（P0，可立即开工）

先把领域模型与数据源准备好，后续所有模块都依赖这些。

| 任务 | 内容 | 文档 |
| --- | --- | --- |
| BK-01 | Books 领域 freezed 模型 + 严格校验 DTO | atlas-books |
| BK-02 | `core/ports` 新增 `BooksSource` / `BooksStore` 端口 | atlas-books |
| BK-03 | network `BooksApi` / `RemoteBooksSource`（缓存/404/HTML 兜底） | atlas-books |
| BK-04 | storage `LocalBooksStore`（两套 key、校验、导入导出） | atlas-books |
| R1 | Reading freezed 模型 + `[[id\|text]]` 解析 + `Progress.drills` 字段 | practice-reading |
| R2 | `ReadingSource` 端口 + network 实现（含重试/校验） | practice-reading |
| TL-28 | core 扩展：`wordOfTheDay`/`addExtraNew`/`SfxPlayer` / settings 字段 | today-learn |
| — | `Progress.version` 递增 + 迁移：为 `drills` / books 状态做向后兼容 | 跨模块（ME-09/BK-20/R1） |

> **决策点 D1**：Books/Reading 状态"并入 `Progress`"还是"独立 SharedPreferences key"。路线图默认**并入 `Progress` + 版本迁移**（备份统一），需产品确认。

### Phase 1 — 打通最小可用闭环（P0）

目标是"能读书、能答题、学习交互正确、导航切到线上形态"。

| 任务 | 内容 | 文档 |
| --- | --- | --- |
| BK-05~06 | `feature_books` 骨架 + 路由/DI + 书架 UI（含 8 本占位卡） | atlas-books |
| BK-08~10 | 章节加载页 + 阅读器骨架 + 段落/词级渲染（三模式） | atlas-books |
| BK-11~14 | 点词查义 + 阅读设置 + 朗读引擎 + 底部播放器 | atlas-books |
| BK-16 | 滚动进度 / 已读判定 / 书签 / 恢复位置 | atlas-books |
| R3 | `feature_reading` 骨架 + `ReadingRoute` + 双 Tab | practice-reading |
| R7~8 | T/F/NG 答题 + 独立 `drills` 记录 | practice-reading |
| TL-01~05 | Learn：键盘支持、反馈卡、自动评分闭环、选项样式、拼写字母槽 | today-learn |
| AT-01~02 | Atlas：搜索升级 + 五档状态/话题筛选 | atlas-books |
| ME-01~04 | Me：统计对齐、热力图、考试计划、dailyNew 1–200 | me-galaxy |
| NAV-01 | 导航对齐：移除 `GalaxyRoute`，加入 `ReadRoute`（书房壳） | me-galaxy |

> **决策点 D2**：Learn 是否彻底移除手动评分四按钮（TL-03）以对齐线上自动评分，或保留"专家模式"开关。
> **决策点 D3**：星图去留——路线图默认"并入 Atlas 星图视图"（GAL-01），需 lead/产品拍板；若完全移除，GAL-01~05 取消。

### Phase 2 — 完整体验（P1）

| 模块 | 任务 | 内容 |
| --- | --- | --- |
| Books | BK-07, BK-15, BK-17, BK-19, BK-20 | 书详情星图、全屏聆听、章末词表、平台适配、备份集成 |
| Reading | R4~6, R9 | 短文列表/筛选、正文 token 渲染、查词弹层、本地化与回归 |
| Today/Learn | TL-06~14, TL-15~19, TL-28 | 慢速/音效/动效/总结、Today 三态卡/ greet/streak/每日一词 |
| Atlas | AT-04~05 | 虚拟滚动、词卡 morph 转场 |
| Practice | P1~2 | 选词范围、词级判定算法移植 |
| Me/Galaxy | ME-05~11, NAV-02, GAL-01~02 | 设置补全、主题扩展、关于页、快捷键同步、星图迁移+手势 |

### Phase 3 — 增强与治理（P2/P3）

Books 缓存/prefetch（BK-18）、可访问性埋点（BK-21）、Today 开场 canvas/考试计划/路线（TL-20~27）、Practice 句集与雅思专项入口（P3/P3b/P4）、星图 HUD/星座海报/mini 星图（GAL-03~05）、环境音归属迁移（ME-12）等。

---

## 4. 关键跨模块依赖链

```mermaid
flowchart LR
  P0[Phase 0: 模型/端口/数据源] --> BK[Books 链 BK-05→21]
  P0 --> RD[Reading 链 R3→9]
  P0 --> LN[Learn 闭环 TL-01→14]
  P0 --> AT[Atlas 对齐 AT-01→06]
  AT -->|AT-06| GAL[星图并入图鉴 GAL-01→05]
  BK -->|提供书房页| NAV[NAV-01 导航改造]
  RD -->|短文 tab| NAV
  GAL -->|让出 tab| NAV
  NAV --> NAV2[NAV-02 快捷键同步]
  BK -->|BK-12 承接环境音| ME[ME-12]
  LN -->|TL-09 总结| GAL5[GAL-05 mini 星图]
```

**必须按顺序的三条链**：
1. `AT-06`（星图接入 Atlas 视图）→ `GAL-01`（迁移入口）→ `NAV-01`（移除独立 tab）——否则导航改造后星图无处可达。
2. `BK-03`（Books 数据源）→ `BK-05`（骨架）→ `BK-08`（章节页）——书房页落地前，NAV-01 不能引用空路由。
3. `R1`（`Progress.drills`）→ `R8`（答题记录）——数据模型先行，否则答题无处落盘。

**设置层契约（避免入口冲突）**：ME-04「自动计划开启时禁用手动 dailyNew 滑块」只作用于**设置页的持久化写入**；Today 的「再学 5 个新词」CTA 会用 `{extra:5, planAuto:false, dailyNew:n+5}` 做**会话内临时 settings 覆盖**绕过自动计划（TL-16），不得被滑块禁用逻辑拦截。实现上保持"持久化设置只读、会话内临时副本可覆盖"的分层，无需新增字段。

---

## 5. 风险与待确认（需 lead / 产品拍板）

| # | 事项 | 结论 / 影响 |
| --- | --- | --- |
| D1（**已定**） | Books/Reading 状态并入 `Progress` vs 独立 key | **并入 `Progress` + `@Default` 迁移**（见 [decisions/d1-storage.md](decisions/d1-storage.md)）：统一备份是产品承诺，瘦 `BooksStore` 门面保解耦 |
| D2（**已定**） | Learn 移除手动评分 or 保留专家模式 | **默认自动评分 + opt-in 专家模式**（见 [decisions/d2-rating.md](decisions/d2-rating.md)）：P0 落地自动闭环解锁 TL-03，专家模式 P2 后置 |
| D3（**已定**） | 星图完全移除 or 并入 Atlas 视图 | **并入图鉴视图**（见 [decisions/d3-galaxy-merge.md](decisions/d3-galaxy-merge.md)）：用户已拍板；GAL-01~05 保留、NAV-01 让位书房 |
| R-版权（**高风险**） | 《小王子》线上为**真实新译演绎作品**（早期"原创占位"结论已证伪，系 fixture 死代码）；8 本名著仅元数据无正文，《老人与海》原著仍在版权期 | 见 [decisions/licensing.md](decisions/licensing.md) 与 [licensing/](licensing/README.md)：仅**内部技术验证可用、不分发**；正式上架前须完成翻译权授权链 + 分辖区法务确认，或替换为自译公有领域原著。**代码闸门已落地**：`ContentPolicy.remoteCopyrightedEnabled` 在 release/AOT 构建默认关闭书房远程内容，仅在 `--dart-define=CONTENT_LICENSE=granted` 时开启 |
| R-公式（**已解决**） | 考试计划反推公式已从主 bundle 还原（含 `band→CEFR` 映射、天数/冲刺/落后状态判定、daily 计算），详见 today-learn.md §1.2 | 可作 ME-03/TL-22 验收标准，无需再等产品给公式 |
| R-练习记录 | Practice 写入 `progress.typing` 保留 500 条（当前 Flutter 仅 50 条）；明确"不计入单词复习进度" | P3b 对齐容量与副标题文案，与 Reading 的 `drills` 是两条独立记录线 |
| R-音频 | 线上用 WebAudio 裁句变速，Flutter 需原生方案（新增依赖？） | BK-13 需评估 `just_waveform` / 预处理句级音频 |
| R-素材 | 动态插画 `scenes.json`、粒子 mood 授权未确认 | BK-15 可降级为静态题图，不阻断主链路 |
| R-兼容性 | 线上备份 JSON schema 与当前 `fromJson` 是否完全兼容未验证 | ME-09/BK-20 需真实文件互导验证 |

---

## 6. 详细文档索引

| 文档 | 覆盖模块 | 任务 ID |
| --- | --- | --- |
| [research/today-learn.md](research/today-learn.md) | Today 今日 + Learn 学习会话 | TL-01~28 |
| [research/atlas-books.md](research/atlas-books.md) | Atlas 图鉴 + Books 书房 | AT-01~06 / BK-01~21 |
| [research/practice-reading.md](research/practice-reading.md) | Practice 练习 + Reading 阅读 | R1~9 / P1~4 |
| [research/me-galaxy.md](research/me-galaxy.md) | Me 我的 + Galaxy 星图 + 导航 | ME-01~12 / NAV-01~02 / GAL-01~05 |
| [platform-adaptation.md](platform-adaptation.md) | PC Sidebar / 移动 tabbar 平台适配 | — |
| [verification.md](verification.md) | 跨包集成验证记录 | — |
| [licensing/README.md](licensing/README.md) | 版权授权链、分发矩阵、上线前检查清单 | — |

---

## 7. 当前进度（2026-12-01 批次）

P0 已全部落地并通过验收（analyze 0 issue、core/network/reading/DI 测试通过、macOS debug 与 Android release 构建成功）。本批次继续推进 P1：

| 工作流 | 任务 | 状态 | 交付要点 |
| --- | --- | --- | --- |
| 公共地基 | TL-28 延伸 / 授权闸门 / 共享组件 | ✅ 已完成 | `AppSettings.examDate/targetBand/planAuto`、`BooksPrefs.highlight`、`ContentPolicy`、`HeatmapGrid`、`RingProgress`、books/me/today/galaxy 中英文案 |
| Books | BK-12~BK-17 | ✅ 已完成 | 阅读设置弹层、句级朗读引擎（变速/英美/中英）、底部播放器与快捷键、全屏聆听 karaoke、章末雅思词表、进度恢复与已读判定 |
| Me | ME-01~ME-04 | ✅ 已完成 | 5 项统计与空态、20×7 热力图、考试计划反推公式与 7 种状态、dailyNew 1–200 |
| Today | TL-15~TL-19 | ✅ 已完成 | Journey 三态卡、只复习/再学 5 个、时段问候、Streak 面板、每日一词 |
| Galaxy | GAL-02 | ✅ 已完成 | 拖拽旋转、双指/滚轮缩放、两段式点击、dwell、手势与命中反变换 |
| 版权 | 授权链落地 | ✅ 已完成 | `docs/licensing/` 授权链/分发矩阵/上线检查清单，与 `ContentPolicy` 呼应 |
| 路由 | 深链修复（阻断级） | ✅ 已完成 | 子路由显式小写 path，`/atlas?view=galaxy` 与 `/galaxy` 重定向恢复；新增路由契约测试 |

> 本批次验收：全仓 `flutter analyze --no-pub` 无问题；9 个包/宿主共 98 条测试通过；macOS debug 与 Android release APK 构建成功。明细见 [verification.md](verification.md)。

### P2 批次（同日，体验增强）

| 工作流 | 任务 | 状态 | 交付要点 |
| --- | --- | --- | --- |
| 公共地基 | 设置字段 / 5 主题 / 文案 | ✅ 已完成 | `AppSettings.route/routeTopic/recall/wordFont/illus`；`AppPalette` + `AppTheme.options/modeOf/lightOf/darkOf`（classic/aurora/starlight 明暗 6 套）；`AppFonts`；me/about/galaxy/today/books 中英文案 |
| Books | BK-18 缓存与 prefetch | ✅ 已完成 | `CachedBooksSource`（内存 LRU 4 章 + 磁盘 12 章/3 MiB LRU）、`index.json` 索引、相邻章 800ms 预取、断网命中磁盘可续读、设置面板缓存管理 + 离线徽标 |
| Books | BK-19 音频会话与平台适配 | ✅ 已完成 | `AudioSessionCoordinator`（music 配置、中断暂停不自动续播、拔耳机暂停）、iOS `UIBackgroundModes=audio`；设置面板移动端底部抽屉 / 桌面 420 对话框；窗口 resize 夹滚动、输入框聚焦不抢快捷键 |
| Me | ME-05~ME-09 | ✅ 已完成 | 起点/路线+话题/先回想/自动播放/开屏/词库(dev)/导览重置、主题 5 值、字体与插画风格、复习目标 85/90/95 分段、备份时间戳 + 30 MiB + 结果反馈 |
| Me | ME-10~ME-12 | ✅ 已完成 | 独立关于页（7 区块）、`feature_me` 拆 `settings/` 五文件且 barrel 不变、环境音迁出 Me（书房承接） |
| Galaxy | GAL-03 HUD | ✅ 已完成 | 放大/缩小/回到全景/随机已学/分享 PNG（RepaintBoundary + share_plus）、边界禁用、语义标签、`showHud` 嵌入开关 |
| Today | TL-20 路线面板 | ✅ 已完成 | 六站 CEFR 双进度（seen/mastered 与图鉴同源）、起点旗标、点击 `/atlas?level=` 深链；Atlas 消费 level query（会话级） |

> P2 验收：全仓 analyze 无问题；11 个包/宿主共 133 条测试通过；macOS debug 与 Android release 构建成功。明细见 [verification.md](verification.md)。

### P3 批次（同日，闭环遗留 + 增强）

| 工作流 | 任务 | 状态 | 交付要点 |
| --- | --- | --- | --- |
| 公共地基 | 考试计划下沉 / 话题路线 / Web 闸门 | ✅ 已完成 | `computeExamPlan` 迁入 core，`todayPlan` 按 `planAuto` 取额度并按 CEFR 范围取词；`nextNew` 支持话题路线（`routeTopic` = 话题索引）；`ContentPolicy.isWebBuild` 让 Web 构建默认阻断书房正文；修正 `cefr` 索引口径（idx3=B2） |
| Books | BK-19 后台播放 | ✅ 已完成 | `audio_service` 媒体会话与通知镜像 `ReadingEngine`（播放/暂停/上下句/进度），Android/iOS 生效、其它平台 no-op；移动端 main 初始化；iOS 后台音频 |
| Books | BK-20 备份 / BK-21 可访问性 | ✅ 已完成 | 备份往返含 `books`/`drills`，旧备份缺字段回落；播放器/正文/句进度语义标签与 reduce-motion 跳转 |
| Atlas | AT-04 滚动性能 + 检索 a11y | ✅ 已完成 | 过滤逻辑抽纯函数并在 controller 缓存；缩略图按 tile 尺寸解码；`cacheExtent`/repaint 边界；视图切换保持滚动位置；搜索/清空/结果数语义 |
| Galaxy | GAL-04 星座与海报 | ✅ 已完成 | 80% 点亮判定与星座面板、HUD 已点亮入口、1080×1350 Canvas 海报、分享改 `XFile.fromData`（Web 不再依赖 `dart:io`） |
| Today | TL-22 考试横幅 | ✅ 已完成 | 四态横幅（未设置/已过/当天/倒计时 + 冲刺与落后标签）、范围进度、设置 Sheet（日期/目标分/自动计划） |
| 导览 | 首次启动 Onboarding | ✅ 已完成 | `TourOverlay` 六页、跳过/下一步/完成、Esc 与 Enter/→、reduce-motion、遮罩屏蔽底层交互；「再看一遍」经 `tourReplayProvider` 即时重播 |

> P3 验收：全仓 analyze 无问题；12 个包/宿主共 195 条测试通过；双端构建见 verification.md。

### P4 批次（同日，转场 / 点亮 / 预取 / 词库）

| 工作流 | 任务 | 状态 | 交付要点 |
| --- | --- | --- | --- |
| Atlas | AT-05 词卡 morph | ✅ 已完成 | 网格点击用词卡 `RenderBox` 全局 rect 作起点，`PageRouteBuilder`（opaque:false）内插画 FLIP 到详情头部矩形并交接给面板同位置图片（无闪烁）；详情正文抽 `WordDetailContent` 供弹层与 morph 共用；list / 星图 / reduce-motion / 无插画回落原弹层；几何抽 `word_morph_geometry.dart` 纯函数单测 |
| Galaxy | GAL-05 mini 星图与结尾点亮 | ✅ 已完成 | `sessionStarIds`（graded 插入序 ∩ newIds，尾部补未评分）+ `sessionGlowDelay`（1400ms + k×180ms）+ `miniStarOffset`（椭圆环 + FNV-1a 抖动，点必落界内）；`MiniGalaxy` 逐颗点亮（scale/glow、`AppSettings.starLit` 与 reduce-motion 双闸门、`sfx` 控制 `SystemSound`）；学习完成页嵌入 `SessionGlowCard` 并可跳 `/atlas?view=galaxy`；Me 增「点亮动画」开关 |
| Today | TL-24 预取 | ✅ 已完成 | `prefetchWordIds`（due≤4 + fresh≤6 去重保序）、`prefetchChunkIndexes`；`WordPrefetcher.warm` 在数据就绪 800ms 后按分块预热词条（data 后首帧即有词条），`warmThumbnails` 由今日页 post-frame 仅触发一次预热缩略图；全部异常静默 |
| Me | 词库切换消费 | ✅ 已完成 | `dataset` 由「仅持久化」变为真实生效：core 新增 `dataset.dart`/`wordbook.dart`（宽松解析本地词库）与 `WordbookStore` 端口；storage `LocalWordbookStore` + 进度键 `word-atlas:v2:<datasetId>` 与 `switchDataset`（切库隔离、重启按 settings 自动回切）；network `LocalAtlasSource`（缓存 + `invalidate`）；`atlasSourceProvider` 依 `settings.dataset` 解析；Me 增「导入本地词库」与即时切换（private 空库不落盘并提示） |

> P4 验收：全仓 analyze 无问题；12 个包/宿主共 252 条测试通过；双端构建见 verification.md。

### P5 批次（同日，话题 / teaser / 开场 / 词库工具）

| 工作流 | 任务 | 状态 | 交付要点 |
| --- | --- | --- | --- |
| Today | TL-21 话题磁贴 + 星图入口 | ✅ 已完成 | `topic_tiles.dart` 纯函数按 `info.topics` 逐话题统计 seen/mastered（复用 `isMasteredCard` 口径）；`TopicTilesCard` Wrap 磁贴 + 星图入口卡；磁贴 `/atlas?topic=<key>&view=grid` 深链，Atlas 新增 `?topic=` 一次性应用（并修复 level 深链在 provider 已缓存时不触发） |
| Today | TL-25 今日新词缩略图 | ✅ 已完成 | `TeaserStrip` ≤5 张 56×56 缩略图，失败降级金色底 + 词首字母，空计划整块隐藏；配合 P4 预取命中 ImageCache |
| Today | TL-27 清理死字段 | ✅ 已完成 | 移除 `TodayState.recentMistakes`（全仓无消费方） |
| ui_kit | TL-26 星光开场 | ✅ 已完成 | `starlight_splash_logic.dart`（`shouldShowSplash` / `todaySplashKey` / `splashStarPositions` 拒绝采样、界内、最小间距 24、确定性）+ `StarlightSplashGate`（每日一次、2.2s 逐颗点亮、hover/点星回调、三路关闭并落盘 `AppSettings.splashDate`、reduce-motion 静止全亮）；`settings.splash` 关闭后不出现；Today body 接入，点星按今日计划词序打开词卡 |
| 词库 | 导入模板 / 校验报告 | ✅ 已完成 | core `validateWordbook` 逐条校验（根因 + 逐词问题 ≤10 条合并）与 `wordbookTemplate` 模板导出；Me 导入本地词库先校验，通过即显示「{n} 个词，{t} 个话题」与问题摘要 |
| 备份 | 分组备份 | ✅ 已完成 | `exportAllBackups`（`kind:grouped` + `progresses` 按词库分键）、`importBackup` 兼容单库/分组两种格式、`importedDatasetCount` 计数；Me 新增「导出全部词库」，恢复分组备份后刷新数据源与进度 provider |

> P5 验收：全仓 analyze 无问题；12 个包/宿主共 298 条测试通过；双端构建见 verification.md。

**下一批候选**：TL-26 星点接词库完整联动（hover 显示词形）、TL-23 学习偏好弹层收敛、Android 前台服务常驻时长优化、Poster 字体内嵌、分组备份文件名区分（旧版本兼容提示）。

### §8 P6 批次（2026-12-01，hover 词形 / 偏好弹层 / 海报字体 / 前台服务）

| 模块 | 任务 | 状态 | 说明 |
| --- | --- | --- | --- |
| Today | TL-26 星点接词形 | ✅ 已完成 | `starlight_splash_logic.dart` 新增 `starLabel`（词形优先、★ n 回落），hover 与点击气泡显示词形（TextPainter 自适应宽、超长省略）、Semantics 读词形；Today 按 plan 序循环补齐 `starLabels`，hover 所见即点开之词 |
| Today | TL-23 学习偏好弹层 | ✅ 已完成 | `learning_prefs.dart` 纯逻辑（起点六档 planAuto 锁低档、路线两项、话题列表、`applyLearningPrefs` 归一化）+ `learning_prefs_sheet.dart`（ChoiceChip 弹层，保存走 `persistExamSettings` 立即重算今日计划）；入口在路线卡右上 tune 按钮 |
| Galaxy | 海报词字体 | ✅ 已完成 | `posterWordStyle(wordFont)` 委托 `AppFonts.wordStyle`，星座名主词/副词/品牌词应用 `settings.wordFont`（sans/serif/classic），null 时与旧行为逐字节一致 |
| Me | 分组备份提示 | ✅ 已完成 | 「导出全部词库」tile 副文案 `backupAllHint`（分组格式，旧版本不可导入） |
| Books | Android 前台服务加固 | ✅ 已完成 | 核验发现 audio_service 0.18.19 插件 manifest 为空、宿主此前缺服务/权限声明（媒体会话一直静默降级）；补 `WAKE_LOCK`/`FOREGROUND_SERVICE`/`FOREGROUND_SERVICE_MEDIA_PLAYBACK` + AudioService/MediaButtonReceiver 声明，`MainActivity` 继承 `AudioServiceActivity`；`idle()` 经 `shouldReleaseForeground` 置 idle 退出前台，`onTaskRemoved` 暂停+清通知；压测方案见 verification.md §8 |

> P6 验收：全仓 analyze 无问题；12 个包/宿主共 333 条测试通过；双端构建见 verification.md。

**下一批候选**：按压测方案实机执行 §8 五场景；TL-30 学习统计页深化（错词重练入口）；iOS 后台音频实测；书架封面缓存与离线包预生成。

### §9 Windows 批次（2026-12-01，平台首次落地 / TL-30 / 书架离线包）

Windows 11（Parallels 共享盘）首次完成全仓基线验证与真实桌面构建；多 Agent 并行交付 TL-30 与书架离线包。

| 模块 | 任务 | 状态 | 说明 |
| --- | --- | --- | --- |
| 平台 | W0 Windows 基线 | ✅ | pub get + 全仓 analyze + 12 包/宿主测试首次在 Windows 全绿；修复 `books_cache_test` Windows errno 32 清理竞态 |
| 桌面 | W1 Windows 构建与适配 | ✅ | `flutter build windows --debug` 首次成功（`word_atlas_desktop.exe`）；最小窗口 900×600（DPI）、产品名 `Word Atlas`、快捷键核查（Ctrl+1–5/Ctrl+B/Alt+S） |
| Today | TL-30 学习统计深化 | ✅ | `MistakePanel`（今日/累计错词、正确率、错词本）+ 错词重练入口（`SessionIntent(reviewOnly)` + `/learn` 深链）；`today.mistake*` i18n 落地 |
| Books | 书架封面缓存与离线包 | ✅ | network `BooksAssetCache` + `BookOfflineManager`；封面三级降级、离线角标、整书预下载（进度/结果反馈），`ContentPolicy` 闸门联动；两宿主 DI 注册 |

> 批次验收：全仓 analyze No issues；12 包/宿主共 360 条测试通过（333 → 360）；Windows desktop debug 构建成功。明细见 verification.md §10。

**下一批候选**：Android §8 真机压测 / iOS 后台音频实测；错词重练 practice 语义（不计入 FSRS 进度）；storage 按书缓存查询与离线标记失效联动；阅读器 plate 本地插画渲染；melos 双平台兼容。

### §10 批次 2（2026-12-01，practice 语义 / 离线完整性 / melos）

| 模块 | 任务 | 状态 | 说明 |
| --- | --- | --- | --- |
| core/learn/today | W4 错词重练 practice 语义 | ✅ | `ActiveSession.progressExempt` 旧数据兼容；exempt 跳过 FSRS 与 r/c/n 记账、t 照常；错词本保留；i18n 落地 |
| storage/network/books | W5 离线完整性链 | ✅ | 按书磁盘章节查询 + 覆盖度三态 + 续传修复；书卡/详情/缓存面板同步；i18n 落地 |
| melos/docs | W6 双平台兼容 | ✅ | 脚本 PATH 化 + build:windows/web；configuration.md 补 Windows 小节 |
| 构建 | W7 Android APK + Web | ⚠ | Web 未配置平台（产品决策）；Android APK 在 Windows ARM64 首次失败，日志重捕获中 |

> 批次 2 验收：analyze 0 issue；376 条测试全绿（360 → 376）。明细见 verification.md §11。

**下一批候选**：Android APK 构建失败诊断与修复（阻断级）；feature_learn 测试基建补齐；离线包 LRU 专用容量策略；status() 二值统一三态；真机压测（需设备）。

### §11 批次 3（2026-12-01，learn 测试 / Practice 对齐 / 离线容量 / APK 诊断）

| 模块 | 任务 | 状态 | 说明 |
| --- | --- | --- | --- |
| feature_learn | X1 测试基建 | ✅ | dev_deps 补 flutter_test/test；4 条 exempt 记账集成测试；零可测性重构 |
| feature_practice | X2 线上对齐 | ✅ | typing 500 条 + 四档选词范围 + judge 词级判定纯函数（未接 UI）；24 条测试 |
| storage/network/books | X3 离线专用容量 | ✅ | 64 章/24MiB 只增不减扩容 + configureCapacity 回调 + 容量不足快速失败；两宿主 DI 接线 |
| 构建 | X4 APK 诊断 | ✅ | 根因：UNC 路径不被 Flutter Gradle 支持（非代码缺陷）；本地 NTFS 干净快照 + 32 个生成文件后 release APK 构建成功（59.0MB） |

> 批次 3 验收：analyze 0 issue；413 条测试全绿（376 → 413）。明细见 verification.md §12。

**下一批候选**：Practice P2 judge 纯函数接 UI + P3 句集/模式；英美变体表补全（需业务数据）；Android APK 在 NTFS 本地路径的最终构建确认；iOS 真机压测 / 后台音频（需 macOS+设备）；离线包 LRU 容量长期占用的退出策略。

### §12 批次 4（2026-12-02，Practice P2/P3 整合 / 离线包退出策略 / iOS 音频核验）

承接 §11 的候选清单：把已交付但未整合的 Practice 与离线包改动回填 i18n、接通 DI 并终验；真机类任务只做静态核验与压测清单。

| 模块 | 任务 | 状态 | 说明 |
| --- | --- | --- | --- |
| Practice | P2 judge 接 UI / P3 句集模式 | ✅ | 逐词着色（ok/wrong/extra/missed/variant/near）+ 六档反馈改走 `t.practice.judge.*`；daily/ielts/mix 句集、blind/slow 偏好持久化、音频缺失三档提示、WPM<1s 归零/听写上限 400/打字 260ms 跳题；typing 500 条上限；44 条测试 |
| Books | 离线包 LRU 退出策略 | ✅ | `restoreDefaultCapacity(deleteOverflow)` + `BookOfflineManager.deleteOfflinePack/releaseOfflineCapacity`，两端 DI 接线；面板「清理离线包 / 收缩缓存」+ I18n 伴生函数，缓存回落默认 12 章/3MiB |
| Books/iOS | 中断单一源 | ✅ | `AudioPlayer(handleInterruptions: false)`：just_audio 不再在 interruption end 自动 play()，由 `AudioSessionCoordinator` 单一接管「暂停 + 提示 + 用户手动恢复」，避免句级队列状态与播放器失配 |
| i18n | 内联文案回填 | ✅ | practice 89 处 `t.practice.*`（删 `_tx`/`_isZh`）、books 13 处 `t.books.*`，补 84 个中英文 key；纯逻辑保留中文基线 + I18n 伴生函数出口；修复 `{mb}/{mib}` 占位符不匹配 |
| iOS | 后台音频核验 | ✅ | `AudioServiceConfig` 无 iOS 项、AVAudioSession 由 audio_session + just_audio 配齐、锁屏元数据由 audio_service 插件管理，`Info.plist` 已有 `UIBackgroundModes: audio` → 原生配置零改动；§13 六场景压测清单待真机执行 |

> 批次 4 验收：全仓 analyze 无问题；14 包/宿主共 446 条测试通过（413 → 446）；macOS debug 与 Android release AOK（62.3MB）构建成功。明细见 verification.md §14。

**下一批候选**：英美变体表补全（需业务数据）；Android 前台服务 §8 与 iOS §13 真机压测执行；Reading R1–R9 短文模块；Web 平台配置（产品决策）。

### §13 批次 5（2026-12-02，Reading R4–R9 短文模块深化）

承接 §12 的候选清单：R1–R3 已有模型/数据源/路由骨架，本批补齐线上短文的列表、正文、查词、判断题闭环与本地化。英美变体表、两端真机压测、Web 平台仍受业务数据/设备/产品决策限制，本批不处理。

| 模块 | 任务 | 状态 | 说明 |
| --- | --- | --- | --- |
| Reading | R4 短文列表 | ✅ | CEFR 筛选、12 篇分页、已学进度/已练习/正在读标记、空态与错误态；排序复用 `rankReadings` |
| Reading | R5 正文与工具栏 | ✅ | 头部 chips、重点词区、token 已学/未学样式、图例、中英对照与五档字号；偏好下沉 `AppSettings.readingFontIndex/readingBilingual` 持久化 |
| Reading | R6 查词弹层 | ✅ | 轻量预览 + 发音 + 查看词卡两段式；移动抽屉/桌面有界气泡，ESC 与外部点击关闭 |
| Reading | R7–R8 判断题 | ✅ | T/F/NG 说明与单选锁定、即时解析、三档结果文案、重新练习轮次；只写 `drills["read:<id>"]`，不计入 FSRS |
| Reading | R9 本地化与回归 | ✅ | 新增 `t.reading.*` 中英词条，全部内联文案回填；空态/错误态/骨架齐备，两端布局约束 |

> 批次 5 验收：全仓 analyze 无问题；14 包/宿主共 465 条测试通过（446 → 465）；macOS debug 与 Android release APK（62.6MB）构建成功。明细见 verification.md §15。

**下一批候选**：英美变体表补全（需业务数据）；Android §8 / iOS §13 真机压测执行；Reading 离线短文包与阅读活跃度统计；Web 平台配置（产品决策）。

### §14 批次 6（2026-12-02，变体表 / 两端真机压测）

承接 §13 的候选清单：R4–R6 已在批次 5 交付，本批按「不依赖设备 → Android 物理机 → iOS 物理机」的优先级处理剩余三项；真机不可自动化的场景如实标记待人工，不伪造通过。

| 模块 | 任务 | 状态 | 说明 |
| --- | --- | --- | --- |
| Practice | 英美变体表补全 | ✅ | 线上私有表 256 条全量抓取还原 + 规则补全 139 条，合计 395 条；feature_practice 48 条测试全绿 |
| Android | §8 五场景真机压测 | TBD | 物理机 23113RKC6C / Android 16；报告生成后回填 |
| iOS | §13 六场景真机压测 | ⚠️ 部分 | 物理机锁屏导致 DDI 失败；已改用 iPhone 17 Pro / iOS 27.2 模拟器，UI 自动化待 macOS 辅助功能/屏幕录制授权；报告 `docs/qa/ios-audio-stress-2026-12-02.md` |
| Desktop | PC 与 mobile 对齐 | ✅ | 宿主层 `@InjectableInit(rootDir)` 对齐、desktop router/DI 契约与 widget 冒烟 14 条全过、macOS debug 构建成功；报告 `docs/qa/desktop-parity-2026-12-02.md` |
| Practice | `ref.listen` 位置修复 | ✅ | `practice_page.dart` 的偏好监听从 `initState` 移入 `build`（Riverpod 3 只允许 build 内 listen），避免首次挂载断言异常 |

> 批次 6 验收：TBD。明细见 verification.md §16。

### §15 批次 7（2026-12-02，Android release 权限修复 / Reading 离线包 / 阅读活跃度 / git submodule）

承接 §14 遗留与 §13 候选：真机压测仍受设备/权限阻塞，本批处理不依赖设备的三项开发任务，并把参考仓库登记为 git submodule、规范 `.gitignore` 后提交。

| 模块 | 任务 | 状态 | 说明 |
| --- | --- | --- | --- |
| Android | release manifest 补 `INTERNET` | ✅ | `apps/mobile/android/app/src/main/AndroidManifest.xml` 补权限（debug/profile 已有，release 缺失导致正式包无法加载内容）；本地 NTFS 快照重建 release APK 59.7MB，`aapt dump badging` 确认 `INTERNET` 且去重后 1 次；报告 `docs/qa/android-release-internet-2026-12-02.md` |
| Reading | 离线短文包 | ✅ | network `ReadingAssetCache`（纯 Dart 磁盘缓存、路径白名单、并发去重）+ `ReadingOfflineManager`（批量预下载、进度/结果、coverage/删除）；`RemoteReadingSource` 在线失败时本地 JSON 回退，两宿主 DI 接通；列表「离线包」入口、进度条、离线角标；11 条新测试 |
| Me | 阅读活跃度统计 | ✅ | core/study `computeReadingStats`（练习篇数/轮数/全对率/近 7 天活跃/连续活跃/分档，脏数据过滤、除零安全）；Me 页统计卡复用 StatCard/RingProgress；16 条新测试；`t.me.reading*` 14 条中英文案 |
| i18n | 文案回填 | ✅ | `t.reading.offline*` 4 条 + `t.me.reading*` 14 条中英词条，slang 生成后两个页面统一走 `Translations`，无内联中文基线 |
| 仓库 | git submodule 与 `.gitignore` | ✅ | `reference/word-atlas` 登记为 submodule，固定 commit `c7bc4eef9fd93a09e84be584044ec441bac0b47b`（与 docs 记录一致）；根 `.gitignore` 移除 `reference/` 整目录忽略、仅精确忽略 `reference/.DS_Store`，并说明生成文件/锁文件跨副本重建策略；configuration/README/licensing 补 submodule 约定 |

> 批次 7 验收：全仓 analyze No issues；逐包测试明细见 verification.md §17。真机类场景（Android §8 五场景、iOS §13 六场景）仍按未完成如实标注。

### §16 批次 8（2026-12-02，Reading 容量治理 / 备份兼容 / CI 自检）

承接 §15 遗留与发布流水线落地：真机/Web/授权项仍阻塞，本批只做不依赖设备、且有明确代码证据的三项并行任务。

| 模块 | 任务 | 状态 | 说明 |
| --- | --- | --- | --- |
| network | Reading 离线缓存容量治理 | ✅ | `ReadingAssetCache` 新增 100 篇 / 16MiB 双上限、LRU mtime、只增不减扩容与默认容量回落；下载保护当前文章、单篇超限保留；`ReadingOfflineManager` 批量预下载前扩容、清空后复位；16 条新测试 |
| storage | 备份 JSON 兼容性 | ✅ | 按参考仓库真实 v2 schema 校验 `app` / `version` / `progress.version`，拒绝时零改动；导出补 `version`/`exported` 且会话置 null；空分组拒绝语义统一；17 条新测试 |
| CI | Release 流水线自检 | ✅ | 新增 `ci.yml`（push main / PR）跑 8 条发布说明端到端测试与三份 YAML 结构校验；修复 `release_notes.py` 丢弃最早无正文 commit 的 bug |
| 文档 | CHANGELOG / release / verification | ✅ | 记录本版新增内容与问题修复；发布说明归类与产物校验说明同步；验证明细见 verification.md §18 |

> 批次 8 验收：全仓 analyze No issues；14 个测试目录 543 条全绿（510 → 543）。真机压测、Web 平台与素材授权仍未完成，不在本批范围。

**下一批候选**：Android §8 五场景 / iOS §13 六场景真机压测（需设备与 macOS 权限）；datasetId 跨库导入策略评估；core 层 JSON 版本校验收口；Web 平台配置（产品决策）；字体/插画授权链确认。

### §17 批次 9（2026-12-03，跨库导入修复 / 进度版本门禁 / Release 预发布）

承接 §16 的「datasetId 跨库导入策略」与「core 层 JSON 版本校验收口」，并把上一批被网络阻塞的 Release 流水线真正跑起来。

| 模块 | 任务 | 状态 | 说明 |
| --- | --- | --- | --- |
| storage | 跨词库单库导入丢数据 | ✅ | 单库备份缺 `settings` 段时，`progress.datasetId` 与 `settings.dataset` 不一致，写盘落到备份词库键、启动读当前词库键，导入进度重启后消失且覆盖来源词库；改为单库一律并入当前词库（`datasetId` 对齐、`settings.dataset` 保留当前值）；12 条测试 |
| storage | 导入前只读预览 | ✅ | `inspectBackup` → `BackupInspection`（kind / sourceDatasetId / cardCount / datasetIds / datasetMismatch），与导入共用校验口径，不写盘不改内存 |
| core | 进度 schema 版本门禁 | ✅ | 新增 `progress_guard.dart`：版本状态判定、`isSupportedProgressJson`、`isSupportedSettingsJson`、`tryParseProgress`、`tryParseAppSettings`；未来版本判为 `unsupportedNewer` 不再静默降级；30 条测试 |
| feature_me | 跨库导入确认 | ✅ | `decideBackupImport` 纯函数解耦三分支 + 11 条测试；导入前弹窗展示「来源词库 → 当前词库」，取消即不导入；`t.me.backupDatasetMismatch*` 4 条中英词条 |
| CI | Release 预发布 tag | ✅ | `v1.0.0-rc.1` 这类带后缀 tag 自动 `prerelease=true`，便于验证流水线而不误发正式版；`docs/release.md` 同步 |

> 批次 9 验收：全仓 analyze No issues；14 个测试目录 596 条全绿（543 → 596：core 108、storage 64、me 30）。真机压测、`load()` 门禁接入、Web 平台与素材授权仍未完成，不在本批范围。

**下一批候选**：`LocalProgressStore.load()` 接入 `tryParseProgress` 并对未来版本进入只读保护；`me_controller._backupKind` 改用版本门禁并区分「由更新版本写入」提示；Android §8 / iOS §13 真机压测（需设备与 macOS 权限）；Web 平台配置与字体/插画授权（产品决策）。

### §18 批次 10（2026-12-03，进度只读保护 / 更新版本导入提示 / 三平台构建修复）

把 §17 的两条「下一批候选」做实，并顺手定位了 §17 Release 预发布流水线三个构建 job 全失败的真实原因。

| 模块 | 任务 | 状态 | 说明 |
| --- | --- | --- | --- |
| core | 只读保护能力 | ✅ | 新增 `progress_readonly.dart`：`ProgressReadOnlyReason` + `ProgressReadOnlyGuard`（原因 + 显式放弃）。刻意不进 `ProgressStore`，避免全仓 fake 连锁改动 |
| storage | `load()` / `switchDataset()` 接入门禁 | ✅ | 改走 `tryParseProgress`；判定 `unsupportedNewer` / `malformed` 时只读，写路径全短路、磁盘逐字节零改动；只读按当前词库维度重算；12 条测试 |
| feature_me | 只读状态可见 | ✅ | 数据区顶部常驻横幅 + 「以当前版本覆盖」二次确认；`me_controller` 新增 `progressReadOnlyReason` / `discardReadOnly()` |
| feature_me | 更新版本备份提示 | ✅ | `backupVersionStatus` 从原文判定（分组取最严重者）；`decideBackupImport` 新增 `rejectNewer`；controller 同一道门禁返回 `-3`；22 条测试 |
| CI | 三平台构建目录修复 | ✅ | 三个 Build 步骤在仓库根跑 `flutter build`，应用却在 `apps/desktop` / `apps/mobile`，报 `Target file "lib/main.dart" not found`；改为进入应用目录构建并加 `--no-pub` |
| CI | 真实词库回归不再挂 CI | ✅ | `atlas_flow_test.dart` 依赖 1.4G submodule，缺失时显式 `skip` 并说明原因 |

> 批次 10 验收：全仓 analyze No issues；14 个测试目录 630 条全绿（596 → 630：storage 76、me 52）；`test_release_notes.py` 8 条全绿。真机压测与 Web/授权仍阻塞，不在本批范围。

**下一批候选**：只读横幅的 widget 测试基建（当前只有纯函数与 controller 层覆盖）；`exportAllBackups` 是否应跳过只读词库键；Android §8 / iOS §13 真机压测（需设备与 macOS 权限）；Web 平台配置与字体/插画授权（产品决策）。


### §19 批次 11（2026-12-03，macOS PC 环境 / 备份门禁 / widget 测试 / Android 真机）

| 模块 | 任务 | 状态 | 说明 |
| --- | --- | --- | --- |
| Release | v1.0.0-rc.3 实跑 | ✅ | run `47021621193` 六 job 全 success，预发布含 Android/macOS/Windows 三产物 + SHA256SUMS；见 verification §20.6 |
| storage | `exportAllBackups` 版本门禁 | ✅ | 跳过 v3/畸形键并显式报告；导出自包含 `skippedDatasetIds` / `skippedReasons`；7 条测试 |
| feature_me | 导出跳过提示 | ✅ | 全部跳过时拒绝保存，部分跳过提示数量；2 条中英 i18n 词条 |
| feature_me | 只读横幅 widget 测试 | ✅ | 5 条 testWidgets（52 → 57）；`MeActions` 保活 + 只读原因作为 provider state，消除跨帧 `UnmountedRefException` |
| 仓库 | `.gitattributes` / gradlew 可执行位 | ✅ | 统一 LF/CRLF 策略，文档补约定 |
| Android | §8 五场景真机压测 | ⚠️ 部分 | 物理机 23113RKC6C / Android 16，临时 harness 直达章节页（已删除）。前台服务声明与权限通过；DEF-01 播放停滞、DEF-02 暂停静置后 FGS 被拒两项失败/待人工；五场景均只跑缩短版，报告 `docs/qa/android-audio-stress-2026-12-03.md` |

> 批次 11 验收：全仓 analyze No issues；14 个测试目录 642 条全绿（630 → 642：storage +7、me +5）；macOS desktop 15/15。明细见 verification.md §21。

**下一批候选**：补齐 Books 正常导航入口后在无 MIUI 噪声环境下复核 DEF-01/DEF-02；iOS §13 真机（需解锁 + macOS 辅助功能/屏幕录制授权）；Web 平台配置与字体/插画授权（产品决策）；只读保护在导出单库 `exportBackup()` 的语义复核。

### §20 批次 12（2026-12-03，Books 入口 / PC 业务闭环 / 主题对齐 / 模拟器验证）

承接 §19 的「Books 正常导航入口」与「PC 端业务和 UI 对齐」，并用 iOS 模拟器替代真机做可覆盖的 UI 冒烟；Android 侧先用干净的 Android 15 模拟器复核音频缺陷，MIUI 物理机仅作对照。

| 模块 | 任务 | 状态 | 说明 |
| --- | --- | --- | --- |
| Books | 正常导航入口与深链 | ✅ | `feature_books` 抽出无 Scaffold 的 `BooksView`，`BooksPage` 变薄壳；书房「原版书」tab 直接内嵌 `BooksView`；两端注册 `/books`、`/books/:id`、`/books/:id/chapter/:chapter`，支持 `/read?tab=books`；两端各 +3 条路由契约测试 |
| Me/备份 | `BackupFilePicker` 真实接线 | ✅ | 桌面 `file_picker` 原生对话框 + macOS `user-selected.read-write` entitlement；移动端落盘后 `share_plus` 分享；两端 DI 显式注册；`saveJson` 改为 `Future<bool>`，桌面取消保存不再误报「已保存」 |
| Desktop | 主题令牌与窗口对齐 | ✅ | 侧栏背景 `surfaceContainerHighest`（=palette.card）、选中态 `navigationBarTheme.indicatorColor`（=palette.accentSoft）、标签走 `labelLarge`；内容宽度 1440；快捷键在输入框聚焦时不抢 tab；macOS `Word Atlas` + 900×600 最小窗口 |
| 共享 UI | 词卡弹层与学习键位 | ✅ | `showWordDetail` 桌面有界 Dialog + Esc、移动端保留抽屉；Learn 宽屏显示 1–4 键位角标、Esc 退出；补齐 `quiz.*` 4 条与关于页三段快捷键文案 |
| iOS | 模拟器替代验证 | ✅ | `QA-iPhone17Pro-iOS272` 上 debug 包安装/启动/五 tab/书房短文与原版书/词卡/学习页冒烟通过；9 张截图；§13 六场景全部标注「模拟器不可覆盖、待真机」，无一标通过 |
| Android | 正常入口 DEF-01/DEF-02 复核 | ✅ | 默认入口 APK 装到干净 Android 15 模拟器 + MIUI 真机，经正常 UI 进入小王子第 1 章。复现 DEF-01/DEF-02 并定位到 `reader_audio.dart` 的 `await play()` 时序错误；修复后两机句子 1→17→31→46、暂停 3 min 不自恢复、恢复可重进前台。报告 `docs/qa/android-normal-entry-stress-2026-12-03.md` |
| Books | 阅读页英文不可见 | ✅ | `RichText` 基础样式缺 `color`，浅色主题按白色渲染；补 `onSurface` 后真机截图复验英文可读 |
| 构建 | 依赖兼容修复 | ✅ | `file_picker 11` 与 AGP 9 内置 Kotlin 不兼容；升级 `file_picker 13.3.2` + `share_plus 13.3.1` 解决 Windows `win32` 冲突，`flutter clean` 清除 Gradle 增量缓存后三端构建通过 |
| 验收 | 全仓回归 | ✅ | analyze No issues；14 个测试目录 651 条全绿（642 → 651：desktop 15→21、mobile 7→10，其余不变）；macOS debug 构建产出 `Word Atlas.app` |

> 批次 12 验收：Books 在两端正常 UI 可达，PC 备份导入/导出与主题对齐闭环；Android DEF-01/DEF-02 已定位并修复（缩短版复核），阅读页英文可见性修复；iOS 模拟器冒烟通过但不能替代 §13 真机判定。明细见 verification.md §22。

### §21 批次 13（2026-12-03，例句查词 / 词形还原 / 浅色主题 / rc.3 复核）

| 模块 | 任务 | 状态 | 说明 |
| --- | --- | --- | --- |
| core | 例句屈折形式还原 | ✅ | `wordFormCandidates` / `resolveWordId` 命中词库原形才可点按查词，不规则形式不硬猜；9 条测试 |
| atlas | 统一查词卡 | ✅ | `showWordLookup` 供例句单词与短文重点词共用，桌面有界弹层/ESC；词形索引、`AppColors.goldDeep`、4 条 `t.lookup.*` 中英词条；删除 reading 重复实现 |
| reading | 浅色主题白字 | ✅ | `RichText` 不继承 `DefaultTextStyle`，正文显式 `onSurface`；已学词按主题取 `gold` / `goldDeep` |
| 工程 | 生成代码过期阻断 | ✅ | `analyze` 通过但 desktop/mobile 测试编译失败，逐包 `build_runner build` 后恢复；melos 批量失败不点名具体包 |
| 发布 | rc.3 复核 | ✅ | run `47021621193` 六 job 全绿；Release 附件三平台产物 + SHA256SUMS 齐全；产物对应批次 10 代码 |
| 仓库 | gradlew 模式 | ✅ | 索引 644，CI 显式 `chmod +x`；macOS 工作副本磁盘模式需同步为 644 才无纯 mode 噪音 |

> 批次 13 验收：analyze No issues；14 个测试目录 660 条全绿；5 个提交 `13d7a0e..81c162f` 已推送。明细见 verification.md §23。

**下一批候选**：打 `v1.0.0-rc.4` 出含批次 11–13 的三平台产物；Android §8 / iOS §13 完整真机压测；Web 平台配置与字体/插画授权（产品决策）；只读保护下 `exportBackup()` 语义复核。

### §22 批次 14 任务拆解（2026-12-03，线上最新节点对齐）

**节点验证**：线上入口仍为 `index-DcKz1XwR.js`，chunk 哈希与 `docs/research/` 记录一致；参考仓库上游 HEAD 与 pinned submodule 同为 `c7bc4eef`，无新提交。线上另有两块路线图仅占位的专项已上线且数据接口 200：`atlas/extras/paraphrase.json`（约 1.8MB，400 关）与 `atlas/extras/confusables.json`（约 274KB，226 组）。参考仓库不含这两份私有数据，不得入库；仅用合成 fixture 测试，并受 `ContentPolicy` 门控。

| feature / 包 | 任务 | 拆解 | 验收 |
| --- | --- | --- | --- |
| core + network + storage | 数据层 | 新增 Paraphrase/Confusables 模型、纯逻辑（判定/关卡星级/组筛选）、drill 记录扩展（`para:<w>` / `conf:<id>`，沿用 `{n,c,last}`）、远程源 + 本地 JSON 回退；不改 `Progress.version` | 纯函数单测覆盖判定、星级、筛选、空数据；备份往返保留新 key |
| feature_practice | 专项 UI | 把两个 comingSoon 入口落地为可用 drill：关卡地图/组列表、答题、结果、重练、错题入口；复用 `showWordLookup` 与 AudioBar | 页内状态机测试 + 手机/桌面布局不溢出；不写 cards/days/mistakes |
| feature_me | 只读导出语义 | 只读保护下单库导出必须拒绝导出空进度，分组导出需明示跳过；补确认/提示与回归测试 | 只读时磁盘与导出的 JSON 均不失真；取消零改动 |
| localization | 文案 | 中英双语补齐专项与只读导出提示，沿用 `.replaceAll('{x}')` 占位符 | slang 生成通过，无硬编码 |
| 宿主 | 路由/DI | 专项页按需要接入两端路由与数据源 DI，补 router 契约测试 | 两端深链可达，测试全绿 |

**并行边界**：数据层独占 `core.dart`/`ports.dart`/`network.dart`/`network_module.dart`；feature_practice 独占 practice 页与 controller；feature_me 独占 me 文件；localization 独占 i18n 源文件；宿主集成在三者完成后执行；生成代码由 lead 统一重建，避免并发 build_runner 写冲突。

**暂缓项（有依据）**：线上 Transfer（二维码/一次性链接/合并替换）依赖需登录的私有 `POST /api/transfer` 后端，且链接载荷含未授权线上数据；当前不具备可复现的独立实现条件，待后端协议与授权明确后再排期。Web 平台与字体/插画授权仍需产品决策，Android/iOS 完整压测需设备与系统授权。

#### 批次 14 完成情况（2026-12-03）
- core/network/storage：专项模型、纯逻辑、远程源与 `SpecialtyDrillStore` 已落地；drill key 为 `para:<w>` / `conf:<id>`，不改 `Progress.version`。数据受 `ContentPolicy` 门控，线上私有 JSON 未入库。
- feature_practice：两个 comingSoon 入口替换为可用 drill；关卡/组筛选、逐题作答、星级与通过状态、错题重练、空态均已覆盖。
- feature_me：只读期间单库导出拒绝保存，分组全跳过不产出空文件；补齐 i18n 与回归测试。
- 宿主：mobile/desktop 都显式注册专项 API / 数据源 / drill store；逐项比对后确认宿主层无遗漏业务能力，移动端平台特有能力不迁移。
- 验收：analyze No issues；14 目录 712 条全绿；macOS debug 与 Android debug 构建成功。明细见 verification.md §24。

**下一批候选**：Transfer 后端协议/授权明确后再排期；Android §8 与 iOS §13 完整真机压测；Web 平台配置；字体与插画授权。

### §23 批次 15（2026-12-03，macOS 沙盒出站网络）

用户实机阻断级缺陷，优先于功能开发处理。`connect()` 返回 `EPERM` 而非 TLS/DNS 错误，直接指向 App Sandbox 授权缺失而非网络库问题。

| 项 | 结论 |
| --- | --- |
| 根因 | `DebugProfile.entitlements` 只有 `network.server`（入站），`Release.entitlements` 无任何网络键；两者都缺 `network.client`（出站） |
| 修复 | 两个 entitlements 均补 `com.apple.security.network.client`；未改 Dart 代码与 `project.pbxproj` |
| 验证 | `codesign -d --entitlements :-` 读取 Debug / Release 签名产物，均含 `network.client`；`plutil -lint` OK |
| 影响面 | macOS 端全部远程能力（词库静态 JSON、私有无授权数据源、封面/插画）；Android 早已在 manifest 补 `INTERNET`，同类缺陷不会再出现在移动端 |
| 后续 | rc.4 产物（`561f460`）早于本修复，其 macOS zip 带缺陷；需重出预发布才可作为可分发版本 |

**流程教训**：平台权限类缺陷必须以「分发产物的签名/清单」为验证对象。读源文件、看本机运行都不够——本机未开沙盒的运行、或 Xcode 本地构建临时注入的构建设置都会把它掩盖掉。Debug 与 Release 走不同 entitlements 文件，必须分别验证。

### §24 批次 16（2026-12-03，品牌资产 / 界面语言 / 插画取图收敛）

| 模块 | 交付 | 关键决策 |
| --- | --- | --- |
| 品牌 | 「星页」图标：4 份源 SVG（`assets/branding/`）+ macOS 7 档 / iOS 15 档 / Android legacy 5 档 + 自适应前景 5 档 / Windows ICO 7 档 | 源 SVG 入库为唯一真相，位图由 2048 母版 LANCZOS 降采样；iOS 单出满幅无圆角源，避免圆角变体四角透明合成后露接缝 |
| 显示名 | macOS / iOS `CFBundleDisplayName` = `词光`（macOS 另改 `CFBundleName` 供菜单栏与 About）；Android 走 `app_name` 资源 + `values-en` | `PRODUCT_NAME` 保持 `Word Atlas` 不动，CI 的 `*.app` 发现与 ASCII 资产名依赖它 |
| 国际化 | 设置页「界面语言」三档（跟随系统 / 中文 / English），选中即全应用生效并落盘；`AppLocaleScope` 在 `TranslationProvider` 之上做首帧同步 | `setLocaleSync` 对 `en` 抛 `_DeferredNotLoadedError`，只能异步 + 门禁；代价是一帧空白，胜过闪中文 |
| 图鉴 | 插画取图收敛为 `illusImageUrlProvider` 唯一入口，8 个调用点全部迁移 | 私有词库透传 `source.imageUrl` 不掺 classic；morph 起点图与词卡大图同 key 同源 |
| 验收 | analyze 零 issue；**815 条测试全绿**；macOS release 58.2MB / APK release 70.7MB 构建通过并核对产物键值 | 明细见 verification.md §26 |

**待产品确认**：`AppSettings.locale` 默认 `'system'` 会让英文系统用户首次启动看到英文（此前恒为中文）。若需老用户保持中文，改 `@Default('zh')` 即可。

**已知缺口（有依据接受）**：macOS 可执行名仍为 `Word Atlas`（活动监视器显示英文）；Windows exe 名未改（标题栏与版本资源已中文）；Android 启动器标签跟系统语言而非应用内 locale；iOS 无 `InfoPlist.strings` 故语言策略与 Android 不对称。

**候选/延后**：图标的「书」意象可再强化（当前更像两块并排面板，缺书脊弧线与页缘）；`feature_books`/`feature_reading` 4 处 `Navigator.push(MaterialPageRoute)` 尚未接路由；Transfer 私有后端；Android §8 / iOS §13 真机压测；Web 平台；字体与插画授权。

### §25 批次 17（2026-12-04，移动端状态治理 / 路由深链 / 后台音频）

以「体验与功能优先、PC 与 mobile 差异显式化」为口径，先用只读审计定位有代码证据的缺陷，再按不重叠文件范围并行五路修复。

| 模块 | 任务 | 状态 | 说明 |
| --- | --- | --- | --- |
| feature_books | 后台音频回调丢失 | ✅ | `bind()` 在 `AudioService.init` 完成前 attach 到 null handler，通知栏控制整段播放周期无效；改为暂存回调、init 后补挂，`unbind` 清空避免迟到回挂；9 条测试 |
| feature_learn | 跨后台评分污染 | ✅ | 后台 5 分钟回来答对被判 `hard` 并压短 FSRS 间隔；`resyncClock()` + `_elapsed` 90s 上限 + 页面监听 `resumed`；6 条测试 |
| feature_practice | 后台时长污染 WPM / Timer 竞态 / 抽屉误关 | ✅ | 实时用时加上限并回前台重置起点，成绩不再写坏历史；两个 Timer 改为先判 `mounted`；窄屏专项抽屉禁用拖拽与遮罩关闭；顺带修 `frozenCorrect/frozenTyped` 未初始化的首提交越界；13 条测试 |
| feature_today | 跨零点数据陈旧 | ✅ | 基准时间收敛到 `todayNowProvider`，`resumed` 按日期键判断跨天并失效今日/考试计划相关 provider，同天只刷新问候语；5 条测试 |
| feature_me | 导入导出 mounted 守卫 | ✅ | 7 处 `await` 后使用 context 的分支补齐 `context.mounted`，与既有 14 处对齐；2 条 widget 测试 |
| routing | 页面内跳转接声明式路由 | ✅ | 5 处 `Navigator.push` → `pushPath`/`replacePath`；`/article/:id` 与 `/listen/:id/:chapter` 深链；两端黄金表与稳定性测试同步 |
| 验收 | — | ✅ | analyze 零 issue；**856 条测试全绿**（815 → 856）；明细见 verification.md §27 |

> 设计取舍：跨天/跨后台一律走「生命周期事件 + 日期键比较」，不引入定时轮询——页面始终保持前台跨零点时仍需下拉刷新，这是刻意保留的口径。

**下一批候选**：`ReadingEngine` 在后台被系统回收后的恢复路径（当前只保证前台播放状态不丢）；章节页末尾「回到书架」仍是 `Navigator.popUntil`，可评估改 `popUntilRoot` 语义；图鉴星图平移/缩放手势（PC 滚轮 + 移动双指）；真机复跑 Android §8 / iOS §13 剩余场景。

### §26 批次 18（2026-12-04，Windows exe 安装包 / macOS 双架构 dmg）

| 范围 | 问题/需求 | 状态 | 落地要点 |
| --- | --- | --- | --- |
| Windows 打包 | 需要 exe 安装包，向导默认中文、默认建桌面快捷方式、可改安装目录 | ✅ | 新增 `word_atlas.iss`：单语言简体中文 + `ShowLanguageDialog=no`、保留目录页、`desktopicon` 用 `checkedonce`；固定 `AppId` 支持覆盖升级 |
| Windows CI | Inno Setup 版本与中文语言文件的不确定性 | ✅ | 扫 6 / 7 两台安装并按版本升序（6 优先，商用免费）；缺中文语言文件先 `choco upgrade`，仍缺则失败，不退化成英文 |
| macOS 打包 | 要兼容 x64 的包与单独 arm 的包 | ✅ | 同 job 跑两遍 `FLUTTER_XCODE_ARCHS=x86_64 / arm64`，各出 dmg（含 `/Applications` 软链），`lipo -archs` 校验真实切片 |
| 发布任务 | 附件与校验和需改成 exe / dmg | ✅ | `sha256sum *.apk *.exe *.dmg`；Release 附件去掉 `*.zip`；`load_meta()` 支持多 `asset=` |
| 自检 | CI 契约与单测需跟上 | ✅ | `test_release_notes.py` 8/8（含 exe / dmg 与新 meta 断言）；ci.yml 契约新增 iss / hdiutil / FLUTTER_XCODE_ARCHS / dist 模式 |
| 验收 | — | ✅ | 本机 Inno Setup 7.1.1 真编译安装器成功（退出码 0、无警告）；bash / pwsh / YAML 全通过；macOS dmg 待 runner 实跑 |

> 许可提醒：Inno Setup 6 对商业使用免费，7 的编译器声明 Non-commercial use only。流水线优先 6；若项目将来商用，请在 runner 上固定 Inno Setup 6.x。

**下一批候选**：Windows 安装包代码签名（EV 证书或 Azure Trusted Signing）与 macOS 公证（`notarytool`）以消除 SmartScreen / Gatekeeper 提示；dmg 增加背景图与窗口布局（`create-dmg`）；安装器加「开机自启」可选任务；仍待真机复跑 Android §8 / iOS §13。

### §27 批次 19（2026-12-04，应用更新 / 设置拆分 / PC 快捷键）

| 范围 | 问题/需求 | 状态 | 落地要点 |
| --- | --- | --- | --- |
| 设置 | 「设置」埋在「我的」里 | ✅ | 拆出独立 `SettingsPage`，两端新增 `/settings` 全屏路由；MePage 保留入口，auto_route 黄金表同步 |
| 更新 | PC / mobile 各自更新逻辑 | ✅ | core 纯逻辑 + network GitHub Releases + storage 下载校验；宿主各自实现 `UpdateInstaller` |
| 更新 | 设置入口与每日首次检测 | ✅ | 本地日期键去重，`force=true` 手动检测；弹框可滚动、可更新/稍后/忽略 |
| 更新 | 平台权限与善后 | ✅ | Windows 静默安装提示重启；macOS 交 Gatekeeper；Android 特殊权限 + FileProvider；iOS 引导发布页 |
| PC 快捷键 | 快捷键无效与平台文案混杂 | ✅ | 显式焦点修复同帧抢焦点；macOS ⌘ / Windows Ctrl 分平台绑定与文案，11 条单测 |
| 验证 | — | ✅ | analyze 0 issue；核心/网络/双端相关 377 条通过；真机 GUI 流程待人工复核 |

**下一批候选**：更新包签名校验从「完整性」升级为「来源认证」（代码签名/公证）；Android 前台下载通知与恢复；更新失败后的自动回滚；设置页搜索。

### §28 批次 21（2026-12-08，移动端更新续装 / APK 后台下载）

| 范围 | 状态 | 落地要点 |
| --- | --- | --- |
| 更新检测与 rc 链路 | ✅ | 独立 GitHub API Dio + `/releases` 保留 prerelease；rc.12/rc.13 端到端验证、rc.14 桌面自杀竞态修复、rc.16/rc.17 已发（`.workbuddy/memory/2026-12-07.md:22-48,65-66`）；本批不重复实现 |
| 安装包形态 | ✅ | Windows exe + macOS 双架构 dmg + Android apk（`docs/release.md:31-40`） |
| Android 安装权限续装 | 🟡 | 原生把待装 APK 路径写入 `word_atlas_update`，`onResume` 授权后续装（30 分钟 TTL、文件缺失失效）；代码已落地（`MainActivity.kt:49-110`），真机待验（`docs/release.md:132`） |
| APK 后台下载 / 重复点击 | 🟡 | 切后台入队并上报进度、进程回收复用活动任务；重复点击不以「吞掉第二次」为契约，改为每次明确转发且失败后状态复位可重试（`docs/verification.md` §30.2–30.4） |
| 测试落点 | ✅ | `apps/mobile/test/background_update_downloader_test.dart`（8 条）、`apps/mobile/test/mobile_update_installer_test.dart`（6 类分支）、`packages/feature_me/test/update_controller_state_test.dart`（4 条） |
| sha256 失败清理 / iOS 引导 | 🟡 | sha256 成功/失败清理与 failed `clear(deleteFile=true)` 已自动化覆盖；`store`→`openedStore` / `MissingPluginException` 回退发布页已覆盖，iOS 专用用例待补，见 `docs/verification.md` §30.5–30.6 |
| 验收 | ⏳ | 本批不记「已通过」；自动化用例已落盘，真机矩阵待执行 |

> 已完成项按记忆与文档交叉核对引用，不把「代码合并」写成「真机通过」；更新检测失效根因与 rc 链路细节见 `docs/verification.md` §29.5 与 §30.7。

