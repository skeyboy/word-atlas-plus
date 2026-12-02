# Practice（练习）+ Reading（阅读）线上调研与模块设计

> 调研日期：2026-12-01
> 调研对象：线上 React SPA `https://0xlei.tech/words/`
> 证据来源：异步 JS chunk（WebFetch 抓取后按 UTF-8→Latin-1 mojibake 还原）+ 本仓库 Flutter 源码（只读）
> 适用范围：Practice 差距对齐；**Reading 为线上独有、Flutter 当前完全缺失的新模块，是本文重点**。

---

## 0. 调研方法与证据清单

| 线上 chunk | 内容 | 本文用途 |
|---|---|---|
| `Practice-DM6qrVNA.js` | Practice 页、三模式配置、逐词判定算法、指标公式 | §1 |
| `reading-IRo1RKUe.js` | Reading 数据校验 / fetch hooks / 推荐排序 / 阅读分钟估算 | §2.2、§2.3、§4.7 |
| `ReadingPage-Dbk9T1_b.js` | 页面 UI、工具栏、查词弹层、判断题、列表 | §2.4–§2.11 |
| `drillStore-Cc0qsnp2.js` | extras 数据源、token 解析、答题记录写入 | §2.3、§2.9 |
| `Difficulty-B4tAGqNd.js` | CEFR 中文标签 | §2.4、§2.11 |
| `index-DcKz1XwR.js` | 状态容器、`progress.typing` / `drills` | §1.8、§2.9 |
| `type-BD8Bf6iO.js` | 图标导出 | §1.1 |

**编码坑说明**：WebFetch 返回的中文为 UTF-8 字节被按 Latin-1 解读的 mojibake（如 `ä¹¦æˆ¿` = `书房`），本文所有中文文案均已还原为可读中文；关键处保留原始 JS 字面量以便复核。

---

## 1. 线上 Practice 调研

### 1.1 三种模式

源码常量 `ls`（`Practice-DM6qrVNA.js`）：

```js
const ls = [
  ["word",      "单词打字", "看图写出单词",       Be],  // Be = Type 图标
  ["sentence",  "例句打字", "照着例句练习拼写",   Te],
  ["dictation", "听写",     "只听声音，写下整句", Ce],  // Ce = Headphones 图标
];
```

| mode | 中文 | 副标题 | 输入源 / 目标 |
|---|---|---|---|
| `word` | 单词打字 | 看图写出单词 | 看图 + 音标 + 中文，目标 = 单词本身 |
| `sentence` | 例句打字 | 照着例句练习拼写 | 展示英文例句，目标 = 该例句原文 |
| `dictation` | 听写 | 只听声音，写下整句 | 只播放录音（`blind:true` 时隐藏文本），目标 = 例句 |

**页面头部**（完整还原）：eyebrow `练习`；大标题随模式切换——听写为 `先听清，再写对。`，单词/例句为 `让手，也记住它们。`；副标题 `练习成绩单独记录，不计入单词复习进度。`（**与 Reading 的"不计入复习进度"语义一致，但落在 `progress.typing`**）。

模式区：`模式` 面板，`role="group" aria-label="练习模式"`，每张卡片 `aria-label="${模式名}：${副标题}"`，选中态 `aria-pressed`。侧栏统计：`最高听写正确率`（`% 正确率`）、`最佳速度`（`词/分钟`）、`完成轮次`；脚注随模式切换——听写为 `听写正确率按写对的词占原句词数计算。忽略大小写和标点；支持已收录的英美拼写变体。`，其他为 `速度按每 5 个正确字符折算 1 词。`

### 1.2 选词范围（4 种）

源码常量 `os`：

```js
const os = [
  ["recent",   "最近学过"],
  ["mistakes", "错词本"],
  ["saved",    "收藏"],
  ["path",     "学习路线"],
];
```

- `recent`：`progress.cards` 按 `last` 降序的 id 列表。
- `mistakes`：`progress.mistakes`。
- `saved`：`progress.bookmarks`。
- `path`：`atlas.words` 中 `cefr >= settings.startLevel` 的前 400 个 id。
- 默认值：有学习记录时为 `recent`，否则为 `path`。
- 所有 id 均过滤 `atlas.byId.has(id)`（词条存在）。

### 1.3 听写句集与偏好

源码常量 `ye` 与本地存储：

```js
const ye = [
  ["daily", "日常例句", "生活语境的例句，使用英音。"],
  ["ielts", "雅思例句", "备考语境的例句，使用美音。"],
  ["mix",   "混合",     "交替练习日常例句和雅思例句。"],
];
const DEFAULT_PREFS = { set: "daily", blind: true, slow: false };
const LS_DICTATION = "word-atlas.dictation.v1";
const LS_MODE = "word-atlas.practice-mode";
```

- `blind`：听写时是否遮挡原文（默认 true）；开关文案 `只听不看`，说明 `作答前隐藏中文提示和词数` / `作答前显示中文提示和词数`。
- `slow`：`慢速播放 · 0.75 倍`，说明 `默认以慢速播放，可随时切换`。
- `set=daily`：用 `ex[0]` + 英音；`set=ielts`：用 `ex2` + 美音；`set=mix`：奇偶交替。
- 听写抽题要求候选词必须有 `ex2` 音频；`ielts` 抽 10 题、`mix` 抽 5 题雅思例句 + 5 题日常例句交替。
- 例句类型提示：`这组词里只有 ${I.length} 句雅思录音，其余${"用设备朗读"|"用日常例句"}。`、`这组词暂时没有雅思录音，会用设备朗读。`、`本组暂无雅思录音，将使用日常例句。`
- 启动按钮：听写 `开始听写`，其他 `开始练习`；加载中 `正在加载例句……`。

### 1.4 文本规范化（逐字符判定的前置）

```js
// 中文标点 → 英文标点，NFKC，弯引号/各种连字符归一，空白压成单空格
const J = s => s
  .replace(/[。，、？！：；（）]/g, c => MAP[c])
  .normalize("NFKC")
  .replace(/[’‘]/g, "'").replace(/[“”]/g, '"')
  .replace(/[‐‑–—]/g, "-").replace(/\s/g, " ");
const ce = (a, b) => J(a).toLowerCase() === J(b).toLowerCase();
```

