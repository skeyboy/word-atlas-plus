# Atlas（图鉴）与 Books（书房）线上调研与模块设计

> 一手证据：`https://0xlei.tech/words/` 的异步 JS chunk（`Atlas-C1f_W_SD.js`、`Books-COlpSw27.js`、`ReadingPage-Dbk9T1_b.js`、`index-DcKz1XwR.js`）与公开静态 JSON（`books/index.json`、`books/<id>/ch-<n>.json`、`books/<id>/scenes.json`）。所有中文文案均从 UTF-8 原文提取，非机翻。
> 取证方式：curl 下载原始 chunk 后逐段解析；WebFetch 直接读取会有 UTF-8→Latin-1 mojibake。本文标注的「chunk 行号」指对压缩 JS 折行后的行号，仅用于回溯。
> 调研日期：2026-12-01。

## 0. 结论速览

1. **Atlas**：线上是「搜索 + 难度/话题 chips + 学习状态五档 + 三视图（grid/list/galaxy）+ 虚拟滚动 + 词卡 morph 转场」的组合。当前 Flutter 只有「简单搜索 + 两个下拉筛选 + 单列表/网格 + 底部弹层词卡」，缺状态筛选、视图切换、星图视图、虚拟滚动与 morph 转场。
2. **Books** 是线上独有的**全新模块**（Flutter 当前完全没有），由两部分组成：
   - 真正可读的书：当前线上只有 **1 本**《小王子》（`the-little-prince`，27 章），全部章节 JSON、英/中音频、封面、题图、`scenes.json` 插画均**公开可访问**（已实测 200）。
   - 8 本文学名著（老人与海、傲慢与偏见、福尔摩斯、爱丽丝、时间机器、野性的呼唤、圣诞颂歌、了不起的盖茨比）在 code 中硬编码为「即将上架 / 敬请期待」的占位卡片，**不可阅读**，但有封面图与完整元数据。
3. Books 的核心体验是「书架 → 星图 → 章节阅读器」，阅读器包含中英对照、逐句朗读（WebAudio 裁句 + 变速）、点词查义（复用 Atlas 词库）、雅思词高亮、段落书签、阅读设置、全屏聆听模式（karaoke 逐词 + 动态插画）。需从零设计 8~10 个新文件、2 个新端口、2 套持久化 schema。

---

## 1. 线上 Atlas 调研

### 1.1 页面结构（`Atlas-C1f_W_SD.js`）

- 顶部：eyebrow `图鉴 · {count} 词`，标题 `看图学词，在语境中理解。`，说明 `{examples} 条原创例句 · 英美发音 · 按难度和 {topics} 个雅思话题整理`。
- 搜索框：placeholder `搜索单词或中文释义`，`useDeferredValue` 延迟计算，有 input 时显示 `清空搜索` 按钮。搜索走主 bundle 的排序检索 `V(words, query, limit)`（不是简单 `contains`，带相关性排序）。
- 筛选区（galaxy 视图下隐藏难度/话题/状态）：
  - 难度 chips：`全部难度` + `cefr` 各档（B1/B2/C1 等，用 `Difficulty` 组件渲染等级标记）。
  - 话题 chips：`全部话题` + 各雅思话题名。
  - 学习状态 segmented：**全部 / 未学 / 学习中 / 较熟悉 / 收藏**（`K=[all,new,learning,mastered,saved]`）。判定：`new`=无卡片；`learning`=有卡片但未 mastered；`mastered`=FSRS `st===2 && s>=21`（与 grid tile 的高亮规则一致）；`saved`=bookmarks 含该 id。
  - 结果计数：非 galaxy 显示 `{n} 个结果`；galaxy 显示 `搜索单词，在星图中定位`。
  - 视图切换 segmented（图标）：`图片视图` / `列表视图` / `星图视图`，偏好写 `localStorage['word-atlas:view']`，默认 `grid`；路由 query `view` 可覆盖。
- 空态：插图 `/words/brand/empty.webp` + `没有找到符合条件的词，试试其他关键词或筛选条件。`

### 1.2 三视图细节

| 视图 | 行为 |
| --- | --- |
| **grid 图片视图** | 自定义虚拟网格。按容器宽度计算列数（手机 ≤480px gap=12，列宽基数 150；≤560 基数 188；否则 74 附加高度），行高由 `ResizeObserver` 实测（`borderBoxSize.blockSize`）并缓存，overscan=4，用二分查找 `Y()` 由 scrollY 定位可见行。卡片显示插画 `img(id,'thumb')`、`词汇 {order+1 补零4位}`、单词、CEFR 徽标、中文；mastered 态类 `is-mastered`。点击对插画做 morph 转场后打开词卡。 |
| **list 列表视图** | 自定义虚拟列表，行高手机 104 / 桌面 68，overscan=8。行含插画、单词、IPA、中文、学习状态圆点、按设置口音的发音按钮（`AudioBar`）。 |
| **galaxy 星图视图** | 懒加载 `LazyGalaxy` 组件（`mode:'full'`），有搜索词时 `focus=搜索结果第一个 id`。此视图下隐藏难度/话题 chips 与状态 segmented。 |

### 1.3 词卡 morph

grid 点词调用主 bundle 的 `O(源元素, 回调)` 先做 FLIP/morph 过渡，再 `k(id)` 打开词卡；list 与星图直接 `k(id)`。当前 Flutter 的 `showWordDetail` 是普通 `showModalBottomSheet` + `DraggableScrollableSheet`（0.85/0.95），无 morph。

---

## 2. 线上 Books 调研（重点）

### 2.1 入口与路由

- 属于「阅读」页下的两个 tab：`BooksReadingTabs` = `短文`（`#/read?tab=short`） / `原版书`（`#/read?tab=books`）。`ReadingPage` chunk 直接 import `BooksReadingTabs`、`BooksShelf`。
- 路由：`#/books`（书架/详情由 `cn` 组件分发）、`#/books/<id>`（书详情/星图）、`#/books/<id>/<n>`（章节阅读器）、章节支持 `?p=<pid>` 深链到段落。
- 所有站内链接是 `<a href>` + `onClick` 拦截：`vs()` 用 `history.pushState` + `dispatchEvent(new PopStateEvent('popstate'))`；hash 路由下用 `location.hash.startsWith('#/books')` 决定改 hash 还是 pathname。Flutter 对应 auto_route 的 3 条路由 + `?p=` query 参数。

### 2.2 书目与元数据

**A. 动态索引（真实可读）**：`GET /words/books/index.json`，`version:1`，当前 `books:[]` 仅 1 本。

