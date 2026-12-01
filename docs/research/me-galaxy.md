# Me（我的）与 Galaxy（星图）线上调研与模块设计

> 调研对象：线上 React SPA `https://0xlei.tech/words/`（Vite 构建）与开源参考仓库 `reference/word-atlas/`。
> 对照对象：当前 Flutter 实现 `packages/feature_me/`、`packages/feature_galaxy/`、`apps/{mobile,desktop}/lib/src/shell.dart`。
>
> **证据获取方式**：线上 bundle 中文以 mojibake（UTF-8 被按 cp1252 解读，如 `æˆ‘çš„` = `我的`）形式存在，
> 本次将 chunk 下载到系统临时目录后按 `cp1252 → utf-8` 还原再提取字面量，所有结论均附 chunk 名或源码位置。
> 关键 chunk：`index-DcKz1XwR.js`（主 bundle / 导航）、`Me-Byv4oynj.js`、`Atlas-C1f_W_SD.js`、
> `LazyGalaxy-D8vJ1huN.js`、`Galaxy-CUEsijSP.js`、`Host-BZ5vxy-W.js`、`About-DISNSVtr.js`、`Books-COlpSw27.js`。

---

## 1. 线上 Me 调研（以线上为准）

### 1.1 页面结构

`Me-Byv4oynj.js` 解码后可见页面骨架：

```
header.pages.me > p.eyebrow "我的" + h1.display "我的学习"
section.stat-strip            // 5 个统计项
div.me-grid
  ├ section.panel > h3 "过去 20 周" + <ae days={t.days}/>   // 热力图
  └ section.panel > h3 "未来 7 天待复习" + ol.forecast       // 柱状 forecast
section.panel.settings > h3 "学习设置"                        // 设置全集
section.panel > h3 "学习数据"                                 // 导出 / 导入 / 清空
<About 入口组件 />                                            // 独立关于页
```

### 1.2 统计项（`stat-strip`，共 5 项）

| 统计项 | 线上文案 | 线上数据源 | 空态 |
| --- | --- | --- | --- |
| 连续学习 | 连续学习 / `天` | `t.days`（streak） | — |
| 已学 | 已学 | `h.learned` | — |
| 较熟悉 | 较熟悉 | `h.mastered` | — |
| 首次正确率 | 首次正确率 / `%` | `h.reviews ? h.accuracy : 暂无记录` | `暂无记录` |
| 学习时长 | 学习时长 / `分钟` | `h.minutes` | — |

**口径澄清（重要）**：线上 `DayStat.r/c` 语义在参考仓库 `store/store.ts:24-25` 明确为
`r = graded reviews (first attempts)`、`c = correct first attempts`；`store/session.ts:130`
用 `const first = !(step.id in sess.graded) && !step.retry` 保证重试不抬高首次正确率。
当前 Flutter `learn_controller.dart:412` 同样以 `!session.graded.containsKey(step.id) && !step.retry`
过滤，`sessionStats()`（`session.dart:189`）与 `days.r/c` 回写（`learn_controller.dart:286-291`）**口径已经一致**。
差异只在**标签文案与空态**：当前显示「正确率」且 0 次作答时显示 `0%`，线上显示「首次正确率」与「暂无记录」。

当前 Flutter 额外展示了「总复习次数」（`reviews` 卡，`me_page.dart:53`），线上 `stat-strip` **没有**这一项。

### 1.3 热力图与未来复习量

- **20 周热力图**：`<ae days={t.days}/>`，面板标题「过去 20 周」，说明文案
  「每格代表一天，颜色越深，作答越多。『较熟悉』按复习记录估算，仍需定期复习。」
  即 20×7 = 140 格，按当天 `n/r` 作答量映射色深。
- **未来 7 天待复习**：`ol.forecast`，逐日显示；全 0 时显示
  「学过新词后，这里会显示接下来每天要复习多少。」；日期标签含「今天」「明天」及 `numeric` 日期。
  当前 Flutter 是 `Row` + 自绘柱状条（`me_page.dart:109-122,152-169`），方向一致但无「今天/明天」语义与空态文案。

### 1.4 学习设置全量（`section.panel.settings`）