### 1.5 逐词判定算法（线上核心，当前 Flutter 明显不足）

线上并非"逐字符按位比较"，而是**词级对齐 + 词内近似**，且内置英美拼写归一映射表（colour/color、organise/organize、centre/center 等数百条）：

```js
// le(s)：按正则 [\\p{L}\\p{N}]+ ... 切词，保留 start/end/key
// Y(s)：小写 + 去连字符 + 英美拼写归一化
// is(target, typed) 用编辑距离 DP 做对齐，回溯生成 ops：
//   ok      —— 正确（variant: true 表示英美变体）
//   wrong   —— 错词（near: true 表示编辑距离很近的拼写错误）
//   extra   —— 多打的词
//   missed  —— 漏打的词
// 返回 { ops, correct, total, score: correct/total }
// as(ops)：最长连续正确 run（best/run），用于连击反馈
```

- `near` 判定：编辑距离 > 0 且 ≤（长词 ≥7 字符 ? 2 : 1）。
- `rs` 相似判定：编辑距离 ≤ max(1, floor(长词长度 × 0.45))。
- DP 里还有"两词合并成一词"的特殊转移（代价 0.9），用于容忍漏空格。
- 判分：`score = correct / total`（total = 目标词数）。
- 听写逐句反馈文案（一手还原，函数 `xs`）：
  - `score === 1` 且含 `extra` → `原句的词都写对了，还有多写的内容。`
  - `score === 1` 且无 `extra` → `词语全部写对了。`
  - 全为拼写近似错词 → `有 ${n} 处拼写需要修改。`
  - `score ≥ 0.8` 且有漏词 → `漏写了 ${r} 个词。`；否则 `看看标出的词，再听一次。`
  - `score ≥ 0.5` → `还有一些词需要核对，可以慢速再听一次。`
  - 否则 → `可以慢速再听一次，对照原句核对。`
- 听写逐词标注：漏写 / 写错（上方是原词）/ 多写 / 变体 `（另一种拼写，算对）`；明细行 `漏写：` / `应为：` / `你写的：` / `多写：`；脚注 `支持常见的英美拼写变体`。
- 错误提示（音频）：`这个句子暂时没有录音`（info）；`播放失败，请检查静音开关或稍后再试`（warn）。

### 1.6 WPM / 准确率公式

```js
function de(s, n, r, t) {           // s=正确字符/词, n=总量, r=计时字符, t=毫秒
  const clamp = x => Number.isFinite(x) ? Math.max(0, x) : 0;
  const total = clamp(n), correct = Math.min(clamp(s), total);
  return {
    accuracy: total ? Math.round(correct / total * 100) : 100,
    wpm: t >= 1000 ? Math.round(r / 5 / (t / 60000)) : 0,
  };
}
```

- 准确率：下限 0、上限 100%，总量为 0 时记为 **100%**。
- WPM：`字符数 / 5 / 分钟`，且**用时 < 1 秒时不计 WPM（显示 0）**。
- `ss` / `ts`：简单按位正确数 / 去头尾后的中间段正确数，用于局部展示。
- **打字模式**用 `de(correctChars, typedChars, acceptedChars, ms)`：`accuracy = min(correct, typed)/typed`，按字符。
- **听写模式**用 `is()` 的词级 `score` 平均为 accuracy，WPM 用 `min(400, de(accepted,accepted,accepted,totalMs).wpm)`（**上限 400 词/分钟**）。
- 打字页实时流程：每次按键 `sfx:"key"`，提交正确 `sfx:"correct"`；`J(trimEnd())` 与目标相等时**自动进入下一项**，间隔 260ms。
- 打字页文案：eyebrow `本轮完成`，大标题 `${wpm} 词/分钟`，`输入正确率 X% · 完成 N 项`，脚注 `速度按每 5 个正确字符折算 1 词。`；按钮 `返回练习` / `再练一轮`（加载中 `正在加载练习……`）；输入框提示 `在这里输入`，说明 `直接开始输入，全部正确后自动进入下一项。 第 N 项`。
- 听写页文案：`本轮进度`、`已播放 N 次`、`点击播放句子`、`正在播放……`；按钮 `播放句子` / `再听一遍` / `停止播放` / `看中文提示` / `收起提示`；输入区 `只听不看：写下你听到的整句话。`、`写下你听到的句子`、`输入听到的句子`、`共 N 个词`；`看答案`、`检查答案 Enter`；快捷键提示 `空格 输入框为空时播放`、`⌘/Ctrl+Enter 随时重播`、`⌘/Ctrl+Shift+S 切换慢速`；逐项 `下一句` / `看本轮总结`。
- 听写完成页：`听写完成 N 句，其中 M 句词语全部正确`、`最长连对 N 个词`、`作答前平均播放 N 遍`、`全对句子`、`本轮句子 · 再听一遍`、`停止播放第 N 句`、`再听一遍第 N 句`；全对时 `本轮句子全部答对。下次可练雅思例句，或关闭慢速。`
- 音频异常：`发音未能播放，请点击播放发音重试。`、`例句未能播放，请点击播放例句重试。`、`录音未能播放，改用设备朗读。`

### 1.7 抽题与启动逻辑

- 每轮 **10 题**（Flutter 当前为 5 题）；选词范围说明 `随机选择 10 个词，优先使用已有雅思录音。` / `从学习路线前 400 个词中随机选 10 个。` / `可练 ${M.length} 个词，每轮最多 10 个。`
- 随机种子 `Oe(String(Date.now()))`；`se(pool, seed)` 洗牌。
- 用 `request id` 防竞态：`o.current.id++` 使过期异步结果作废。
- 无可用内容：`没有可用的练习内容，请换个选词范围。` / `这里还没有词。先学新词，或换个选词范围。`
- 加载异常：`练习未能加载，请重试。`；打字中 `这组暂时没有可用的练习，请返回后重新选择。`

### 1.8 记录语义