```jsonc
{
  "version": 1,
  "books": [{
    "id": "the-little-prince",              // /^[a-z0-9]+(?:-[a-z0-9]+)*$/，唯一，≤120
    "title": "The Little Prince", "titleZh": "小王子",
    "author": "Antoine de Saint-Exupéry", "authorZh": "安托万·德·圣埃克苏佩里",
    "year": 1943, "accent": "uk",            // uk|us
    "level": "B1",                           // B1|B2|C1
    "chapterCount": 27,
    "cover": "books/the-little-prince/cover.webp",
    "coverSmall": "books/the-little-prince/cover-480.webp",
    "chapters": [{
      "n": 1, "label": "Chapter 1", "labelZh": "第一章",
      "titleZh": "蟒蛇与帽子",                // 可空
      "ready": true, "words": 533, "minutes": 3,
      "audio": true, "audioZh": true,
      "plate": "books/the-little-prince/ch-1.webp"
    }],
    "firstLine": "Once, when I was six, ...", "firstLineZh": "六岁那年，...",
    "blurbZh": "", "tone": "#2f3b52",
    "coverStar": [0.267, 0.438],             // 封面开启动画的焦点坐标
    "credit": "据法文原作 · 本站新译",
    "keyLine": { "en": "One sees clearly only with the heart....", "zh": "只有用心，才能看得清。...." }
    // 可选：sourceZh / translationZh（拼成版权说明）
  }]
}
```

严格校验（`yt()`）：`version===1`；books ≤500；必填字符串 `title/titleZh/author/authorZh/blurbZh/firstLine/firstLineZh/tone`；`year/chapterCount` 为正安全整数；`accent∈{uk,us}`；`level∈{B1,B2,C1}`；`cover/coverSmall/plate` 必须匹配 `^books/[a-z0-9][a-z0-9/_-]*\.(webp|png|jpg|mp3|wav|ogg)$` 且不含 `..`；chapters 的 `n` 必须连续从 1 开始；每个 chapter 必填 `words/minutes` 正整数、`audio` 布尔、`audioZh` 可空布尔。校验失败报 `书目数据不完整，请稍后重试。`；404 返回空书目并显示 `书页正在装订 / 第一本原版书准备好后，会在这里与你见面。`

**B. 硬编码「即将上架」8 本**（`Books-COlpSw27.js` 数组 `jt`）：

| id | 中文名 | 作者 | 年份 | 题材 | 级别 | 一句话 |
| --- | --- | --- | --- | --- | --- | --- |
| the-old-man-and-the-sea | 老人与海 | 欧内斯特·海明威 | 1952 | 海洋 · 意志 | B1 | 一位老人，一片海，一场不肯认输的较量。 |
| pride-and-prejudice | 傲慢与偏见 | 简·奥斯汀 | 1813 | 爱情 · 社会 | C1 | 第一印象，往往是最大的偏见。 |
| sherlock-holmes | 福尔摩斯探案集 | 阿瑟·柯南·道尔 | 1892 | 推理 | B2 | 雾都伦敦，每个细节都是线索。 |
| alice-in-wonderland | 爱丽丝漫游奇境 | 刘易斯·卡罗尔 | 1865 | 奇幻 | B2 | 掉进兔子洞，一切都不按常理。 |
| the-time-machine | 时间机器 | 赫伯特·乔治·威尔斯 | 1895 | 科幻 | B2 | 驶向八十万年后，世界的尽头。 |
| the-call-of-the-wild | 野性的呼唤 | 杰克·伦敦 | 1903 | 冒险 · 自然 | B2 | 从温暖的庄园，到冰封的北方荒原。 |
| a-christmas-carol | 圣诞颂歌 | 查尔斯·狄更斯 | 1843 | 温情 | B2 | 一个平安夜，三位幽灵，一次改变。 |
| the-great-gatsby | 了不起的盖茨比 | F. 司各特·菲茨杰拉德 | 1925 | 爵士时代 | C1 | 海湾对岸，那一盏绿灯。 |

字段：`id/title/titleZh/author/authorZh/year/genreZh/level/lineZh`。封面 `books/upcoming/<id>-360.webp`（360w）与 `books/upcoming/<id>.webp`（720w）实测 200。点击 toast `《{titleZh}》正在准备中，敬请期待`。区块文案：`即将上架 / 敬请期待 / 更多原版书正在排版、翻译与录音。`

### 2.3 章节 JSON schema（`books/the-little-prince/ch-1.json`，实测 148KB）

```jsonc
{
  "book": "the-little-prince", "n": 1,
  "label": "Chapter 1", "labelZh": "第一章",
  "title": null, "titleZh": "蟒蛇与帽子",     // title/titleZh 允许 null
  "paras": [{
    "id": "p1",                               // /^p[1-9]\d{0,6}$/
    "kind": "epigraph",                       // p|verse|letter|epigraph|quote
    "en": "TO LÉON WERTH.", "zh": "献给莱昂·韦尔特。",
    "sents": [{"a":0,"b":14,"t0":0.0,"t1":0.76}],       // 英文句：字符区间 + 音频时间
    "audio": "books/the-little-prince/audio/1/p1.mp3",
    "audioZh": "books/the-little-prince/audio-zh/1/p1.mp3",
    "zhSents": [{"a":0,"b":9,"t0":0.0,"t1":1.477}],     // 中文句对齐（可空）
    "words": [[0,4,"once",0],[30,39,"wonderful",0]],   // [起,止,词,等级0..3]
    "wt": [[0,2,0.0,0.16],[3,7,0.16,0.4266]],          // 英文逐词时间（可空）
    "zwt": [[0,1,0.0,0.3]]                              // 中文逐词时间（可空）
  }]
}
```

校验要点（`vt()/kt()`）：`sents` 必须从 0 连续覆盖到 `en.length`，每条 `a===上一条b`、`b>a`、`t1>t0`、时间不倒退，最多 2000 条；`wt` 每组 4 个有限数、端点须落在 `en` 的字边界集合内、时间递增，最多 20000 组，非法时**删除该字段后继续**（降级而非报错）；`words` 的 `a/b` 为整数、不重叠、不越界、`等级∈{0,1,2,3}`，且 `word` 非空；`paras` 最多 5000 条且 id 唯一；章级 `book/n` 必须与请求一致。404 语义：fixture 模式 → `这一章尚未放入预览，请先读第一、二章。`；线上 → `这一章还在整理中，请稍后再来。`

> 实测：`ch-1.json` 共 13 个段落（`epigraph×3` + `p×10`），`ch-2..ch-27` 均返回 200；`audio/<n>/p<x>.mp3`、`audio-zh/<n>/p<x>.mp3` 均返回 `audio/mpeg`。即线上 27 章全文/音频均公开可得。

### 2.4 数据获取与缓存（`Be/Te/ks/Nt`）

- 全局 `Map` 缓存 `be`，key 为 URL（`books/index.json`、`books/<id>/ch-<n>.json`），命中即返回；`Te(key, loader)` hook 用 `AbortController` + `startTransition` 更新，`retry()` 删除缓存后重载。错误文案按场景：`暂时无法打开，请稍后重试。`、`书籍数据还没有准备好，请稍后重试。（HTML 兜底页）`、`章节数据不完整，请稍后重试。`
- `scenes.json`：`books/<id>/scenes.json` → `{scenes:[{n,pid,img,captionZh}]}`，由 `Bt()` 单独缓存（Map `is`），失败静默降级为空数组。已实测 200（21KB）。插画按当前段落在同章 scenes 中取 `pid` 序号 ≤ 当前段落的最大者。
- prefetch：chunk 内未见显式相邻章预取；缓存是「访问即缓存、模块级长期驻留」。Flutter 可按需补 prefetch（见任务 BK-18）。