| # | 线上标签 | 设置键 | 线上取值 / 行为 | 当前 Flutter |
| --- | --- | --- | --- | --- |
| 1 | 每日新词 | `dailyNew` | 滑块 **1–200**；自动计划开启时 `disabled` | 有，范围 **5–50** |
| 2 | 考试计划 | `examDate` / `targetBand` / `planAuto` | 独立组件 `se()` + `H`，见 1.5 | **无** |
| 3 | 学习起点 | `startLevel` | 选择器，提示「只影响之后安排的新词…」 | 字段有（`AppSettings.startLevel`），**Me 页无 UI** |
| 4 | 学习路线 | `route` | 选择器（含按话题），提示「同一组新词来自所选话题…」 | **无** |
| 5 | 复习目标 | `retention` | **分段按钮** `0.85 / 0.9 / 0.95` | 有，连续 Slider 0.7–0.98 |
| 6 | 默认发音 | `accent` | `uk` / `us` | 有 |
| 7 | 外观 | `theme` | **5 项**：`system / light / dark / aurora(极光) / starlight(星光)` | 3 项：system/light/dark |
| 8 | 插画风格 | `illus` | `atlas(新版插画) / classic(经典插画)`，仅 `imageStyles` 可用时显示 | **无** |
| 9 | 英文字体 | `wordFont` | `serif(衬线) / sans(无衬线) / classic(复古)` | **无** |
| 10 | 自动播放发音 | `autoplay` | 开关 | 字段+setter 有，**Me 页无开关** |
| 11 | 复习时先回想 | `recall` | 开关，默认 `true`；说明「复习时先隐藏图片、释义和例句，答完再展开」 | **无** |
| 12 | 界面音效 | `sfx` | 开关 | 有 |
| 13 | 每日开屏动画 | `splash` | 开关 | 字段有，**Me 页无开关** |
| 14 | 复习时加入拼写题 | `spell` | 开关 | 有 |
| 15 | 功能导览 | `coach-reset` | 「再看一遍」按钮，重置 Host 小提示 | **无** |
| 16 | 词库 | `dataset` | `open(公开词库) / private(本地词库)`，仅开发环境显示 | 字段有，**Me 页无 UI** |

> 线上 Me **没有**环境音（ambience / ambienceVolume）设置：对 8 个 chunk 计数，
> `ambience` 仅出现在 `Books-*.js`（7 次）、`Host-*.js`（9 次）、主 bundle（19 次），`Me-*.js` 为 **0**。
> 当前 Flutter 把环境音放在 Me（`me_page.dart:85-97`），属于**当前多余 / 位置错位**，应迁到书房或全局播放器入口。

### 1.5 考试计划（线上新增，当前完全缺失）

`Me-Byv4oynj.js` 中 `se()` 组件的提示文案随状态切换：

```
planAuto && examDate && status != passed/none → "自动计划已开启，今天安排 ${daily} 个新词。"
planAuto && status == none                    → "设置考试日期后，自动计划才会生效。"
status == passed                              → "考试日期已过，现按固定数量安排新词。"
否则                                           → "关闭自动计划后，按固定数量安排新词。"
```

字段：`examDate`（考试日期）、`targetBand`（目标分数）、`planAuto`（自动计划开关）。
开启后由考试日期 + 目标分反推每日新词数，并**禁用**「每日新词」手动滑块。

**反推公式（已由 research-today-learn 从主 bundle 完整恢复，本人复核 `index.js` 原码）**：

```js
// sg(targetBand): >=8→5(C2)  >=7→4(C1)  >=6→3(B1)  否则→2(A2)；CEFR 索引表 mu=A1..C2
// ud({words,cards,days,settings,today}) 计划构建：
left      = round((examDate - today) / 864e5)          // rg()
from      = max(0, min(startLevel, 5))                  // 起点钳制
top       = sg(targetBand)
scope     = 词库中 cefr ∈ [from, top] 的词数
seen      = 其中已有 cards 的词数；unseen = scope - seen
doneToday = days[今天].n
reserve   = min(7, max(0, left))                        // lS()：考前预留 7 天冲刺（只复习）
learnDays = max(0, left - reserve)
need      = learnDays > 0 ? ceil((unseen + doneToday) / learnDays) : 0
daily     = unseen == 0 || learnDays == 0 ? 0 : clamp(need, 5, 60)
pace      = 近 7 天新词总数 / 最近有活动日序号（用于 behind 判定）
status    = left == null → none；left < 0 → passed；left == 0 → today；
            unseen == 0 → done；learnDays == 0 → sprint；
            need > 60 或（近 7 天有活动且 7 日均 < daily×0.6）→ behind；否则 ontrack

// 生效值 iS()：planAuto && examDate 且状态非 passed/none → plan.daily，否则 settings.dailyNew
```

注意**两个不同的数值范围**：手动 `dailyNew` 滑块范围 **1–200**（预设按钮 5/10/20/30），
自动计划推导出的 `daily` 被 **clamp 到 5–60**。今日页新词在自动计划下按
`cefr ∈ [startLevel, sg(band)] 且未学`（`route=topic` 再加话题过滤）范围取前 `newLeft` 个，
而非路径顺序；非自动计划才走路径式取词（与 Flutter 现状一致）。
附加文案：「自动计划尚未开启，当前按固定数量安排新词。」「这是本产品的选词建议，不是官方分数要求，也不代表达到目标分数。」

### 1.6 备份 / 导入 / 清空（`section.panel`「学习数据」）