- Practice 记录写入 `progress.typing`，**保留最近 500 条**（`.slice(-500)`）；Flutter 当前保留 50 条，需对齐。
- 写入时机：打字模式全部题完成（`de` 计算最终 wpm/accuracy）；听写模式逐句完成后一次性写入（`mode:"dictation"`，accuracy 为词级 score 平均）。
- 写入字段：`{ at: Date.now(), mode, items, wpm, accuracy }`，与 Flutter `TypingRound(at, mode, items, wpm, accuracy)` 一致。
- 听写完成触发 `sfx:"complete"`；UI 读取 `n.typing.filter(a => a.mode === t)` 展示该模式的最佳 WPM / 最佳准确率（`reduce(max)`）。
- ** Practice 也明确"不计入单词复习进度"**：页面副标题 `练习成绩单独记录，不计入单词复习进度。`；写入仅落 `typing`，不写 `cards`/FSRS。与 Reading 的 `drills` 是两条独立记录线。
- 雅思专项入口（Practice 页下方）：`同义替换`（在题目和原文中，找出意思相近的表达。）、`易混词辨析`（对照词义和例句，练习区分容易混淆的词。），状态文案如 `已通关 N / M 关`、`小测已通过 N 组，共 M 组`。此项属其他专项模块，本任务建议只保留入口位置，不纳入本次开发范围。

---

## 2. 线上 Reading 调研（重点）

### 2.1 页面骨架与路由

- 页面标题：`书房`（`<h1>`）。
- 双 Tab：`books` / `short`（`BooksReadingTabs`）。books 显示 `BooksShelf`；short 显示"词光短文"。
- 路由：`{ page: "read", id: <articleId> }`。无 id 时自动选一篇：`pickNext(items, learned, reads, order)` 并 `replace` 导航。
- 加载态：骨架屏，`aria-label="正在加载短文……"`。
- 错误 / 空态文案：

| 场景 | 标题 | 正文 | 操作 |
|---|---|---|---|
| 列表加载失败 | 短文暂时没能打开 | 请重试，或返回今日。 | 重试 / 返回今日 |
| 列表为空 | 短文还在路上 | 暂时没有可读短文，可以先学新词。 | 返回今日 |
| 详情加载失败 | 未找到这篇短文 | 短文未能加载，请重试。/ 请选择其他短文。 | 重试（有 id 时） |

### 2.2 数据结构（一手还原）

索引 `readings/index.json` 中每篇（校验函数 `m`）：

```ts
{ id: string, title: string, titleZh: string,
  topic: string, cefr: number, ids: string[] }   // ids = 重点词 id 列表
```

详情 `readings/<id>.json`（校验函数 `d`）：

```ts
{ id: string, title: string, titleZh: string, topic: string,
  cefr: number, ids: string[],
  paras: string[],   // 英文段落；每段可含 [[词id|显示文本]] 标记
  zh: string[],      // 与 paras 等长的中文翻译
  q: Array<{ s: string, a: "T"|"F"|"NG", why: string }> }
```

- `paras` 段落内重点词用 `[[id|word]]` 标记；`parseTokens`（`w` 函数）把它拆成 `{id, t}`（可点击重点词）与 `{t}`（普通文本）序列。
- `zh[i]` 与 `paras[i]` 一一对应，用于中英对照。
- `q[].s` 英文题干，`q[].a` 答案，`q[].why` 解析。
- 校验失败提示：`这篇短文还没有准备好` / `这篇短文还没有准备好，请稍后重试。`（curl 原文已复核）
- 网络错误：`内容加载失败（<status>）`、`加载失败`。

### 2.3 数据源与加载

```js
BASE = "/words/atlas/extras";
fetchCached(file, validator)  // Map 缓存 + 失败时清缓存，支持 retry
indexUrl  = BASE + "/readings/index.json"
detailUrl = BASE + "/readings/" + encodeURIComponent(id) + ".json"
```

- `useReadingIndex()` → `{ res, items, retry }`，`items` 经 `m()` 过滤。
- `useReadingArticle(id)` → `{ res, retry }`，`res.state ∈ loading|ok|error`。
- `useReadingState()` → `{ atlas, learned, reads, order }`：
  - `learned = new Set(Object.keys(progress.cards))`（**只有 cards 里有记录才算已学**）；
  - `reads = pickByPrefix(progress.drills, "read:")`；
  - `order = id => atlas.byId.get(id)?.order`。

#### 2.3.1 数据可得性结论（已实测验证）

**错误路径（勿用）**：`https://0xlei.tech/words/reading/index.json` 实测返回 **404** 页面——短文数据不在 `/words/reading/` 下。（Books 的 `index.json` 是公开可得的，与 reading 不同路径。）

**真实接口（team-lead 实测公开可得）**：

| 用途 | URL | 返回 |
|---|---|---|
| 短文列表 | `https://0xlei.tech/words/atlas/extras/readings/index.json` | `{"v":1, "items": [...]}` |
| 单篇详情 | `https://0xlei.tech/words/atlas/extras/readings/<id>.json` | 完整 detail（见 §2.2） |
| 同目录 extras | `paraphrase.json`、`confusables.json` | 雅思专项数据（非本次范围） |

- `items` 实测可见 `r0001` ~ `r0270`，即 **270+ 篇**（WebFetch 返回被截断，实际总数以接口为准）。
- 条目字段：`id`（如 `r0001`）、`ids`（10 个词 id）、`title`（英文标题）、`titleZh`、`topic`（如 `daily`）、`cefr`（整数，0 起）。
- **结论**：Reading 数据接口已确认可用、schema 已确认完整，**无需推断或标注"待确认"**；Flutter 可直接按 §4.3 的 `ReadingSource` 端口对接，或使用同结构 JSON 打包离线。仍待业务确认的是版权/复用授权与离线缓存规模（见 §7）。

### 2.4 文章头部

- eyebrow：`词光短文` + `第 N 篇`（N = 按推荐排序后的序号）。
- 标题：`title`（`lang=en`），副标题 `titleZh`。
- chips：话题（来自 `atlas.topics[topic]`）、CEFR（`Difficulty`：`入门/基础/进阶/中高级/高级/熟练` + code）、`约 N 分钟`、`已练习`（`reads[id].n > 0` 时，带勾选图标）。
- 阅读分钟估算：`max(1, round(去掉 [[id|word]] 标记后的英文词数 / 150))`。
- 重点词区：`重点词 · 已学 X 个，共 M 个`；每词一个 chip（已学=勾选图标+高亮，未学=空心圆），点击打开查词弹层；`aria-haspopup="dialog"` / `aria-expanded`。