### 2.5 阅读器全部交互

#### 2.5.1 视图模式与状态

- `word-atlas:books:view` 持久化 `listen`（默认）/`read`。若章节有对应语言音频，首次进入默认自动进聆听模式；用户可切回看书。
- 阅读设置（`St` 弹层，标题 `让书页合你的习惯`）：
  - `阅读方式`：英文 / 中英对照 / 中文（`en|bi|zh`，默认 `bi`）。切换会暂停朗读并同步朗读语言（`en→en`、`zh→zh`）。
  - `文字大小`：5 档（字号 1..5，`aria-label=字号 n，共五档`），默认档 1。
  - `行间呼吸`：紧凑 / 适中 / 宽松（`leading 0|1|2`，行高 1.5/1.62/1.85），默认 1。
  - `标出雅思词`：开关（`highlight`，默认 true）。
  - `朗读速度`：0.8× / 1× / 1.2×（默认 1）。播放中改速会暂停并提示 `速度已调整，点播放从本句继续。`
  - `朗读语言`：英文 / 中文（`language`，默认 en）。改语言会暂停；若与阅读方式冲突则自动改为 `bi`。
  - `星空环境声`：开关（`ambience`），依赖「我的」中的 `settings.sfx`；关闭时提示 `在「我的」打开音效后，可使用环境声。`；开启时 `轻轻留在背景，朗读时会自动变小。`
- 弹层为锚定气泡（`Cs`）：桌面按 anchor 定位（宽≤380，箭头 `--arrow-x`），小屏（≤639px）退化为底部抽屉（带 grip），点遮罩/Esc关闭，监听 `visualViewport` resize。

#### 2.5.2 正文渲染（`Ct`）

- 每段渲染 `<p class=books-en|books-zh>`，按 `mode` 控制显隐；句级 `<span id=books-sentence-{pid}-{lang}-{idx}>` 供朗读定位与高亮（`is-speaking`）。
- 词级 `<button class="books-word">`：点词停冒泡并回调 `onWord({id, surface, anchor})`；`highlight && 词等级>=2` 加 `is-marked`（金色标记）；首句加 `books-smallcaps`（首句末由 `$x()` 取第 3 个空白分词末尾估算）。
- 标点粘连处理：`books-glue` span 避免逗号/句号与词按钮间出现空隙。
- 每段尾部按钮：`从这一段开始` + `英文/中文`（取决于朗读语言）+ `朗读`。
- 章首：`章节题图`（`Ft`，加载失败显示 CSS 轨道/行星占位）、罗马数字章号（`Dt()` 把 n 转 Ⅰ/Ⅱ/…）、`{minutes} 分钟`、`听这一章`（有音频）或 `正在检查朗读 / 本章暂无中文朗读 / 本章暂无朗读`。fixture 模式显示 `预览样章 · 原创中英占位文字`。

#### 2.5.3 点词查义弹层（`zt`）

- 词查找顺序：词库 `byId.get(id)` → 按 `word.toLowerCase()===id.toLowerCase()` → 按 `surface.toLowerCase()`。查不到显示 `词库里暂时没有这个词，可以继续阅读。`
- 内容：大写标题词；若原形与点选 surface 不同显示 `原形 {lemma}`；`英/美` 两个发音按钮（含 IPA、播放中显示 Pause 图标），走主 bundle `gs(audio(entry,kind), word, accent, speed=1, signal)`，返回 `device` 提示 `使用设备发音。`，其他失败 `这段发音暂时无法播放，请重试。`；释义列表 `senses.map(pos + zh)`；加载失败按钮 `释义未能加载，重试`。
- 底部：`收藏/已收藏`（写 `progress.bookmarks`，复用 Atlas 收藏）、`查看词卡`（跳主站词卡；`/preview.html` 下提示 `开发预览只展示阅读器；完整词卡由主站接入。请使用上方释义与发音。`）；若朗读被打断追加 `继续朗读`。

#### 2.5.4 朗读链路（`At` + `Zt` + `$t`）

状态机与实现要点：

1. `Qx(chapter, language)` 生成队列：遍历段落，取 `audio/audioZh` 存在的段落，按 `sents/zhSents` 拆成 `{pid, sentenceIndex, a, b, t0, t1}`。
2. 可用探测：`HEAD <第一段 audio>`，`Accept: audio/*`；HTML 兜底视为不可用 → `朗读文件暂时不可用，可以先读文字。`
3. `Zt()` 音频引擎：`AudioContext.decodeAudioData` 缓存解码结果（LRU 3 条），按 `[t0,t1]` 裁剪 PCM 为 WAV Blob，`URL.createObjectURL` 交 `playAudio` 播放（失败回落设备 TTS）。`speed` 作用于播放速率，`accent` 选英美。
4. `At()` 队列状态：`{queue,index,playing,loading,message,available,checking,pause,start,step,toggle,speakSentence}`。逐句播放：成功 `recorded` 继续下一句；`blocked` → `点一下播放，允许浏览器朗读。`；其他失败 → `这一句暂时无法朗读。可以重试或继续阅读。`；全部完成 → `本章朗读完毕。`
5. 句子 DOM 同步：当前句加 `is-speaking`，若其 top 落在视口 `<22%` 或 `>52%` 则平滑滚动到 `35%` 位置；4 秒冷却避免频繁滚动。悬浮胶囊 `回到朗读位置`、`继续朗读`。
6. 底部播放器：`上一句 / (播放|暂停) / 下一句`、`{index+1} / {length}`、`{英文|中文}朗读`、`从本句继续`、`正在准备声音`；`聆听` 进入全屏；倍速按钮在 0.8→1→1.2 循环。
7. 键盘：空格播放/暂停，←/→ 切句；滚轮/触摸提示 `回到朗读位置`。ARIA：`章节朗读` region、`朗读进度` progressbar、`已暂停，继续时从本句开头重播。空格播放或暂停，左右方向键切换句子。` 屏幕阅读器提示。

#### 2.5.5 全屏聆听模式（`Ot`）

- 全屏 portal，`role=dialog`，`aria-label=聆听模式：{书名}`；锁定 `document.documentElement.is-locked`。
- 顶部：书名 + 章节名；`动态插画` 开关（持久化 `word-atlas:books:living`，默认开）、`看书` 退出。
- 主体：背景图 `listen-bg` + 遮罩；当前段落按句渲染，`is-past/is-now/is-next` 三态；当前句用 `Ut()` 按 `wt/zwt` 生成逐词时间轴，CSS `--d={at/speed}s` 做 karaoke 逐词显现；英文句可显示中文译文（`showTranslation = mode!=='en'`）。
- 动态插画：`<figure>` + `scenes.json` 图 + `Lt()` canvas 粒子（7 种 mood：`sand/stars/glow/pollen/petals/dusk/dust`，按章号映射），尊重 `prefers-reduced-motion`，`visibilitychange` 暂停。
- 底部：进度 `scaleX((index+1)/length)`、`上一句/播放/下一句`、`{index+1}/{length} · {speed}×`。键盘 Esc 退出、空格播放/暂停、←/→ 切句（引导层存在时例外）。