| 操作 | 线上实现要点 |
| --- | --- |
| 导出备份 | 文件名 `word-atlas-backup-${时间戳}.json`；说明「进度保存在当前浏览器，不会自动同步。换设备或清除浏览器数据前，请先导出备份。」 |
| 导入备份 | 文件 > **30 MiB** 拒绝：「文件超过 30 MiB，无法导入。请选择词光导出的备份文件。」；成功：「已恢复 ${cards} 个词的学习记录」 |
| 清空 | 确认文案「清空当前词库的学习记录？清空后无法撤销。建议先导出备份。」；成功「学习记录已清空」 |
| 保存失败 | 「进度未能保存。请先导出备份，再检查浏览器存储空间和隐私设置。」；设置项保存失败「更改暂未保存，请重试保存或导出备份。」 |

当前 Flutter 具备导出/导入/清空三段流程（`me_controller.dart:133-166`、`me_page.dart:223-273`），
但文件名固定 `word-atlas-backup.json`、无 30 MiB 限制、无「恢复 N 个词」反馈、无保存失败提示。

### 1.7 关于页

线上有独立 About chunk（`About-DISNSVtr.js`）：「关于词光」「怎样学习」（看语境 / 主动回忆 / 按表现复习 /
记录首次作答 / 本地保存进度）、快捷键、内容从哪里来、给开发者（`data/word-atlas.json`、`public/atlas`）、阅读文档。
当前 Flutter 仅在 Me 底部渲染一行文字「关于 · Word Atlas Plus · 版本 1.0.0」（`me_page.dart:140-145`），**无独立关于页**。

---

## 2. 线上星图现状调研

### 2.1 入口结论：**没有独立星图导航**

主 bundle `index-DcKz1XwR.js` 解码后的导航数组为唯一权威证据：

```js
const zy = [
  {page:"today",    label:"今日", icon:Wb},
  {page:"atlas",    label:"图鉴", icon:Xb},
  {page:"read",     label:"书房", icon:l2},
  {page:"practice", label:"练习", icon:a2},
  {page:"me",       label:"我的", icon:h2}
];
```

**线上导航为「今日 / 图鉴 / 书房 / 练习 / 我的」五项，不含星图**。
星图入口在图鉴页内部。`Atlas-C1f_W_SD.js` 的 `P()` 明确定义持久化键 `word-atlas:view`，
取值 **三值：`grid`（默认，图片视图）/ `list`（列表视图）/ `galaxy`（星图视图）**，非这三值回落 `grid`：

```js
function P(){
  try { const s = localStorage.getItem("word-atlas:view");
        return s === "list" || s === "galaxy" ? s : "grid"; }
  catch { return "grid"; }
}
```

路由参数同步：`view=galaxy|list|grid`；`grid` 为默认，切换时 `view: e === "grid" ? void 0 : e` 不写入 URL。
`section.page.atlas` 在 `galaxy` 模式加 class `is-galaxy`，视图切换文案为
「视图 / 图片视图 / 列表视图 / 星图视图」（`segmented segmented-icons`，`data-coach="atlas-view"`）。
Host 导览提示亦印证：「换个看法 — 试试列表，或看看词汇星图。」
图鉴搜索框提示「搜索单词，在星图中定位」，`focus` 参数用于从搜索飞到指定星；
星图渲染分支为 `n === "galaxy" ? <Galaxy mode="full" focus={首条搜索结果.id}/> : …`。

> 结论：星图 = **图鉴的一个视图模式**，不是独立页面/tab；「房间」位由**书房（read）**占据。
> 视图枚举以 `grid/list/galaxy` 为准（由 research-atlas-books 交叉核实 `P()` 后更正）。

### 2.2 加载方式与双模式

`LazyGalaxy-D8vJ1huN.js` 解码后：

```js
const f = lazy(() => import('./Galaxy-CUEsijSP.js').then(e => ({default: e.Galaxy})));
// 组件 G(props): mode="full"|"mini"；IntersectionObserver rootMargin:"200px" 进入视口才挂载
```

`Galaxy-CUEsijSP.js`（48 KB）即线上星图实现，与参考仓库 `src/galaxy/` 高度同源，但**多了星座面板与海报分享**（见 2.5）。

### 2.3 渲染与布局

- `engine.ts:200`：`canvas.getContext('webgl2', …)`；失败时 `ctx2d = canvas.getContext('2d')` 降级（`engine.ts:209`），
  `detectQuality()` 分 high/low（`engine.ts:161`）；自写 shader 的 `drawGL` / `draw2D`，**未引入 three.js**。
- 布局 `layout.ts:39`：3D 螺旋星系——每个 IELTS 话题一条旋臂，`radius = 0.1 + (cefr/5)*0.72 + rand*0.16`
  （易词靠核、难词靠外缘），话题色 19 色，`topicCenters` 用于浮动标签；按 `hashSeed(word.id)` 确定性生成。