### 2.5 工具栏

- `role="toolbar" aria-label="阅读设置"`。
- 中英对照开关：`中英对照`，带 `read-switch` 视觉开关，`aria-pressed`。
- 字号组：`role="group" aria-label="字号"`，按钮 `字⁻`（缩小）/ `字⁺`（放大），中间 `${percent}%`，`aria-live="polite"`。
- 字号档位：`[0.9, 1, 1.1, 1.22, 1.36]`；通过 CSS 变量 `--rs` 作用于正文。
- 持久化：`localStorage["word-atlas:read-size"]`（默认 1）、`localStorage["word-atlas:read-bilingual"]`（0/1，默认 0）。
- 中文翻译容器：`aria-hidden={!bilingual}`（关闭对照时对辅助技术隐藏）。

### 2.6 正文渲染与图例

- 逐段渲染 `paras`；每个 token：
  - 重点词 → `<button class="rw [is-lit] [is-open]">`，已学 `is-lit`（**金色实线**），未学**虚线**，`aria-label="${word}，${zh}"`。
  - 普通文本 → `<span>`。
- 图例原文：`金色实线 是你学过的词，虚线 是还没学的。点一下看释义。`
- 对照译文：同一段下方 `read-zh` 容器。

### 2.7 查词弹层（`read-pop`）

- `createPortal` 到 `document.body`，`role="dialog"`，`tabIndex=-1`，`aria-label="${word} 的释义"`。
- 内容：词条缩略图 → 单词（`lang=en`）→ `/ipa/` + 发音按钮（`Audio`，使用 `settings.accent`）→ 中文释义 → 状态 `已学` / `未学` → `查看词卡 →` 按钮（关闭弹层并跳词条页） → `关闭` 按钮（带 X 图标）。
- 定位：基于触发元素 `getBoundingClientRect()` 计算，空间不足时上下翻转（`is-up`），水平夹在视口内，箭头 `ax` 对齐触发点。
- 交互：外部 `pointerdown` 关闭、`Escape` 关闭并把焦点还给触发元素、`focusin` 外部关闭、`scroll`/`resize` 重新定位。
- 设计含义：**正文查词是"轻量预览 + 跳转词卡"两段式**，不是直接打开完整词卡。

### 2.8 T/F/NG 判断题

选项常量（一手还原）：

```js
const OPTIONS = [
  { a: "T",  en: "TRUE",      zh: "正确",   explanation: "与原文信息一致" },
  { a: "F",  en: "FALSE",     zh: "错误",   explanation: "与原文信息矛盾" },
  { a: "NG", en: "NOT GIVEN", zh: "未提及", explanation: "原文信息不足，无法判断" },
];
```

- 区块标题：eyebrow `判断题 · N 道`，`<h2>` `检查理解`。
- 说明区（`aria-label="判断题作答说明"`）：`dt` 显示 `TRUE 正确` 等，`dd` 显示 `explanation`。
- 题目过滤：`s` 非空字符串 + `why` 字符串 + `a ∈ {T,F,NG}`；无效题被静默丢弃（结果计数以有效题为准）。
- 每题：序号 + 英文题干（`lang=en`）+ 三个选项按钮（`role="group" aria-label="第 N 题"`）。
- **单选即锁定**：`if (!answers[i])` 才写入；已作答后所有选项 `disabled`。
- 选项反馈：
  - 正确答案按钮 `is-right`，`small` 文案：答对时 `答对了`；答错时 `正确答案`。
  - 用户误选按钮 `is-wrong`，`small` 文案：`你的选择`。
  - 其余选项变暗 `is-dim`。
  - `aria-pressed` 标记用户选择。
- 解析条（`role="status"`）：答对 `答对了。<why>`；答错 `正确答案：<中文>（<英文>）<why>`。
- 音效：答对 `correct`、答错 `wrong`，全对 `complete`（受 `settings.sfx` 控制）。

### 2.9 答题记录语义（关键）

```js
// 全部有效题作答完成时，只记录一次：
record("read", article.id, allCorrect);
// record 实现（drillStore）：
progress.drills["read:" + article.id] = {
  n:   old.n + 1,           // 累计练习次数
  c:   old.c + (correct?1:0), // 累计全对次数
  last: Date.now(),
};
```

- **记录落在 `progress.drills`，不落在 `progress.cards`，也不触发 FSRS 复习**。
- 结果区固定文案：`阅读练习已记录，不计入单词复习进度。`
- 结果分数：`N / 总题数`。
- 结果标题：
  - 全对 → `本轮全部答对。`，正文 `继续下一篇，或重读这篇短文。`
  - ≥ 半数 → `本轮多数题答对。`
  - < 半数 → `再读一遍，核对标出的答案。`，正文 `对照原文，看看是信息矛盾，还是没有提及。`
- `重新练习` 按钮：清空答案、轮次 +1（重挂载题目组件并滚动到结果区）。
- 结果区在作答完成后 420ms `scrollIntoView({behavior: reduced-motion ? "auto" : "smooth", block: "center"})`。

### 2.10 下一篇推荐

-  eyebrow `下一篇`，显示标题、中文标题、CEFR chip、`用到你学过的 X / M 个词`，点击跳转。
- 推荐算法（`pickNext`）：
  1. 排除当前文章；
  2. 优先未练习（`reads[id].n` 为假）的文章；
  3. 按 `已学词数 desc → reads 命中数 desc → 最小 order asc → 原索引 asc` 排序取第一；
  4. 若全部已练过，则按 `last` 升序（最久未练优先）取第一。
- 自动选首篇（`pickBest`）用同一排序，不排除当前。

### 2.11 短文列表

- eyebrow `短文列表`，标题 `N 篇 · 已练习 M`（`small`）。
- 筛选：仅当 CEFR 种类 > 1 时显示 `按难度筛选` 分段控件，按钮 `全部` + 各 CEFR（Difficulty 标签）。
- 排序：与推荐同构（按 learned/reads/order）。
- 每页 **12 篇**，分页按钮 `再看 N 篇`（`N = min(12, remaining)`）。
- 每项：`title` / `titleZh` / CEFR chip / 已学进度条 `已学 X / M 个词` / `正在读`（当前）/ `已练习`（勾选图标）或 `未练习`。
- 点击项跳转 `{page:"read", id}`；当前项 `aria-current="page"`。