#### 2.5.6 进度、书签与章末

- 滚动追踪：`IntersectionObserver(rootMargin:'-12% 0px -70% 0px')` 判定当前段落；rAF 节流；顶栏进度条 `scaleX(pct)`；700ms 防抖保存 `{n,pid,pct,at}`；`pct>=0.9` 标记本章已读并播 `twinkle.mp3`；监听 `pagehide`/`visibilitychange` 强制保存。
- 书签：右上角书签按钮切换当前段落，`书签夹好了，下次可以从这里回来。` / `已取下这一段的书签。`；书详情「夹在书里的时刻」列出全部书签（章名 · 第 N 段 + 日期），可删除。
- 章末：`这一颗星，已经记得你。` / `在这里，留一点安静。`；`本章出现的雅思词`（最多 24 个，按等级降序、同等级按词名字母序，标签 `基础/B1/B2/C1–C2` 对应 words 等级 0..3）；下一章按钮（`下一章 {labelZh}《{titleZh}》`）或 `下一章还在整理中。` / `慢慢读，星光会在最后一页等你。` + `返回星图`；最后一章已读显示 `合上书，夜空里多了一位老朋友。` + `回看来时的星路`。
- 版本说明（`Ns()`）：fixture 显示 `预览样章 · 中英文均为原创占位，非《小王子》原文或正式译文。`；正式数据用 `sourceZh · translationZh`，否则 `{author} 原著 · {credit}`，再否则 `书源与翻译说明待补充。`

### 2.6 持久化 schema（主 bundle 偏移 248k 附近，重要）

**两套 localStorage key**，均为严格校验、不可变冻结、跨 tab `storage` 同步：

```jsonc
// key: word-atlas:books
{
  "v": 1,
  "prefs": { "mode": "bi", "size": 1, "leading": 1, "speed": 1 },  // 默认
  "pos": { "the-little-prince": { "n": 3, "pid": "p5", "pct": 0.42, "at": 1733... } },
  "marks": [ { "book": "the-little-prince", "n": 1, "pid": "p4", "at": 1733... } ]  // ≤5000，book/n/pid 唯一
}

// key: word-atlas:books:reader
{
  "v": 1,
  "prefs": { "highlight": true, "language": "en", "ambience": false },  // 默认
  "pos": { "the-little-prince": { "1": { "n":1,"pid":"p4","pct":0.95,"at":... } } },  // 每章细粒度，≤1000 书/10000 章
  "read": { "the-little-prince": [1,2,3] }   // 已读章号，升序去重
}
```

- `savePosition(book,n,pid,pct)`：同时更新 `pos[book]`（最新位置）与 `reader.pos[book][n]`（该章位置），把旧章/新章中 `pct>=0.9` 的加入 `read`。
- `isChapterRead` = `read[book].includes(n) || pct>=0.9`。
- `export/importBooksState`、`export/importBooksReaderState` 可供备份；`isDurable()` 为 false 时显示 `浏览器暂时无法保存进度，本次阅读仍可继续。`
- 注意：这套 books 状态**独立于**主 `Progress`（`word-atlas:v2:*`）。Flutter 侧可考虑并入 `Progress` 以便统一备份，但需保留版本兼容（见待确认问题）。

### 2.7 数据可得性结论（一手验证）

> 本节汇总 team-lead 与本人的独立一手验证结果，二者一致。所有接口均为 `https://0xlei.tech/words/` 下的公开静态资源，无鉴权。

**1）书目索引 `books/index.json`：公开可得（已验证）**

- 返回 `{"version":1,"books":[...]}`，当前仅 **1 本**：`the-little-prince`《小王子》。
- 书级字段（已逐项核对）：`id / title / titleZh / author / authorZh / year(1943) / accent(uk) / level(B1) / chapterCount(27) / cover / coverSmall / chapters[] / firstLine / firstLineZh / blurbZh / tone / coverStar / credit / keyLine{en,zh}`。
- 章节元字段（已逐项核对）：`n / label / labelZh / titleZh / ready / words / minutes / audio / audioZh / plate`。
- 结论：**以 index.json 为准进行建模**；§4.2 的 `Book`/`ChapterMeta` freezed 模型已覆盖上述全部字段（含 `accent`、`coverStar`、`credit`、`keyLine` 与章节的 `ready/words/minutes/audio/audioZh/plate`）。

**2）章节数据 `books/<id>/ch-<n>.json`：公开可得（已验证）**

- `books/the-little-prince/ch-1.json` 实测可访问（约 148KB），结构为 `{book,n,label,labelZh,title,titleZh,paras[]}`。
- 段落字段与 chunk 校验函数一致：`id / kind(p|verse|letter|epigraph|quote) / en / zh / sents[{a,b,t0,t1}] / audio / audioZh / zhSents / words[[a,b,word,level]] / wt / zwt`；`words` 为 4 元组（起、止、词、等级 0..3）。
- `ch-1.json` 共 13 段（`epigraph×3 + p×10`）。**已实测 ch-2 至 ch-27 均返回 200**，即 27 章全文均公开可得（非仅前 2 章；代码里的「请先读第一、二章」是 fixture 预览分支文案，生产环境 `fixture:false`）。

**3）配套资源：公开可得（已验证）**

| 资源 | 路径示例 | 实测结果 |
| --- | --- | --- |
| 封面 | `books/the-little-prince/cover.webp` / `cover-480.webp` | 200 `image/webp`（71KB / 16KB） |
| 章节题图 | `books/the-little-prince/ch-1.webp` | 200 `image/webp`（37KB） |
| 英文朗读 | `books/the-little-prince/audio/1/p4.mp3` | 200 `audio/mpeg`（105KB） |
| 中文朗读 | `books/the-little-prince/audio-zh/1/p4.mp3` | 200 `audio/mpeg`（104KB） |
| 动态插画 | `books/the-little-prince/scenes.json` | 200 `application/json`（21KB，`{scenes:[{n,pid,img,captionZh}]}`） |
| 8 本占位封面 | `books/upcoming/the-old-man-and-the-sea-360.webp` | 200 `image/webp`（10KB） |

**4）书目口径：以实际 index.json 为准**

- 线上真实可读的书**只有《小王子》一本**（27 章全文 + 英中音频齐备）。
- JS chunk 中的 8 本文学名著（老人与海等）是**预览/占位书目**：仅硬编码元数据与封面图，点击提示 `《{titleZh}》正在准备中，敬请期待`，**无章节正文/音频**，不可作为开发期的数据源依据。
- 结论：Books 首版可基于《小王子》完整数据打通全链路；8 本占位仅用于 UI 展示与未来扩展。

**5）内容与版权边界**