- 状态映射 `Galaxy.tsx:30`：`0 未学 / 1 学习中 / 2 已掌握 / 3 高亮（今日/本次会话）`。
- full 模式话题标签由 `onFrame → eng.toScreen()` 投影到屏幕（`Galaxy.tsx:89-104`）；
  mini 模式仅自动旋转（`autoRotate 0.06`）无交互、无标签。

### 2.4 交互状态机（full 模式，一手源码 `Galaxy.tsx:170-270`）

| 事件 | 行为 |
| --- | --- |
| `pointerdown` | `setPointerCapture`；`pointers` Map 记录触点；`drag = {x,y,moved:0}` |
| `pointermove`（双指） | 由两指距离比值 `eng.cam.dist *= pinch/dist` 实现 pinch 缩放 |
| `pointermove`（单指拖动） | `yaw -= dx*0.006`；`pitch = clamp(pitch + dy*0.005, 0.12, 1.45)`；累加 `moved` |
| `pointermove`（鼠标悬停） | `eng.pick()` → **dwell 120ms** 后才显示词卡 tip（避免扫过闪烁）；离开 260ms 隐藏；`twinkle` 音效 400ms 节流 |
| `pointerup` | `moved > 8` 视为拖拽、**不触发点击**；命中半径鼠标 16px / 触摸 26px；触摸**两段式**（首次 tap 预览，第二次 tap 打开）；鼠标 `flyTo` 后 350ms `openWord` |
| `wheel` | `cam.dist *= exp(deltaY*0.0012)`，`clamp(0.35, 4.2)`；`preventDefault` 阻止页面滚动 |
| `keydown` | 方向键旋转 yaw/pitch，`+/-` 缩放 |
| HUD 控件 | 放大、缩小、回到全景（`reset + replayIntro`）、随机查看已学单词、分享我的星图 |

### 2.5 星座点亮与海报（线上新增，参考仓库无）

线上 chunk 新增 `section.cpanel`「话题星座」：

- 文案：「已点亮 X / N 座」「本话题中有学习记录的词达到 **80%**，即可点亮星座。点亮不代表已经掌握。」
- 每座卡片显示 `learned/total` 与点亮状态，可单独「分享 XX 座海报」。
- 海报生成：`1080×1350` canvas，含「话题星座 · 第 N 座，共 M 座」「点亮进度 X%」「已点亮」等元素（`Galaxy-CUEsijSP.js` 解码片段）。
- HUD 新增「已点亮星座 X / N」按钮，可滚动定位到星座面板；选中星座展示 `galaxy-focus` 详情，可「收起星座」。
- 会话总结 `ignite` 模式：今日星逐一点亮（1400ms + k*180ms）并配 `voice-galaxy-lit.mp3`，首次进入 full 星图播 `voice-galaxy-hello.mp3`（`Galaxy.tsx:127-168`）。

### 2.6 当前 Flutter 星图对照

当前 `galaxy_page.dart` 用 `CustomPaint` 2D 绘制 + 6s 呼吸动画；`onTapUp`（`galaxy_page.dart:238-270`）
以簇中心半径 `0.018`、退化最近星半径 `0.0009` 做点击拾取，随后弹出话题 `BottomSheet`
（词列表 + 「送入学习」）。坐标由 `galaxy_controller.dart:113-166` 的椭圆簇心 + 黄金角螺旋生成。
**缺失**：拖拽旋转、缩放（wheel/pinch）、dwell 悬停、触摸两段式、flyTo、3D 螺旋、话题色板、
星座点亮、海报、mini 模式、搜索定位；且它错误地占据了一个独立导航位。

---

## 3. 当前实现对照表

### 3.1 导航结构（差异最大）

| 导航位 | 线上 | 当前 Flutter | 判定 |
| --- | --- | --- | --- |
| 1 今日 | `today` Today | `TodayRoute` | 对齐 |
| 2 图鉴 | `atlas` Atlas | `AtlasRoute` | 对齐，但当前**无 galaxy 视图** |
| 3 **书房** | `read` Books/ReadingPage | **缺失** | **当前缺**（由书房模块任务补齐） |
| 4 练习 | `practice` Practice | `PracticeRoute` | 对齐 |
| 5 我的 | `me` Me | `MeRoute` | 对齐 |
| — 星图 | **无独立项**（图鉴视图） | **`GalaxyRoute` 占第 3 tab** | **当前多余 / 位置错误** |

影响文件：`apps/mobile/lib/src/shell.dart:15-32,36-42`、`apps/desktop/lib/src/shell.dart:21-35,47-63`
（含 Alt/Ctrl/⌘ + 1–5 快捷键与折叠侧栏标签列表）。

### 3.2 Me 逐项对照