---

## 3. 当前实现对照表

| 功能点 | 线上 | 当前 Flutter | 判定 |
|---|---|---|---|
| Practice 三模式命名 | word/sentence/dictation | 同（enum `PracticeMode`） | 当前有 |
| Practice 每轮题数 | 10 | 5（`kPracticeQuestions = 5`） | 当前差异 |
| Practice 选词范围 | 最近学过/错词本/收藏/学习路线 | 无，固定随机洗牌全词库 | 当前缺 |
| Practice 句集与口音 | 日常/雅思/混合，英音/美音 | 无 | 当前缺 |
| Practice 听写偏好 | blind/slow/快捷键 | 无 | 当前缺 |
| Practice 判定算法 | 词级对齐 + 英美拼写归一 + near/variant + 连击 | 字符按位比较（`correctCharsOf`），无归一 | 当前缺（核心差距） |
| Practice WPM 阈值 | 用时 < 1s 记 0；听写 WPM 上限 400 | 无阈值、无上限 | 当前差异 |
| Practice 准确率空值 | 100% | 0 | 当前差异 |
| Practice 准确率口径 | 打字按字符 / 听写按词级 score 平均 | 统一按字符 | 当前差异 |
| Practice 逐词可视反馈 | ok/wrong/extra/missed 着色 + 6 档听写反馈文案 | 无逐词着色 | 当前缺 |
| Practice "不计入复习进度"文案 | 页面副标题明确声明 | 无 | 当前缺 |
| Practice 记录 | `progress.typing`（保留 500 条） | `progress.typing`（保留 50 条） | 当前有（容量差异） |
| 雅思专项入口 | 同义替换/易混词辨析 | 无 | 当前缺（建议不纳入本次） |
| **Reading 模块** | 书房双 Tab + 短文 + 判断题 | **完全不存在** | **当前缺（重点）** |
| Reading 短文数据 | index/detail JSON + 校验 | 无 | 当前缺 |
| Reading 重点词标注 | `[[id\|word]]` token + 已学/未学样式 | 无 | 当前缺 |
| Reading 查词弹层 | 词卡预览 + 发音 + 查看词卡 | 无（`showWordDetail` 仅完整词卡，无正文弹层） | 当前缺 |
| Reading 中英对照/字号 | 开关 + 5 档字号 + 持久化 | 无 | 当前缺 |
| Reading T/F/NG | 单选锁定 + 解析 + 结果 + 重练 | 无 | 当前缺 |
| Reading 记录语义 | `drills["read:<id>"]`，不计入复习 | 无 `drills` 字段 | 当前缺 |
| Reading 下一篇推荐 | 未读优先 + 已学词数排序 | 无 | 当前缺 |
| Reading 列表 | 难度筛选 + 12 篇分页 | 无 | 当前缺 |

> 当前无"多余"功能：Flutter 侧的 Practice 是线上 Practice 的简化子集，可增量对齐。

---

## 4. Reading 模块内部架构设计（重点）

### 4.1 包结构与依赖

建议新增独立 feature 包，遵循现有 `feature_*` 分层：

```
packages/feature_reading/
  pubspec.yaml                       # 依赖 core / localization / ui_kit / network
  lib/feature_reading.dart           # 导出 controller / page
  lib/src/
    domain/
      reading.dart                   # freezed：ReadingMeta / ReadingDetail / ReadingQuiz / ReadingResult
      reading_tokens.dart            # [[id|text]] 解析 → List<ReadingToken>
    reading_controller.dart          # @riverpod controller：列表 / 详情 / 答题
    reading_page.dart                # 入口：Tab（books 占位 / short 列表 / 详情）
    reading_article_view.dart        # 头部 + 正文 + 工具栏 + 图例
    reading_lookup_sheet.dart        # 查词弹层（平台自适应）
    reading_quiz_view.dart           # T/F/NG 答题 + 结果
    reading_library_view.dart        # 列表 / 筛选 / 分页
```

依赖方向：`feature_reading → core（domain + ports）→ network/storage（实现）`；`ui_kit` 提供 `AudioBar` / `StatCard` / `ContentWidth`；复用 `feature_atlas` 的 `showWordDetail`（词卡跳转）。**不依赖 `feature_learn`**，避免复习进度耦合。

宿主接入：在 `apps/mobile/lib/src/routes.dart` 与 `apps/desktop/lib/src/routes.dart` 增加 `ReadingRoute`，shell 导航增加"书房"入口；线上 URL `page=read&id=...` 对应 Flutter `ReadingRoute(id?)`。

### 4.2 数据模型（freezed 设计）

```dart
// packages/feature_reading/lib/src/domain/reading.dart
enum QuizAnswer { t, f, ng }

@freezed
abstract class ReadingQuiz with _$ReadingQuiz {
  const factory ReadingQuiz({
    @JsonKey(name: 's') required String statement,   // q.s 英文题干
    @JsonKey(name: 'a') required QuizAnswer answer,  // q.a ("T"/"F"/"NG")
    required String why,                             // q.why 解析
  }) = _ReadingQuiz;
  factory ReadingQuiz.fromJson(Map<String, dynamic> json) => _$ReadingQuizFromJson(json);
}
// 注：answer 的 "T"/"F"/"NG" → enum 转换用 @JsonValue(1/'T') 或自定义 JsonConverter。

@freezed
abstract class ReadingMeta with _$ReadingMeta {          // index.json 条目
  const factory ReadingMeta({
    required String id,
    required String title,
    required String titleZh,
    required String topic,
    required int cefr,
    required List<String> ids,                            // 重点词 id
  }) = _ReadingMeta;
  factory ReadingMeta.fromJson(Map<String, dynamic> json) => _$ReadingMetaFromJson(json);
}

@freezed
abstract class ReadingDetail with _$ReadingDetail {      // detail.json
  const factory ReadingDetail({
    required String id,
    required String title,
    required String titleZh,
    required String topic,
    required int cefr,
    required List<String> ids,
    required List<String> paras,
    required List<String> zh,
    @JsonKey(name: 'q') required List<ReadingQuiz> quizzes,
  }) = _ReadingDetail;
  factory ReadingDetail.fromJson(Map<String, dynamic> json) => _$ReadingDetailFromJson(json);
}

/// 段落 token：解析 [[id|text]] 得到，不持久化。
@freezed
abstract class ReadingToken with _$ReadingToken {
  const factory ReadingToken.text(String text) = ReadingTextToken;
  const factory ReadingToken.word({required String id, required String text}) = ReadingWordToken;
}

/// 答题结果：只用于本地 UI 与记录，不写入 cards。
@freezed
abstract class ReadingResult with _$ReadingResult {
  const factory ReadingResult({
    required String articleId,
    required int correct,
    required int total,
    required bool allCorrect,
    required int at,
  }) = _ReadingResult;
  factory ReadingResult.fromJson(Map<String, dynamic> json) => _$ReadingResultFromJson(json);
}
```