- 章节接口技术可得。线上小王子是**真实新译演绎作品**（生产版本说明为「Antoine de Saint-Exupéry 原著 · 据法文原作 · 本站新译」），受著作权保护；`预览样章 · 中英文均为原创占位` 那句只属于 **fixture 预览分支的死代码**，并非线上现状。**更正依据见 `docs/decisions/licensing.md` §2.1**（本项早期结论已作废）。正式商用/上架前需法务确认翻译权授权链与分发地域（见 §7 待确认问题 1）。

---

## 3. 当前 Flutter 实现对照表

| 能力 | 线上 | 当前 Flutter | 状态 |
| --- | --- | --- | --- |
| 词库搜索 | 延迟 + 相关性排序 + 中英释义 + 清空按钮 | `contains` 直接过滤，`TextField` 无清空 | 当前弱 |
| 难度/话题筛选 | chips 横滑 + 全部选项 | 两个 `DropdownButton` | 当前弱 |
| 学习状态筛选 | 全部/未学/学习中/较熟悉/收藏 五档 | 无 | **当前缺** |
| 视图切换与偏好 | grid/list/galaxy + localStorage | 按屏宽自动 grid/list，无切换 | **当前缺** |
| 虚拟滚动 | 动态行高实测 + 二分定位 + overscan | `GridView.builder` / `ListView.builder`（无动态测高窗口） | 当前弱 |
| 词卡 morph | grid 点击 FLIP 转场 | `showModalBottomSheet` + `DraggableScrollableSheet` | **当前缺** |
| 星图视图 | 内嵌 `LazyGalaxy`，focus 搜索结果 | 独立 `feature_galaxy` Tab（CustomPaint） | 当前多余/待决策 |
| 书架/书详情/星图 | 有 | 无 | **当前缺（全新）** |
| 章节 JSON 加载/校验/404 语义 | 有 | 无 | **当前缺（全新）** |
| 中英对照阅读器 | en/bi/zh 三模式 + 5 档字号 + 3 档行距 | 无 | **当前缺（全新）** |
| 点词查义 | 复用词库释义/英美发音/收藏/跳词卡 | 无 | **当前缺（全新）** |
| 逐句朗读 | WebAudio 裁句 + 0.8/1/1.2 倍速 + 英美 + 队列 | 有 `AudioBar`（单词/例句 mp3），无逐句裁切 | **当前缺（全新）** |
| 全屏聆听 + karaoke + 动态插画 | 有 | 无 | **当前缺（全新）** |
| 雅思词高亮/章末词表 | 有 | 无 | **当前缺（全新）** |
| 段落书签/进度/已读 | 有 | 无（仅 `Progress.bookmarks` 词收藏） | **当前缺（全新）** |
| 星空环境声 | 有（依赖 sfx） | `AppSettings` 已有 `sfx/ambience/ambienceVolume` | 当前有基础 |
| 8 本即将上架占位 | 有 | 无 | **当前缺（全新）** |

> 当前实现不存在「多余」的 Books 功能；唯一的「当前多余项」是独立 `feature_galaxy` Tab（线上无独立导航），去留待产品决策，不在本文任务链内。

---

## 4. Books 模块内部架构设计（重点）

### 4.1 建议包结构

遵循 architecture.md 的自下而上依赖：

```
packages/core/lib/src/
  domain/books.dart             # Book, ChapterMeta, Chapter, Paragraph, SentenceSpan, WordToken, Scene, BooksPrefs, ReaderPrefs, BookPosition, Bookmark
  ports.dart                    # 新增 BooksSource / BooksStore 端口

packages/network/lib/src/
  api/books_api.dart            # Retrofit: GET books/index.json, books/{id}/ch-{n}.json, books/{id}/scenes.json
  dto/books_dto.dart            # DTO + fromJson（严格校验，字段降级）
  impl/remote_books_source.dart # @LazySingleton(as: BooksSource)，URL 拼装 + 内存缓存 + 404 语义

packages/storage/lib/src/
  local_books_store.dart        # @LazySingleton(as: BooksStore)，SharedPreferences 两套 key + 导入导出

packages/feature_books/lib/
  feature_books.dart            # 桶文件
  main_standalone.dart          # 可选：独立运行入口（对齐 feature_me）
  src/
    books_controller.dart       # 书架/索引状态
    chapter_controller.dart     # 章节加载 + 缓存
    reader_controller.dart      # 阅读器状态机（mode/settings/position/audio）
    narration_controller.dart   # 朗读队列 + 音频裁句
    pages/books_shelf_page.dart
    pages/book_detail_page.dart
    pages/chapter_page.dart
    widgets/book_cover.dart
    widgets/chapter_starpath.dart
    widgets/reader_paragraph.dart
    widgets/word_popover.dart
    widgets/reader_settings.dart
    widgets/player_bar.dart
    widgets/listen_mode.dart
    widgets/opening_animation.dart
    widgets/end_of_chapter.dart
```

依赖：`feature_books → core/network/storage/ui_kit/localization`、`feature_books → feature_atlas`（点词跳词卡/复用词库查询）、宿主 `mobile/desktop → feature_books`（加入「阅读」tab 或独立导航项）。

### 4.2 数据模型（freezed）

```dart
// domain/books.dart（示意，字段与线上 JSON 一一对应）
@freezed
abstract class Book with _$Book {
  const factory Book({
    required String id, required String title, required String titleZh,
    required String author, required String authorZh, required int year,
    required String accent, required String level, required int chapterCount,
    required String cover, required String coverSmall,
    required List<ChapterMeta> chapters,
    required String firstLine, required String firstLineZh,
    required String blurbZh, required String tone,
    List<double>? coverStar, String? sourceZh, String? translationZh,
    String? credit, KeyLine? keyLine,
  }) = _Book;
}

@freezed
abstract class ChapterMeta with _$ChapterMeta {
  const factory ChapterMeta({
    required int n, required String label, required String labelZh,
    String? titleZh, required int words, required int minutes,
    required bool audio, bool? audioZh, String? plate, bool ready = true,
  }) = _ChapterMeta;
}

@freezed
abstract class Chapter with _$Chapter {
  const factory Chapter({
    required String book, required int n,
    required String label, required String labelZh,
    String? title, String? titleZh,
    required List<Paragraph> paras,
  }) = _Chapter;
}

@freezed
abstract class Paragraph with _$Paragraph {
  const factory Paragraph({
    required String id, required ParagraphKind kind,
    required String en, required String zh,
    required List<SentenceSpan> sents,
    required String audio, String? audioZh,
    List<SentenceSpan>? zhSents,
    required List<WordToken> words,
    List<WordTiming>? wt, List<WordTiming>? zwt,
  }) = _Paragraph;
}

enum ParagraphKind { p, verse, letter, epigraph, quote }

@freezed
abstract class SentenceSpan with _$SentenceSpan {
  const factory SentenceSpan({
    required int a, required int b, double? t0, double? t1,
  }) = _SentenceSpan;
}

@freezed
abstract class WordToken with _$WordToken {
  const factory WordToken({
    required int start, required int end,
    required String word, required int level, // 0..3
  }) = _WordToken;
}

@freezed
abstract class WordTiming with _$WordTiming {
  const factory WordTiming({
    required int a, required int b, required double t0, required double t1,
  }) = _WordTiming;
}

@freezed
abstract class Scene with _$Scene {
  const factory Scene({
    required int n, required String pid, required String img, String? captionZh,
  }) = _Scene;
}
```