| 项 | 线上 | 当前 | 判定 |
| --- | --- | --- | --- |
| 连续学习 / 已学 / 较熟悉 | 有 | 有 | 对齐 |
| 首次正确率 + 空态 | 有 | 有数据但标签为「正确率」、空态 0% | **当前缺（文案/空态）** |
| 学习时长 | 有 | 有 | 对齐 |
| 总复习次数卡 | 无 | 有 | **当前多余** |
| 20 周热力图 | 有 | 无 | **当前缺** |
| 未来 7 天复习 + 今天/明天 + 空态 | 有 | 柱状图，无标签/空态 | **当前缺（部分）** |
| 每日新词 1–200 | 有 | 5–50 | **当前缺** |
| 考试计划 | 有 | 无 | **当前缺** |
| 学习起点 / 学习路线 UI | 有 | 无 | **当前缺** |
| 复习目标 85/90/95 分段 | 有 | Slider 连续 | 行为可用，交互不一致 |
| 主题 5 值 | 有 | 3 值 | **当前缺 aurora/starlight** |
| 插画风格 / 英文字体 | 有 | 无 | **当前缺** |
| 自动播放发音 / 开屏动画开关 | 有 | 字段有、UI 无 | **当前缺** |
| 复习时先回想 | 有 | 无 | **当前缺** |
| 功能导览「再看一遍」 | 有 | 无 | **当前缺** |
| 词库切换 | 有（dev） | 字段有、UI 无 | **当前缺** |
| 环境音设置 | **无**（在书房） | 有 | **当前多余 / 错位** |
| 备份导出/导入/清空 | 有 | 有 | 部分对齐（文件名/大小限制/反馈缺失） |
| 独立关于页 | 有 | 无 | **当前缺** |

### 3.3 Galaxy 逐项对照

| 项 | 线上（图鉴 galaxy 视图） | 当前（独立 tab） | 判定 |
| --- | --- | --- | --- |
| 入口 | 图鉴「视图」切换 | 独立 tab | **当前多余 / 错位** |
| 布局 | 3D 螺旋（旋臂+难度半径） | 2D 椭圆簇+黄金角 | 当前简化 |
| 拖动旋转 / 滚轮缩放 / 双指 | 有 | 无 | **当前缺** |
| dwell 悬停词卡 / 两段式点击 | 有 | 无（仅 onTapUp） | **当前缺** |
| flyTo / 搜索定位 | 有 | 无 | **当前缺** |
| 星座点亮（80%）/ 海报 | 有 | 无 | **当前缺** |
| mini 模式 / 会话点亮 | 有 | 无 | **当前缺** |
| HUD 控件（放大/缩小/复位/随机/分享） | 有 | 无 | **当前缺** |
| 话题详情 + 送入学习 | 有（词卡详情） | 有 BottomSheet | 当前可用，形式不同 |

---

## 4. 模块内部架构设计

### 4.1 Me 内部拆分建议

保持 `feature_me` 包边界，把单文件 `me_page.dart` 拆成清晰层次（不新增跨包依赖）：

```
feature_me/lib/src/
├─ controller/
│   ├─ me_stats.dart          // MeStats + 首次正确率/streak/forecast 推导（现 me_controller.dart:11-100）
│   ├─ me_actions.dart        // 设置写回 + 备份事务（现 :103-167）
│   └─ backup_picker.dart     // 宿主端口（现 :169-184，保持接口不变）
├─ ui/
│   ├─ me_page.dart           // 骨架 + ContentWidth + 分区组装
│   ├─ stats_strip.dart       // 5 项统计（去掉 reviews 卡）
│   ├─ heatmap.dart           // 20×7 热力图（纯 UI，输入 days）
│   ├─ forecast_bar.dart      // 7 日柱状 + 今天/明天/空态
│   ├─ settings/
│   │   ├─ study_settings.dart    // 每日新词/考试计划/起点/路线/复习目标
│   │   ├─ appearance_settings.dart // 主题/英文字体/插画风格/开关组
│   │   └─ data_settings.dart     // 导出/导入/清空
│   └─ about_entry.dart       // 跳转独立 About 页
└─ me_controller.dart         // 兼容导出（barrel），避免打断现有 import
```

**状态模型**：`MeActions` 统一走 `store.saveSettings(patch(settings)) → _refresh()`（`me_controller.dart:119-130`），
新增字段仍复用该通道；设置 UI 一律读 `appSettingsProvider`，不持有本地副本，保证即时生效与单一数据源。
`MeStats` 保持「由 Progress 一次性推导」的纯函数特性，新增字段只加推导、不加副作用。

### 4.2 Galaxy 去留与演进建议（推荐方案）

**建议：星图保留，但从独立 tab 迁入图鉴 galaxy 视图；不删除功能。**

理由：
1. 线上明确有星图（lazy chunk 48 KB + 星座面板/海报），是核心激励与视觉资产，删除会丢失差异化。
2. 线上导航只有五项，星图必须与书房共享入口资源；迁入图鉴是唯一与线上对齐的方式。
3. 当前独立 tab 的 `GalaxyRoute` 直接删除会打断 `/galaxy` 深链；建议保留路由但设为**图鉴的视图参数**
   （`atlas?view=galaxy`），旧路由重定向到该参数，避免破坏外部链接。