> 解析函数 `parseTokens(String para)` 需与线上一致：正则 `\[\[([^|\]]+)\|([^\]]+)\]\]`，非 token 段保留纯文本；`ids` 不在 token 中的词仍可按重点词 chip 展示（线上行为）。

### 4.3 数据源端口（core 新增）

```dart
// packages/core/lib/src/ports.dart 追加
abstract interface class ReadingSource {
  Future<List<ReadingMeta>> loadReadingIndex();
  Future<ReadingDetail> loadReading(String id);
}
```

- 网络实现位于 `packages/network`：base url `/words/atlas/extras/readings/`（与线上一致）；使用现有 HTTP 客户端 + JSON 解析。
- 带内存缓存 + 失败清缓存，支持 retry；校验失败抛自定义 `ReadingNotReadyException`，映射文案 `这篇短文还没有准备好，请稍后重试。`
- `packages/storage` 负责 `Progress.drills` 的持久化（见 4.5）。

### 4.4 Controller / State

```dart
class ReadingState {
  final AsyncValue<List<ReadingMeta>> index;
  final AsyncValue<ReadingDetail>? detail;
  final String? currentId;
  final int? filterCefr;          // null = 全部
  final int visibleCount;         // 12 + 12n
  final int fontSizeIndex;        // 0..4 → [0.9,1,1.1,1.22,1.36]
  final bool bilingual;
  final Map<int, QuizAnswer> answers;   // 已锁定的选择
  final int round;                      // 重新练习计数
  final ReadingResult? result;
}
```

`@riverpod ReadingController`：
- `build()`：读 index；无 `currentId` 时用 `pickNext()` 自动导航（replace 语义）。
- `openArticle(String id)` / `setFilter(int?)` / `loadMore()` / `setFontSize(int)` / `toggleBilingual()`。
- `answer(int index, QuizAnswer a)`：`if (answers.containsKey(index)) return;` 锁定；全答完时构造 `ReadingResult` 并写 `drills`。
- `retryQuiz()`：`answers = {}`、`round++`、`result = null`。
- `lookup` 状态（词条 id + 触发锚点）留在页面层（见 5.2），不进 controller。

### 4.5 与 atlas / learn / progress 的接口

- **atlas**：`AtlasSource.loadIndex()` 获取 `cefr: List<String>`、`topics: List<List<String>>` 显示 chip；`WordRef` / `loadChunk` 提供重点词的 `word/zh/ipa/m` 用于查词弹层（复用 `feature_atlas` 的 `showWordDetail(id)` 跳完整词卡）。
- **learn**：**不调用**。Reading 不产生 FSRS 评分，不把重点词标记为已学。
- **progress**：在 `Progress` 增加字段（保持 freezed 向后兼容默认值）：

```dart
// packages/core/lib/src/domain/progress.dart
@freezed
abstract class DrillRecord with _$DrillRecord {
  const factory DrillRecord({
    @Default(0) int n,          // 累计练习次数
    @Default(0) int c,          // 累计全对次数
    @Default(0) int last,       // 最后练习时间（毫秒）
  }) = _DrillRecord;
  factory DrillRecord.fromJson(Map<String, dynamic> json) => _$DrillRecordFromJson(json);
}

// Progress 内新增：
@Default(<String, DrillRecord>{}) Map<String, DrillRecord> drills,
```

键名与线上一致：`"read:<articleId>"`。写入路径：

```dart
final key = 'read:${result.articleId}';
final old = progress.drills[key] ?? const DrillRecord();
await store.saveProgress(progress.copyWith(drills: {
  ...progress.drills,
  key: DrillRecord(
    n: old.n + 1,
    c: old.c + (result.allCorrect ? 1 : 0),
    last: result.at,
  ),
}));
```

**"不计入单词复习进度"的建模要点**：
1. 只写 `drills`，**不写 `cards` / `days` / `mistakes`**，FSRS 调度完全不受影响。
2. 是否"已练习"、是否已读推荐排序，都从 `drills["read:*"]` 读取（`n > 0`）。
3. "已学 X 个"从 `progress.cards.containsKey(id)` 读取，与阅读记录是两个独立维度。
4. 备份导出/导入（`exportBackup` / `importBackup`）因 `Progress` 整体序列化自动兼容；旧备份缺字段时 freezed 默认 `{}`。

### 4.6 推荐与筛选逻辑（与线上等价）

```dart
int learnedCount(ReadingMeta r, Set<String> learned) =>
    r.ids.toSet().intersection(learned).length;

List<ReadingMeta> rank(
  List<ReadingMeta> items,
  Set<String> learned,
  Map<String, DrillRecord> reads,
  int Function(String id) order,
) => [...items].asMap().entries.map((e) => (
      item: e.value, i: e.key,
      a: learnedCount(e.value, learned),
      b: reads.containsKey(e.value.id) ? 1 : 0,
      r: e.value.ids.map(order).where((x) => x >= 0).fold(1<<31, min),
    )).toList()
    ..sort((x, y) => y.a-x.a ?? y.b-x.b ?? x.r-y.r ?? x.i-y.i)
    ..map((x) => x.item).toList();
```

`pickNext`：排除当前 → 未读优先 → `rank()` 第一；全已读时按 `reads[key].last` 升序第一。

### 4.7 持久化映射

| 线上 localStorage | Flutter 落点 |
|---|---|
| `word-atlas:read-size` / `word-atlas:read-bilingual` | `AppSettings` 新增 `readingFontIndex` / `readingBilingual`（走 `ProgressStore.saveSettings`） |
| `word-atlas.practice-mode` | Practice 侧可选新增（本文不强制） |
| `progress.drills["read:*"]` | `Progress.drills` |