配套 DTO 层做严格校验（复用线上校验规则，含 404/HTML 兜底语义），校验后转 freezed 模型；`wt/zwt` 非法时置 null 降级。`WordToken.level>=2` 即「雅思词」。

**持久化模型**（可放 core 或 storage）：

```dart
@freezed
abstract class BooksPrefs with _$BooksPrefs {
  const factory BooksPrefs({
    ReadingMode mode = ReadingMode.bi, // en/bi/zh
    int size = 1,                      // 0..4
    int leading = 1,                   // 0..2
    double speed = 1,                  // .8/1/1.2
    bool highlight = true,
    NarrationLanguage language = NarrationLanguage.en,
    bool ambience = false,
  }) = _BooksPrefs;
}

@freezed
abstract class BookPosition with _$BookPosition {
  const factory BookPosition({
    required int n, required String pid,
    required double pct, required int at,
  }) = _BookPosition;
}

@freezed
abstract class BookMark with _$BookMark {
  const factory BookMark({
    required String book, required int n, required String pid, required int at,
  }) = _BookMark;
}
```

### 4.3 数据源端口

```dart
// core/ports.dart 追加
abstract interface class BooksSource {
  Future<BookIndex> loadIndex();                  // {version, books}
  Future<Chapter> loadChapter(String bookId, int n);
  Future<List<Scene>> loadScenes(String bookId);
  String coverUrl(String id, {bool small = false});
  String plateUrl(String id, int chapter);
  String audioUrl(String bookId, int chapter, String paragraphId, {bool zh = false});
  String sceneImageUrl(String path);
}

abstract interface class BooksStore {
  BooksState get state;                 // prefs/pos/marks
  ReaderState get readerState;          // readerPrefs/pos/read
  bool get isDurable;
  Future<void> updatePrefs(BooksPrefs p);
  Future<void> updateReaderPrefs(ReaderPrefs p);
  Future<void> savePosition(String book, int n, String pid, double pct);
  BookPosition? chapterPosition(String book, int n);
  bool isChapterRead(String book, int n);
  void toggleMark(String book, int n, String pid);
  void removeMark(String book, int n, String pid);
  Map<String, dynamic> exportState();
  bool importState(Map<String, dynamic> json);
}
```

`BooksSource` 实现用 Retrofit + Dio，`baseUrl` 复用 `RemoteAtlasSource.baseUrl`；404 抛 `BooksException.notReady()` / `.noPreview()`；HTML 兜底抛 `.badPayload()`。`RemoteBooksSource` 内部 `Map<String,Future<T>>` 缓存与 `Abort` 语义（Dio `CancelToken`）。

### 4.4 Controller / State 与数据流

```dart
class BooksState { BookIndex index; Set<String> bookmarks; ... }        // 书架
class ChapterState { Chapter? chapter; Object? error; bool loading; }  // 章节
class ReaderState {
  ReadingMode mode; BooksPrefs prefs; ReaderPrefs readerPrefs;
  String currentPid; double progress; bool isListenMode;
  NarrationState narration;           // {queue,index,playing,loading,message,available}
  WordSelection? wordSelection;       // 点词弹层
  bool settingsOpen;
}
```

```mermaid
sequenceDiagram
  participant UI as BooksPage / ChapterPage
  participant C as Books/Chapter/ReaderController
  participant S as BooksSource (network)
  participant P as BooksStore (storage)
  UI->>C: onEnter(bookId, n)
  C->>S: loadIndex() / loadChapter(id,n) / loadScenes(id)
  S-->>C: Book / Chapter / List<Scene>（内存缓存）
  C->>P: chapterPosition / isChapterRead / prefs
  P-->>C: 位置 / 已读 / 偏好
  C-->>UI: AsyncValue<ReaderState>
  UI->>C: 点词 / 拖滚动 / 播放 / 切句 / 改设置
  C->>P: savePosition(700ms 防抖) / toggleMark / updatePrefs
  C->>C: NarrationController.start(裁句 WAV → 播放队列)
```

关键约束：
- 章节与索引缓存为**模块级长期驻留**，与线上 `be/is` 一致；书籍切换不清缓存。
- 滚动进度保存 700ms 防抖 + `pagehide`/`AppLifecycleState` 强制 flush；`pct>=0.9` 标记已读。
- 所有落盘数据严格校验，损坏时回落默认值，保证「浏览器/设备无法保存时仍可继续阅读」。
- 朗读语言与阅读方式联动：`mode=en→language=en`，`mode=zh→language=zh`，改语言冲突时回 `bi`。

### 4.5 与 atlas / learn / me 的接口

- **atlas**：点词弹层用 `AtlasSource`/词库按 `id` 或 `surface` 查 `WordEntry`；`查看词卡` 跳 `showWordDetail(context, id)`；收藏写同一个 `Progress.bookmarks`。
- **learn**：阅读**不产生** FSRS 复习进度（与「词光短文」一致）；章末雅思词表只展示等级，不写卡片。若产品后续要「把生词加入复习」，需新增显式入口并走 learn 的 pending ids 机制。
- **me**：星空环境声依赖 `AppSettings.sfx`；`ambience/ambienceVolume` 复用现有设置；Books 状态导出并入「备份导出」。**归属校正**（来自 `me-galaxy` 调研）：线上 `ambience` 在 Books chunk 出现 7 次、Me chunk 为 0 次——环境音开关 UI 属于**阅读设置弹层（BK-12）**，不属于「我的」页；Me 只保留 `sfx` 总开关与音量。当前 Flutter 把环境音放在 Me 页是错位，ME-12 应依赖 BK-04/BK-12 而非反向。
- **today / 导航**：在「阅读」页加 `短文 / 原版书` 分段，或独立导航项（线上 Books 属于阅读页 tab，建议前者）。

---

## 5. 交互设计

### 5.1 主流程

```
阅读页(tab=原版书) → 书架（封面/作者/首句/继续阅读/看看章节星图 + 即将上架 8 本）
  ├─ 首次进入且未看过开场 → 全屏开场动画（星空→封面 morph + keyLine 名句 + 翻开第一章，可点击/Esc 跳过）
  ├─ 点「继续阅读/开始阅读」 → 恢复 pos 或第一章 → 章节阅读器
  └─ 点「看看章节星图」 → 书详情星图（27 个星站，已读打勾，当前高亮）
       └─ 点任一星站 → 章节阅读器
```

### 5.2 阅读器布局

- 顶栏：返回星图（aria `返回《{titleZh}》星图`）、书名 + 章名、阅读设置、书签；下方细进度条。
- 章节头：题图 + 罗马章号 + 中文标题 + 分钟 + 听这一章。
- 正文：按 `mode` 渲染 en/bi/zh；段落可点句朗读、点词查义；首段 smallcaps。
- 章末：星标 + 雅思词表 + 下一章/返回星图 + 版权说明。
- 悬浮：继续朗读胶囊、回到朗读位置；底部播放器（有音频时）。