演进分两步：
- **第一步（结构对齐，P0）**：shell 去掉 `GalaxyRoute`、加入书房路由；`feature_atlas` 增加三视图切换
  （图片/列表/星图），galaxy 视图内嵌现有 `feature_galaxy` 画布（保留 `GalaxyController` 数据源）。
- **第二步（能力补齐，P1/P2）**：按 2.4 状态机补手势；按 2.5 补星座与海报；可选 mini 模式供今日页/会话总结使用。

依赖方向保持 `feature_atlas → feature_galaxy`（星图复用 `showWordDetail` 词卡详情，
当前 `galaxy_page.dart:175` 已调用 `showWordDetail`），不引入反向依赖。

### 4.3 AppSettings / DayStat 模型扩展

在 `packages/core/lib/src/domain/progress.dart:131-149` 的 `AppSettings` 中新增（默认值对齐线上）：

| 字段 | 类型 | 默认值 |
| --- | --- | --- |
| `examDate` | `String?`（ISO `yyyy-MM-dd`） | `null` |
| `targetBand` | `double?` | `null` |
| `planAuto` | `bool` | `false` |
| `route` | `String` | `'sequential'` |
| `wordFont` | `String` | `'sans'` |
| `recall` | `bool` | `true` |
| `illus` | `String` | `'atlas'` |
| `theme` | 扩展 `system/light/dark/aurora/starlight` | 保持 `system` |

已有但缺 UI 的字段：`startLevel`、`dataset`、`splash`、`autoplay`。
`ambience`/`ambienceVolume` 建议**从 Me 移除**，由书房模块承接（跨模块协调项，见第 7 节）。
`theme` 新增两值需 `app_theme.dart` 提供对应配色（当前仅有 `light()`/`dark()`，见 `app_theme.dart:18-20`）。

---

## 5. 交互设计

### 5.1 设置即时生效与失败处理

沿用 `MeActions._update()` 的「写入 → 失效 provider → UI 重读」链路：

1. 用户操作控件 → 立即更新 UI（乐观更新）并调用 `saveSettings`。
2. 持久化成功 → `invalidate(progressStreamProvider / appSettingsProvider / fsrsSchedulerProvider)`（`me_controller.dart:126-130`）。
3. 持久化失败 → **回滚**到旧值，SnackBar 提示「更改暂未保存，请重试保存或导出备份。」（对齐线上）。
4. 「复习目标」改 segmented 为 85/90/95 三档；「每日新词」在 `planAuto && examDate && 未过期` 时置灰并提示
   「自动计划已开启，今天安排 N 个新词。关闭自动计划后可手动调整。」（对齐 `Me-Byv4oynj.js` 的 `f` 分支）。

> **跨模块豁免（由 research-today-learn 提示）**：今日页「再学 5 个新词」CTA 会以
> `{extra:5, planAuto:false, dailyNew:n+5}` **临时内存重建** settings 来绕过自动计划（不改持久化设置）。
> 因此 Me 侧「自动计划开启时禁用手动滑块」只作用于**设置页持久化写入**，不得拦截 Today 的这种临时覆盖，
> 否则两个入口的 CTA 会冲突。实现上保持「持久化设置只读、会话内临时副本可覆盖」的分层即可，无需新增字段。

### 5.2 备份流程

| 流程 | 步骤 |
| --- | --- |
| 导出 | 点击 → `store.exportBackup()` → picker 保存 `word-atlas-backup-<yyyyMMdd-HHmm>.json` → 成功提示 |
| 导入 | 选文件 → 校验大小 ≤ 30 MiB → `_isValidBackup()`（`me_controller.dart:151-166`）→ `importBackup()` → 成功提示「已恢复 N 个词的学习记录」（N = 备份 `cards.length`）→ 失败分别提示「文件超过 30 MiB…」/「备份文件无效」 |
| 清空 | 二次确认（含「建议先导出备份」）→ `reset()` → 提示「学习记录已清空」 |

导入当前已做「先校验再写内存」的防御（`me_controller.dart:150-166`），保持不变；补充计数反馈与大小上限即可。

### 5.3 星图手势状态机（若保留）

按 2.4 一手逻辑定义 Flutter 状态机（`_GalaxyCanvasState` 由 `ConsumerWidget` 改为带手势状态）：

```
状态: idle | dragging | pinching | dwelling
字段: pointers Map<int, Offset>, dragStart, movedDistance, pinchDist, dwellTimer, hoveredStar

onPointerDown: capture, pointers.add, state=dragging, moved=0
onPointerMove:
  if pointers.length>=2: state=pinching; dist*=prevPinch/curPinch
  else if state==dragging: moved+=|dx|+|dy|; yaw-=dx*0.006; pitch=clamp(pitch+dy*0.005,0.12,1.45)
  else if 鼠标: pick(); 启动 120ms dwell → 显示词卡 tip；离开 260ms 隐藏
onPointerUp:
  if moved>8 → 仅结束拖拽，不开卡
  else: pick(鼠标 16 / 触摸 26)
    触摸 && hoveredStar != picked → 首次仅预览、第二次 flyTo+打开
    鼠标 → flyTo → 350ms 后 showWordDetail
onPointerCancel/Leave: 清理 pointers、hover，state=idle
onWheel/键盘: dist*=exp(deltaY*0.0012)，clamp(.35,4.2)；方向键旋转，+/- 缩放
```