---

## 5. 交互设计

### 5.1 主流程

```
书房（Tab: 书籍 / 短文）
  └─ 短文列表 ──筛选(CEFR)/再看12篇/已练习标记
       └─ 点击文章 → 详情
            ├─ 头部：第N篇 / chips / 重点词 chips
            ├─ 工具栏：中英对照 / 字号 ±
            ├─ 正文：逐段 token（点击查词）
            ├─ 判断题 → 逐题锁定 → 结果区 → 重新练习
            ├─ 下一篇推荐
            └─ 返回列表
```

- 列表滚动位置、筛选、字号在页面生命周期内保持；切换文章时 `scrollTo(0)`（线上行为）。
- 无 id 直接进入短 Tab 时自动选首篇并 replace 导航，避免空白页。

### 5.2 查词弹层状态机

```
closed → (点击重点词) → open(anchor=token)
open → (点"查看词卡") → closed + 跳转词卡页
open → (Escape / 外部 pointerdown / focusout / 滚动) → closed + 焦点回 anchor
open → (点另一重点词) → 切换 anchor（不关闭）
```

- 移动端：底部 DraggableScrollableSheet（复用 `showWordDetail` 的样式）；桌面/Web：锚定气泡弹层，自动翻转与视口夹取。
- 内容两段式：轻量预览（图/词/IPA/发音/释义/已学状态）→ `查看词卡` 进入完整词条。
- 可访问性：`aria-haspopup="dialog"` / `aria-expanded` / `role="dialog"` / Escape 关闭 / 焦点管理。

### 5.3 答题状态机

```
idle → answer(i, a) → locked(i)（该题不可改）→ ... 全部作答 → scored
scored → retryQuiz() → idle（round++）
```

- 一次 `drills` 写入只在 `idle → scored` 跃迁时发生；`retry` 后再完成会再次 +1（与线上一致）。
- 答错不阻断：必须答完全部有效题才出结果；无效题过滤后计数。
- 结果区 420ms 后滚动到视图中央；`prefers-reduced-motion` 时用瞬时滚动。
- 音效复用 `settings.sfx`，正确/错误/完成三种。

### 5.4 平台差异

| 维度 | 移动端 | 桌面 / Web |
|---|---|---|
| 查词弹层 | 底部抽屉 | 锚定气泡（自动翻转） |
| 关闭手势 | 下滑 / 点遮罩 | Escape / 点外部 |
| 字号持久化 | AppSettings | 同左 |
| 快捷键 | 无 | 可选 `⌘/Ctrl` 查词焦点（低优先级） |
| 滚动行为 | 结果区居中（smooth） | 同左，reduced-motion 降级 |
| 导航 | `ReadingRoute(id)` | 同左，支持深链 |

---

## 6. 功能开发任务拆分

### 6.1 Reading 任务链（可独立交付）

| 任务 ID | 描述 | 依赖 | 优先级 | 验收标准 |
|---|---|---|---|---|
| R1 | core 新增 `ReadingMeta/ReadingDetail/ReadingQuiz/ReadingToken/ReadingResult` freezed 模型 + `[[id\|text]]` 解析单测；`DrillRecord` 与 `Progress.drills` 字段 | 无 | P0 | `flutter test` 解析/序列化用例通过；旧备份反序列化 `drills` 默认 `{}` |
| R2 | `ReadingSource` 端口 + network 实现（index/detail fetch、缓存、重试、校验异常映射） | R1 | P0 | 对线上 `readings/index.json` 与任一 detail 实拉成功；失败重试可恢复 |
| R3 | `feature_reading` 包骨架 + `ReadingRoute` 接入 mobile/desktop + shell "书房"入口 + 双 Tab（books 占位/short） | R1 | P0 | 两端可打开书房页，无 id 时自动进入首篇 |
| R4 | 短文列表：CEFR 筛选、12 篇分页、已学进度、已练习标记、点击跳转 | R2,R3 | P1 | 文案与 §2.11 一致；筛选/分页状态正确；当前项 `aria-current` |
| R5 | 文章头 + 正文 token 渲染 + 已学/未学样式 + 图例 + 中英对照 + 字号 ± 与持久化 | R2,R3 | P1 | `[0.9,1,1.1,1.22,1.36]` 五档生效；开关与字号重启后保持；译文隐藏语义正确 |
| R6 | 查词弹层：轻量预览 + 发音 + 查看词卡 + 平台自适应 + 焦点/ESC/外部关闭 | R5 | P1 | 点击正文/重点词 chip 均可打开；桌面气泡不越界；移动抽屉可下拉关闭 |
| R7 | T/F/NG 答题：三选项、单选锁定、即时解析、结果文案、重新练习 | R5 | P0 | 与 §2.8/§2.9 文案逐字一致；无效题过滤；重练轮次递增 |
| R8 | 答题记录：仅写 `drills["read:<id>"]`，已练习态/推荐排序联动，下一篇推荐 | R1,R7 | P0 | 完成后 `cards`/`days` 不变；`n/c/last` 正确；推荐未读优先 |
| R9 | 本地化条目 + 可访问性 + 两端回归 + 空态/错误态 | R4–R8 | P1 | 文案走 `Translations`；骨架/错误/空态齐备；两端无溢出 |

### 6.2 Practice 差距任务（增量）

| 任务 ID | 描述 | 依赖 | 优先级 | 验收标准 |
|---|---|---|---|---|
| P1 | 选词范围（最近学过/错词本/收藏/学习路线）+ 每轮 10 题 + 默认范围 + 页面头部/侧栏文案 | 无 | P1 | 四种来源均可启动；空来源给出 `没有可用的练习内容，请换个选词范围。`；标题/副标题/统计与 §1.1 一致 |
| P2 | 词级判定算法移植（分词、英美归一、编辑距离对齐、ok/wrong/extra/missed、连击）+ 逐词着色 + 6 档听写反馈文案 + 漏写/写错/多写/变体标注 | P1 | P1 | `colour` vs `color` 判对；漏空格/拼写近似行为与线上一致；`xs()` 各分支文案逐字一致 |
| P3 | 句集 daily/ielts/mix + 口音 + blind/slow 偏好 + 音频缺失提示 + WPM<1s 归零/听写上限 400 + 准确率口径（打字字符/听写词级）+ 空值 100% + 打字自动跳题 260ms | P1 | P2 | 指标与 §1.6 一致；听写偏好持久化；听写键位提示齐全 |
| P3b | 记录容量对齐：`progress.typing` 保留 500 条；页面声明「练习成绩单独记录，不计入单词复习进度。」 | P1 | P2 | 完成轮次后 typing 数组长度 ≤500；不写 cards/FSRS；副标题可见 |
| P4 | 雅思专项入口（同义替换/易混词辨析）占位或链接 | 无 | P3 | 仅入口，不实现专项内容（与其他 agent 范围协调） |