### 5.3 点词弹层状态

```
idle → 查词 → {命中: 显示释义/发音/收藏/查看词卡; 未命中: "词库里暂时没有这个词"}
     → 发音中(uk/us 互斥，AbortController) → 成功"使用设备发音。" / 失败"这段发音暂时无法播放，请重试。"
     → 若朗读被打断：弹层底部显示"继续朗读"
```

### 5.4 朗读状态机

```
checking(HEAD 探测) → available / unavailable
available: idle → preparing → playing(逐句) → paused → playing | finished("本章朗读完毕。")
任意态：step(±1) / toggle / speed 变更(暂停并提示) / 点句朗读 / 弹层打开(暂停) / 离开页面(dispose)
失败分支：blocked → "点一下播放，允许浏览器朗读。"; unsupported → "这句暂时没有朗读。"; missing → 降级设备 TTS
```

### 5.5 平台差异

| 维度 | 移动 | 桌面 |
| --- | --- | --- |
| 设置/词卡弹层 | 底部抽屉（grip + 拖拽手柄） | 锚定气泡 + 箭头，点遮罩关闭 |
| 阅读器宽度 | 全宽，字号默认档 1 | 内容最大宽度（建议 760px 居中） |
| 键盘 | 无实体键，靠按钮 | 空格播放/暂停、←/→ 切句、Esc 退出聆听；桌面侧边栏快捷键不冲突 |
| 动态效果 | 尊重 reduce motion，粒子降载 | 同左；窗口 resize 重算 canvas |
| 音频 | 后台/锁屏需处理 AudioSession | WebAudio 对应桌面原生播放，无自动播放限制 |
| 进度保存 | `AppLifecycleState.paused/detached` flush | 窗口关闭/pagehide flush |

---

## 6. 功能开发任务拆分

> 优先级：P0=首版可交付最小闭环；P1=完整体验；P2=增强/ polish。Books 任务链 BK-01→BK-20 可独立交付：BK-01~BK-09 打通「能读书」，BK-10~BK-14 打通「好用」，BK-15~BK-20 补齐体验与治理。

### 6.1 Atlas 对齐任务

| ID | 描述 | 依赖 | 优先级 | 验收标准 |
| --- | --- | --- | --- | --- |
| AT-01 | 搜索升级：`useDeferredValue` 式延迟 + 中英释义排序检索 + 清空按钮 | 无 | P0 | 输入中文释义可命中；连续输入不卡顿；清空按钮恢复全部 |
| AT-02 | 筛选升级：难度/话题 chips 横滑 + 学习状态五档 | AT-01 | P0 | 五档状态与线上判定一致（mastered=st2&s≥21）；组合筛选正确 |
| AT-03 | 三视图切换 + `word-atlas:view` 偏好持久化 | AT-02 | P0 | grid/list/galaxy 可切换；重启保持；galaxy 隐藏筛选条 |
| AT-04 | 虚拟滚动：动态行高实测 + 二分定位 + overscan | AT-03 | P1 | 7298 词滚动流畅；行高不一致不错位；内存稳定 |
| AT-05 | 词卡 morph 转场（grid 点击 FLIP） | AT-03 | P1 | 插画放大过渡到词卡，无闪烁；list/galaxy 仍走普通弹层 |
| AT-06 | 星图视图与独立 `feature_galaxy` 合并：把 `feature_galaxy` 作为 Atlas 的 galaxy 视图接入，供宿主移除独立 `GalaxyRoute`（与 NAV-01/GAL-01 联动） | AT-03、NAV-01 | P0 | 线上导航五项无独立星图 tab；第 3 位替换为书房后，图鉴内仍有「星图视图」且可 focus 搜索结果 |

### 6.2 Books 全新模块任务链

| ID | 描述 | 依赖 | 优先级 | 验收标准 |
| --- | --- | --- | --- | --- |
| BK-01 | core：Books 领域 freezed 模型 + 严格校验 DTO 规则 | 无 | P0 | 按 §2.2/§2.3 schema 建模；非法 `wt/zwt` 降级；`words` 等级 0..3 |
| BK-02 | core/ports：新增 `BooksSource` + `BooksStore` 端口 | BK-01 | P0 | 端口签名与 §4.3 一致；不依赖 Flutter |
| BK-03 | network：`BooksApi`/`RemoteBooksSource`，含缓存、404 语义、HTML 兜底 | BK-02 | P0 | `books/index.json`、ch-n、scenes 可加载；404 抛正确异常；二次请求命中缓存 |
| BK-04 | storage：`LocalBooksStore`，两套 key、严格校验、导入导出、跨隔离区同步 | BK-02 | P0 | 按 §2.6 schema 落盘；损坏数据回落默认；`pct>=0.9` 标记已读 |
| BK-05 | `feature_books` 包骨架、路由、DI、阅读页 tab 接入 | BK-02,BK-03,BK-04 | P0 | 能从阅读页进入空书架/书架；两端宿主可编译 |
| BK-06 | 书架 UI：书目卡片、封面 srcSet、首句、继续阅读/开始阅读、即将上架 8 本 | BK-05 | P0 | 与线上文案一致；8 本占位点击提示；空态文案正确 |
| BK-07 | 书详情 + 章节星图 + 书签列表 | BK-06 | P1 | 27 星站显示已读/当前；书签可跳转/删除；日期本地化 |
| BK-08 | 章节加载页：错误态/重试/骨架屏/`?p=` 深链定位 | BK-03,BK-05 | P0 | 404 文案正确；`?p=` 滚动到段；重试可用 |
| BK-09 | 阅读器骨架：顶栏、题图、章头、正文容器、进度条、章末 | BK-08 | P0 | 罗马章号、分钟、版权说明、章末导航齐全 |
| BK-10 | 段落渲染：句级 span、词级按钮、中英对照、smallcaps、标点粘连 | BK-09 | P0 | en/bi/zh 三模式正确；句 id 可被朗读定位；词按钮可点 |
| BK-11 | 点词查义弹层：词库查询/原形/英美发音/IPA/收藏/查看词卡/继续朗读 | BK-10, AT-01 | P0 | 全部文案与 §2.5.3 一致；查不到/发音失败有兜底 |
| BK-12 | 阅读设置弹层：方式/字号5档/行距3档/雅思高亮/速度/语言/环境声 | BK-09,BK-04 | P0 | 设置即时生效并持久化；环境声依赖 sfx；改速提示正确 |
| BK-13 | 朗读引擎：队列构建、HEAD 探测、PCM 裁句、变速、英美、逐句状态 | BK-10,BK-12 | P0 | 能逐句播放；速度 0.8/1/1.2；失败文案与状态机一致 |
| BK-14 | 底部播放器 + 键盘快捷键 + 自动滚动 + 回到朗读位置 | BK-13 | P0 | 空格/←/→ 生效；当前句高亮；4s 冷却滚动 |
| BK-15 | 全屏聆听模式：karaoke 逐词、scenes 插画、粒子 mood、动态插画开关 | BK-13 | P1 | 7 种 mood；reduce motion 降级；Esc/空格/←/→ 生效 |
| BK-16 | 滚动进度/已读判定/书签/恢复位置（700ms 防抖 + 生命周期 flush） | BK-04,BK-09 | P0 | 进度可恢复；≥90% 标记已读；书签文案正确；不可保存时有提示 |
| BK-17 | 章末雅思词表（≤24，等级降序）+ 下一章/完结/返回星图 | BK-10,BK-16 | P1 | 词表顺序与标签与线上一致；末章文案正确 |
| BK-18 | 缓存与 prefetch：相邻章预取、封面/音频 LRU、内存上限 | BK-03,BK-08 | P2 | 切章无白屏；缓存有上限；断网可续读已缓存章 |
| BK-19 | 平台适配：移动抽屉/桌面气泡、桌面键盘、音频会话、窗口尺寸 | BK-09,BK-14 | P1 | 两端交互与 §5.5 一致 |
| BK-20 | 备份集成：Books 状态并入导出/导入 + 版本兼容 | BK-04 | P1 | 备份含两套状态；旧备份可导入；损坏字段回落 |
| BK-21 | 可访问性/埋点/降级：ARIA、语义标签、无音频/减少动效 | BK-14,BK-15 | P2 | 关键控件有 aria；无音频仍可阅读；埋点事件与线上字段对齐 |