物理坐标换算沿用当前 `galaxy_page.dart:238-269` 的归一化方式，但 3D 拾取需由 `engine.toScreen/pick` 等价实现
（可先用 2D 拾取过渡，再随渲染升级为 3D）。
**无障碍**：语义标签对齐线上「词汇星图：N 颗星，已点亮 M 颗。可拖动旋转、滚动缩放，选择星星查看词卡。」

---

## 6. 功能开发任务拆分

| 任务 ID | 描述 | 依赖 | 优先级 | 验收标准 |
| --- | --- | --- | --- | --- |
| ME-01 | 统计条对齐：5 项文案（「首次正确率」）、空态「暂无记录」、移除「总复习次数」卡 | — | P0 | Me 页 stat-strip 与线上 5 项逐一对应；0 作答时显示「暂无记录」 |
| ME-02 | 新增 20×7 热力图（输入 `days`，按 `n/r` 色深，含说明文案） | ME-01 | P0 | 140 格渲染正确；切换日期数据刷新；浅/深主题可读 |
| ME-03 | 考试计划组件：`examDate`/`targetBand`/`planAuto` + 反推公式（`ud`/`iS`，见 §1.5）+ 状态提示与附加文案 | ME-04 | P0 | 公式逐项对齐：`sg` 映射、`reserve=min(7,left)`、`need=ceil((unseen+doneToday)/learnDays)`、`daily=clamp(need,5,60)`；7 种 status 分支与提示文案一致；开启自动计划后手动滑块禁用 |
| ME-04 | 每日新词范围改 1–200，并与自动计划联动 | — | P0 | 边界 1/200 可达；自动计划开启时不可手动修改（仅指持久化设置）；Today「再学 5 个」的临时 settings 覆盖仍生效，不被滑块禁用逻辑拦截 |
| ME-05 | 设置补全：`startLevel`/`route`/`recall`/`splash`/`autoplay`/`dataset`/功能导览「再看一遍」UI | ME-11 | P1 | 每个开关/选择器写回持久化、重启后保留；导览可重置 |
| ME-06 | 主题扩展 `aurora`/`starlight` 两值及配色 | — | P1 | 5 项主题切换即时生效；两新主题有完整明暗配色 |
| ME-07 | 新增 `wordFont`（serif/sans/classic）与 `illus`（新版/经典插画） | ME-11 | P1 | 字体设置影响词卡英文字体；插画风格透传给词卡 |
| ME-08 | 复习目标改 segmented 85/90/95 | — | P1 | 三档写回 `retention`；FSRS 调度随设置刷新 |
| ME-09 | 备份流程对齐：文件名带时间戳、30 MiB 限制、恢复 N 词反馈、保存失败提示 | — | P1 | 按 5.2 四种场景均有正确提示；大文件被拒 |
| ME-10 | 独立关于页（About）及 Me 入口 | — | P1 | 覆盖线上 About 的 6 个区块；可从 Me 进入并返回 |
| ME-11 | Me 内部拆分（4.1 目录结构 + barrel 兼容导出） | — | P1 | `feature_me` 对外 API 不变；现有测试通过 |
| ME-12 | 环境音设置从 Me 迁出（Me 只保留 `sfx` 总开关与音量；UI 由书房 BK-12 阅读设置弹层承接） | BK-04、BK-12 | P2 | Me 不再显示环境音；书房可设置；设置值不丢失 |
| NAV-01 | 导航对齐：shell 移除 `GalaxyRoute`、加入 `ReadRoute`(/read，书房壳，路由契约见 atlas-books.md §6.3)（移动+桌面） | 书房模块 | P0 | 两端均为今日/图鉴/书房/练习/我的；`ReadRoute`/`BooksRoute` deep link 不崩 |
| NAV-02 | 桌面侧栏图标、`Alt/Ctrl/⌘+1–5` 快捷键与折叠提示同步新顺序 | NAV-01 | P1 | 1–5 分别切到五项；折叠态 tooltip 正确 |
| GAL-01 | 星图入口迁入图鉴三视图切换（`grid/list/galaxy` 持久化，默认 grid），旧 `/galaxy` 重定向 | NAV-01、AT-06 | P0 | 图鉴可见图片/列表/星图三视图；切到星图复用现有画布；view 参数与 localStorage 双向同步 |
| GAL-02 | 星图手势状态机（拖拽旋转 / wheel+pinch 缩放 / dwell / 两段式点击） | GAL-01 | P1 | 按 5.3 状态机逐条验收；拖动不误触词卡；触摸两次打开 |
| GAL-03 | HUD 控件（放大/缩小/回到全景/随机已学/分享）与语义标签 | GAL-02 | P2 | 5 个控件可用；语义标签文案对齐线上 |
| GAL-04 | 话题星座面板（80% 点亮阈值）+ 星座海报分享 | GAL-02 | P2 | 点亮判定与线上一致；海报可导出 PNG |
| GAL-05 | mini 星图与会话总结逐一点亮（可选）。接口契约（由 research-today-learn 确认）：今日新学词 id 取 `ActiveSession.newIds` + `graded`，完成判定 `Progress.session.finished != null && index == steps.length`，逐星延迟顺序按 `graded` 首次出现顺序；**无需改学习 controller** | GAL-02、TL-07（音效） | P2 | 今日页/总结可嵌入 mini；点亮节奏 1400ms + k×180ms；点亮动画与音效可关；复用学习会话既有接口 |