> 任务总数：**Reading 9 + Practice 5（P1/P2/P3/P3b/P4）= 14**。建议交付顺序：R1→R2→R3→（R4∥R5）→R6→R7→R8→R9；P 系列可并行穿插。

---

## 7. 待确认问题

1. **短文数据来源与版权**：接口与 schema 已实测确认（见 §2.3.1，`/words/reading/index.json` 为 404，真实接口是 `/words/atlas/extras/readings/`）；**仍需业务确认版权/复用授权**——是直接在线拉取、还是把同结构 JSON 打包进 `assets/` 离线分发。`id` 命名规则（`r0001` 起）、`cefr` 为 0 起整数已确认。
2. **内容 Scale**：实测 `index.json` 可见 `r0001`~`r0270`（270+ 篇，返回被截断，总数以接口为准）；仍需确认每篇段落/题目数量分布与是否需要离线缓存全部详情——这影响 R2 的缓存策略与包体积。
3. **答题记录字段设计**：`Progress.drills` 采用 `Map<String, DrillRecord>`（与线上一致）是否满足未来其他 drill（如 paraphrase/confuse）复用？是否需要额外字段（如 `bestScore` / `lastAnswer`）？建议先按线上最小集 `{n,c,last}` 落地。
4. **词卡跳转**：查词弹层的 `查看词卡` 是复用 `feature_atlas.showWordDetail` 内嵌 sheet，还是路由跳转到词条页？flutter 侧路由架构偏好需确认。
5. **Practice 对齐范围**：P2 词级算法移植成本较高，是否纳入本次？若只做 Reading，P 系列可作为后续迭代。
6. **"已练习"与复习进度的语义边界**：阅读练习是否要在"今日"页的统计里展示（不计入复习进度，但可计入阅读活跃度）？线上未展示，建议 Flutter 首版也不展示。

---

## 8. 英美拼写变体表数据来源记录（2026-12-02 补录）

### 8.1 结论

`packages/feature_practice/lib/src/practice_judge.dart` 的 `kPracticeVariantPairs` 已从 197 条扩充到 **395 条**：

| 来源 | 条数 | 性质 |
|---|---:|---|
| 线上 `Practice-DM6qrVNA.js` 私有映射表 | 256 | **线上原表**，真实抓取还原 |
| 历史内置表补充 | 139 | **非线上原表**，按权威英美拼写规则补全（与线上重叠 58 条已去重） |

线上原表 256 条已全部覆盖；另 139 条为原表未收录但常见/易错的英式词（如 `sceptic`、`tyre`、`plough`、`aeroplane`、`aluminium`、`licence`、`fulfil`、`sceptre`、`yoghurt` 等），属于**规则补全**，不得声称来自线上私有表。

### 8.2 抓取与提取方法

- **抓取时间**：2026-12-02（本机日期）。
- **入口链路**：`https://0xlei.tech/words/` 首页 HTML（HTTP 200，2356 字节）只同步引用 `assets/index-DcKz1XwR.js`；从该 chunk 中检索到懒加载引用 `Practice-DM6qrVNA.js`。
- **实际下载**：`https://0xlei.tech/words/assets/Practice-DM6qrVNA.js`（HTTP 200，38649 字节）。
- **提取方式**：在该 chunk 中定位 `const ue = new Map(...)` 的构造过程：
  1. 一段模板字符串（`.trim().split(/\s+/)`），每行形如 `colour/color colours/colors coloured/colored ...`，用正则 `英式/美式` 提取 **152 条**；
  2. 一段 `for (const s of "practise/practice sympathise/sympathize ...".split(" "))` 循环，共 **26 个词根**，每个词根展开 `""` / `s` / `d` 三种后缀及 `-ing` 形式（`slice(0,-1) + "ing"`），共 **104 条**；
  3. 两段合并、按英式 key 去重后得 **256 条**线上原表词条（`colour`、`organise`、`centre`、`travelling` 及其词形均在其中）。
- **线上构造语义**：`flatMap(s => { const [n, r] = s.split("/"); return [[n, r], [r, r]] })`——同时写入「英式→美式」与「美式→美式」。本包只存「英式 key → 美式 value」，`_variantReverse` 自动派生反向；`variant: true` 仍由归一前的原文差异判定，因此双向均算对且变体标记语义不变。
- **交叉校验**：线上 256 条与原有 197 条内置表合并后 **跨表冲突 0、自映射 0、非小写 0、空串 0、值同时为 key 的碰撞 0**（冲突时以更常见美式拼写为准，本次实际未出现冲突）。

### 8.3 可复现命令

```bash
curl -sL https://0xlei.tech/words/ -o /tmp/words_home.html
curl -sL https://0xlei.tech/words/assets/index-DcKz1XwR.js -o /tmp/index.js
grep -oE 'Practice-[A-Za-z0-9_-]+\.js' /tmp/index.js        # Practice-DM6qrVNA.js
curl -sL https://0xlei.tech/words/assets/Practice-DM6qrVNA.js -o /tmp/Practice.js
```

### 8.4 覆盖与验证

`colour/color`、`organise/organize`、`centre/center`、`travelling/traveling` 两个方向均归一到同一 key；整句 `I colour the picture` / `I color the picture` 判为全对且仅变体词带 `variant: true`；普通错词（如 `pecture`）仍判 `wrong`，不被变体逻辑掩盖。`flutter test --no-pub`（48 项全通过）与 `flutter analyze --no-pub packages/feature_practice/lib`（No issues found）均通过。