**任务总数：27**（Atlas 6 + Books 21）。

**建议交付顺序**：BK-01→02→03→04→05→06→08→09→10→11→12→13→14→16（最小可读闭环）→ 07→15→17→19→20 → 18→21，AT 任务可并行穿插。

### 6.3 路由契约（供宿主 shell / NAV-01 / GAL-01 对齐）

> 证据：线上导航五项为 today / atlas / **read（书房）** / practice / me，**没有独立星图 tab**（`index-DcKz1XwR.js` 的 `zy`）。当前 Flutter 第 3 位 `GalaxyRoute` 应替换为书房路由。

| 路由 ID（auto_route） | path | 页面 | 归属任务 | 说明 |
| --- | --- | --- | --- | --- |
| `ReadRoute` | `/read` | 宿主级壳：`BooksReadingTabs`（短文 / 原版书）+ 子页 | NAV-01（宿主） | **第 3 位 tab**，替代 `GalaxyRoute`；query `tab=short|books` |
| `BooksRoute` | `/read?tab=books`（`BooksRoute` 本身 path `/read`，由 `tab` 区分） | `BooksShelfPage` | BK-05（本模块） | 书架；「原版书」tab 内容 |
| `ShortReadRoute` | `/read?tab=short` | 短文列表页 | research-practice-reading | 「短文」tab 内容，与本模块同壳 |
| `BookDetailRoute` | `/books/:id` | `BookDetailPage` | BK-07 | 书详情 + 章节星图 + 书签列表 |
| `ChapterRoute` | `/books/:id/:n` | `ChapterPage` | BK-08/BK-09 | 阅读器；query `p=<pid>` 为段落深链 |
| `GalaxyRoute` | — | `feature_galaxy` 改为 Atlas 内 galaxy 视图 | AT-06 / GAL-01 | 不再作为一级 tab，由 `atlas?view=galaxy` 进入 |

**对外接口约定**：

- 宿主 `routes.dart` 只需把 `BooksRoute` / `BookDetailRoute` / `ChapterRoute` 三个 `PageRouteInfo` 子类包进 `ReadRoute` 壳；`feature_books` 不依赖宿主。
- `BooksRoute` 接受可选 `tab` query；shell 切 tab 时更新 query 而非重建栈。
- `ChapterRoute` 的 `p` 参数与线上 `?p=<pid>` 一致，BK-08 负责滚动定位。
- NAV-01 在移除 `GalaxyRoute` 前，需 AT-06 先把 `feature_galaxy` 接入 Atlas 的 galaxy 视图；GAL-01 负责星图能力搬迁后的拾取/聚焦语义。
- 环境音开关由 BK-12（阅读设置弹层）承接；ME-12 只保留 `sfx` 总开关与音量，依赖 BK-04/BK-12。

---

## 7. 待确认问题

1. **数据可得性与版权**：逐项验证结果见 §2.7。`books/index.json`、27 章 `ch-n.json`、英/中音频、封面、题图、`scenes.json` 均实测公开 200；但线上《小王子》是**真实新译演绎作品**（`credit: 据法文原作 · 本站新译`，见 `docs/decisions/licensing.md` §2.1 更正——早期「原创占位」结论系误读 fixture 死代码，已作废）。**结论：技术上可得，但内容受著作权保护，正式商用/上架前必须完成翻译权授权链与分发地域的法务确认**。《老人与海》原著仍在版权期；8 本其余名著原著多已公有领域，但现成译本各有独立版权。详见 `docs/decisions/licensing.md`。
2. **是否纳入 core 端口**：建议 `BooksSource`/`BooksStore` 都放 `core/ports.dart`（与 `AtlasSource`/`ProgressStore` 同级），便于 DI 与备份统一；若担心 core 膨胀，可退而把端口放 `feature_books` 内部，但会牺牲可测试性与替换实现的能力。
3. **进度模型合并**：线上 books 状态独立于 `Progress`。Flutter 侧是「并入 `Progress` 新增字段（备份统一，但要处理版本兼容）」还是「独立 SharedPreferences key（贴近线上，备份需单独处理）」？建议并入并在 `Progress.version` 递增时做迁移。
4. **导航形态（证据已明确）**：线上第 3 位 tab 是 `read/书房`，Books 作为「阅读」页的 `原版书` tab；Flutter 侧由 `ReadRoute` 替代 `GalaxyRoute`（见 §6.3）。剩余待确认：短文 tab 与书房 tab 的默认落点（建议默认 `books`）。
5. **星图去留（证据已明确）**：线上无独立星图 tab，星图是 Atlas 的 `星图视图`（`word-atlas:view=galaxy`，搜索时 focus 指定词）。`feature_galaxy` 应并入 Atlas 视图（AT-06/GAL-01），不再占一级导航；原一级 tab 位让给书房。
6. **音频实现**：线上用 WebAudio 按 `t0/t1` 裁 WAV + 变速；Flutter 侧建议用 `just_waveform`/原生 `AVAudioEngine` 预裁或 `flutter_ffmpeg` 预处理为句级音频，避免运行时裁 PCM。是否接受新增原生依赖需确认。
7. **动态插画素材**：`scenes.json` 与 mood 粒子是线上体验的重要部分，但素材/授权未确认；若首版不做，BK-15 可降级为「静态题图 + 无粒子」，不影响主阅读链路。
8. **词卡跳转**：线上 `/preview.html` 提示「完整词卡由主站接入」；Flutter 侧确认跳 `showWordDetail` 即可，还是要复用学习页词卡？默认前者。