**总计 19 项**（P0 6 项、P1 9 项、P2 4 项）。

---

## 7. 待确认问题

1. **星图去留**：本方案建议「保留但并入图鉴视图」。若产品决定完全移除星图，则 GAL-01～GAL-05 全部取消，
   `feature_galaxy` 可归档；请 team-lead 拍板。
2. **导航对齐节奏**：NAV-01 依赖「书房（read）」页面实现。该模块由 research-atlas-books /
   research-practice-reading 并行调研；需确认书房路由 `read` 的落地任务 ID 与接口，避免 shell 引用空路由。
3. **环境音归属**：线上环境音在书房而非 Me。ME-12 需要书房模块同意承接 `ambience` 设置 UI，
   否则暂时保留在 Me 会造成与线上永久不一致。
4. **主题新值**：`aurora`/`starlight` 需要设计配色（含 `AppColors` 扩展）；若无设计资源，可先只加枚举值、
   复用 dark 配色，标记为技术债。
5. **插画风格 `illus`**：线上 `atlas`/`classic` 两套画风资源是否已在 Flutter 侧齐备？若无，ME-07 只能做设置项、
   词卡侧效果待补。
6. ~~**考试计划算法**：公式无法从 minified chunk 精确还原，需产品给公式或近似实现。~~
   **已解决**：research-today-learn 从主 bundle 恢复 `ud`/`iS`/`X3` 全码并经本人复核 `index.js`，
   公式已写入 §1.5，ME-03 验收标准同步更新；无需产品补充。
7. **备份兼容**：线上备份文件名与 30 MiB 限制已确认，但其 JSON schema 是否与当前 `Progress/AppSettings.fromJson`
   完全兼容尚未验证；ME-09 应先做一次真实文件互导验证。
8. **mini 星图组件复用**：总结页 mini 星图是否与今日页共用同一 `feature_galaxy` 渲染组件；`ignite` 语音
   `voice-galaxy-hello.mp3` / `voice-galaxy-lit.mp3` 是否纳入 TL-07 统一音效体系（research-today-learn §7 第 9 条）。
9. **dailyNew 范围联动**：TL-28 settings 扩展的滑块范围需同步改为 1–200，与 ME-04 / 考试计划保持一致
   （research-today-learn §7 第 10 条）。

---

### 附：证据索引

| 结论 | 证据位置 |
| --- | --- |
| 五项导航、无星图 tab | `index-DcKz1XwR.js` → `const zy=[...]` |
| 图鉴三视图与 `word-atlas:view` | `Atlas-C1f_W_SD.js` 的 `P()` 函数：`grid`/`list`/`galaxy`（默认 `grid`），意图 `图片视图/列表视图/星图视图` |
| Me 统计项 | `Me-Byv4oynj.js` → `section.stat-strip` 片段 |
| Me 设置全集 | `Me-Byv4oynj.js` → `section.panel.settings` 片段 |
| 考试计划提示四分支 | `Me-Byv4oynj.js` → `function se(){...}` |
| 备份/导入/清空文案 | `Me-Byv4oynj.js` 字面量表 |
| 星图懒加载双模式 | `LazyGalaxy-D8vJ1huN.js` 全文 |
| 星图交互状态机 | `reference/word-atlas/src/galaxy/Galaxy.tsx:170-270`；线上 `Galaxy-CUEsijSP.js` 同源 |
| WebGL/2D fallback 与拾取 | `reference/word-atlas/src/galaxy/engine.ts:200,209,373` |
| 星座 80% 点亮与海报 | `Galaxy-CUEsijSP.js` → `section.cpanel` / `Fe()` 海报函数 |
| About 页内容 | `About-DISNSVtr.js` 字面量表 |
| 首次作答口径 | `reference/word-atlas/src/store/store.ts:24-25`；`session.ts:130`；当前 `learn_controller.dart:412` |
