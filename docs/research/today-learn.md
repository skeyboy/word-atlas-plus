# Today（今日）+ Learn（学习）模块：线上调研与设计文档

> 来源标注约定：`[Web:Today]` = 线上 `assets/Today-D0B8CGDx.js`；`[Web:Learn]` = 线上 `assets/Learn-C_79-UQI.js`；`[Web:Index]` = 主 bundle `assets/index-DcKz1XwR.js`；`[Local:path]` = 本仓库文件。

---

## 1. 线上 Today 调研

线上 Today 是"问候 → 主任务卡 → 一词 → 数据面板网格"的纵向叙事页，全部内容渲染于 `Fe` 组件 [Web:Today]。

### 1.1 问候区
- eyebrow：`{M}月{D}日 · 星期{X}`；标题按时段切换（`ve(hour)`）：
  - `<5` 晚上好、`<11` 早上好、`<14` 中午好、`<18` 下午好、其余 晚上好。`[Web:Today]`
- 样式：`display` 大标题 + `textWrap: balance/pretty`。

### 1.2 考试计划横幅（ExamBanner）
组件 `Jt`，四态 [Web:Today]：
| 状态 | 文案 / 行为 |
|---|---|
| 未设置 (`status==="none"`) | 入口按钮「**定下考试日期，每天学多少我来帮你算**」（CalendarHeart 图标）→ 打开设置弹层 |
| 已过 (`passed`) | 「考试已过去 N 天」+ 状态行；按钮「修改日期」「清除」 |
| 当天 (`today`) | 「今天考试 · {日期} · 目标 {targetBand}」+「祝你顺利！」+「考试当天，按自己的节奏完成。」 |
| 倒计时 | 「距离考试 N 天」（N 小于阈值时 label 变「冲刺周」、样式 `is-sprint`；落后于计划时 `is-behind`）；状态行：planAuto 时自动计划摘要，否则「当前按每天 {dailyNew} 个新词安排。冲刺周建议少学新词，多复习。」/「可开启自动计划，随考试日期调整。」；进度条（aria：「{范围} 已学 {seen} / {scope}」）+ 小字「{范围} 已学 a / b · 每天 n 个」 |

设置弹层 `ee`（Sheet）：标题「设置考试计划」、说明「按考试日期安排每日新词，考前预留复习时间。」、日期+目标分+自动计划开关（hint：「自动计划按考试日期调整每日新词。」/「关闭自动计划后，按固定数量安排新词。」）、「取消/保存」。`[Web:Today]`

与 Me 设置端的联动（证据来自 `Me-Byv4oynj.js`，详见 `docs/research/me-galaxy.md`）：
- `examDate/targetBand/planAuto` 三字段在 Me 的 `se()` 组件中设置；planAuto 开启后按考试日期与目标分**反推每日新词数**，并禁用「每日新词」手动滑块（线上范围 1–200，当前 Flutter 仅 5–50）。
- Me 端四态状态文案：「自动计划已开启，今天安排 N 个新词」/「设置考试日期后，自动计划才会生效」/「考试日期已过，现按固定数量安排新词」/「关闭自动计划后，按固定数量安排新词」。
- 对 Today 的影响：`todayPlan` 的 `fresh` 数量须读 `planAuto` 计算值；Journey 卡「再学 5 个新词」的 extra 逻辑同样会临时覆盖 planAuto（线上以 `{extra:5, planAuto:false, dailyNew: n+5}` 重建）。`[Web:Today]`

**自动计划反推公式**（线上 `ud`/`iS`/`X3`，[Web:Index] 主 bundle，可作 TL-22 验收标准）：
- 常量：最小每日新词 `aS=5`、上限 `_u=60`、考前预留/冲刺 `ug=7` 天；目标分→CEFR 上限 `sg(band)`：`band>=8→C2(idx5)、>=7→C1(idx4)、>=6→B1(idx3)、否则 A2(idx2)`。
- 范围统计：`scope` = cefr∈[startLevel, sg(band)] 的词数；`seen` = 其中已有 cards 的；`unseen = scope - seen`。
- `reserve = min(7, max(0, daysLeft))`；`learnDays = max(0, daysLeft - reserve)`（最后 ≤7 天只复习）。
- `need = ceil((unseen + doneToday) / learnDays)`（doneToday 计回，当日新词也算进度）。
- `daily = unseen==0 || learnDays==0 ? 0 : clamp(need, min 5, max 60)`。
- 状态判定：`unseen==0→done`；`learnDays==0→sprint`；`need>60` 或（近 7 天内有活动且 7 日平均日新词 pace < daily×0.6）`→behind`；否则 `ontrack`；`daysLeft==null→none`、`<0→passed`、`==0→today`。
- 生效值 `effectiveDailyNew`：`planAuto && examDate` 且状态非 passed/none → `plan.daily`，否则 `settings.dailyNew`。
- todayPlan 中的新词选取：planAuto 且未过期时，新词从「cefr∈[startLevel, sg(band)] 且未学（+话题过滤）」的词里取前 newLeft 个（非路径顺序）；非 planAuto 走路径式 `nextNew`（与当前 Flutter 一致）。分钟公式 `round(due*.25 + fresh*.9)` 与当前一致。
- 横幅附加文案：「自动计划尚未开启，当前按固定数量安排新词。」「这是本产品的选词建议，不是官方分数要求，也不代表达到目标分数。」「冲刺周：今天只复习，稳住已经点亮的星。」等。

### 1.3 Journey 主任务卡（核心区块）
- 背景：`starlight` 主题为 canvas 动画（灯亮开场 → 黄昏 → 星图点亮 ignite → 灯塔光束/萤火虫/水面闪光，`prefers-reduced-motion` 直接跳过；每日只播一次开场，key `word-atlas:reveal:hero`；IntersectionObserver/visibilitychange 控制播放暂停）；light 主题为静态 `hero.webp`。`[Web:Today]`
- 星图数据：从 `progress.cards` 计算 `states`（Dust/Learning/Known/Today 四态），`fresh` = 今日新点亮星按首次 seen 时间排序；最近 24 颗做 ignite 动画。鼠标 hover 找最近星 → `sky-ring` + `sky-tip`（「{word} · {zh}」或「今天要点亮 · {zh}」），点击跳词卡。`[Web:Today]`
- 三态文案（`journey-body`）：
  1. **会话未完成**：「本轮未完成」/「还剩 **N** 步」/「接着上次的位置继续学习。」（保存失败→「进度暂未保存，请重试保存或导出备份。」，未保存→「正在保存进度…」）
  2. **今日有任务**：「今日学习」/「复习 **N** · 新词 **M**」/「预计 {minutes} 分钟，先复习，再学新词。」
  3. **今日已完成**：「今日已完成」/「今天的学习已完成」/「可以休息，也可以再学几个新词。」
- starlight 附加：`sky-count`「你的夜空已点亮 N 颗星」/ 空态「学会一个词，天上就多一颗星。」
- **teaser**：今日新词缩略图最多 5 张 + 「今日新词」标签。`[Web:Today]`
- **CTA 逻辑**（优先级）：
  - 有未完成会话 → 「继续学习」
  - 今日任务 > 0 → 「开始学习」（进入前播 `start` 音效）
  - 今日完成但还有新词额度（`startLevel` 起点之后存在新词）→ 「**再学 5 个新词**」（以 `{extra:5, planAuto:false, dailyNew: 今日已学 n + 5}` 重建计划）
  - 完全无任务 → 「查看已学词卡」（跳 Atlas）
  - 辅助按钮：有复习且有新词时 → 「**只复习**」(`reviewOnly`)；空日 → 「打字与听写」（跳 Practice）
- **预取**：`[...due.slice(0,4), ...fresh.slice(0,6)]` 在 800ms 后批量预取词条 chunk。`[Web:Today]`

### 1.4 学习偏好入口（learning-preferences）
- 两个链接按钮：「从 {startLevel} 开始 · 调整」「{按难度学习 | 话题：{topic}} · 调整」。
- 话题耗尽提示：「当前话题在这个学习起点已没有新词。」+「接着学{下一话题}」或「调整学习起点」。
- 弹层：学习起点 / 学习路线（level | topic），说明「只影响之后安排的新词，已学词的复习和当前这一轮保持不变。」+「完成」。`[Web:Today]`

### 1.5 今日一词（WOTD）
- 选词：按日期 hash 从 `cefr>=2 且有图` 的词中取（无图则全库），同日稳定。`[Web:Today]`
- 内容：大图（starlight 带 reveal 点亮）、「今日一词」、可点词（跳词卡）、发音按钮（uk/us）、释义、「生成词汇卡」（懒加载 PosterSheet，canvas 生成海报下载）、例句（高亮目标词）+ 播放例句音频。`[Web:Today]`

### 1.6 today-grid 数据面板
1. **WOTD 卡**（见上）+ 星图小卡（variant today）。
2. **Streak 面板**：
   - 头部「这一周」+ 「连续 N 天」（有活动日才 `is-on`）。streak 口径：今天 `r>0` 从今天起算，否则从昨天；遇首个无记录日停止。`[Web:Today]`
   - 环形进度（112px, tone terra）：今日答题数 / 目标（目标 = 基础计划数 + `min(due, 60)`）；一周 7 柱（日一二三四五六），高度 `min(题数/40,1)`，title「{日期}：{N} 题」。
   - mini-stats：「已学 / 较熟悉 / 全部词汇」。`[Web:Today]`
3. **CEFR 学习路线**（path-panel）：「学习路线 · 入门到熟练」+ 图例「已学 / 较熟悉」；六站（入门/基础/进阶/中高级/高级/熟练），每站双进度（seen、mastered 占比）+「{seen}/{total}」+ 当前起点旗标；点击跳 Atlas 对应级别。
4. **话题磁贴**（topics-panel）：「按雅思话题查词」+「打开图鉴」；每个话题贴图 + 名称 + 「N 个词」，点击跳 Atlas 话题筛选。`[Web:Today]`
5. **Galaxy 入口卡**（galaxy-panel）：mini 星图 canvas，高亮今日新学词；「你的词汇星图」「已点亮 N 颗星」「还有 M 个词未学。金色标出今天新学的词。」/ 空态「每颗星代表一个词。完成首次答题后，对应的星会点亮。」；按钮「进入星图」。`[Web:Today]`

### 1.7 其他
- `AppPromo` 组件插在主卡下方。`[Web:Today]`
- 设置默认值（影响 Today 文案）：`dailyNew:10, startLevel:0, route:"level", routeTopic:"", theme:"starlight", sfx:true, spell:true, recall:true, examDate:"", targetBand:6.5, planAuto:false`。`[Web:Index]`

---

## 2. 线上 Learn 调研

### 2.1 会话生命周期
- 会话对象：`{id: "s{ts}-{uuid}", owner: tabUUID, practice?, started, steps, index, graded, newIds, reviewIds, pending?, finished?}`，owner 用于多标签页协同。`[Web:Index]`
- 构建（`p4`）：复习 = 指定 ids 或 `due.slice(0,120)`；新词每 5 个一组（先 intro 再乱序 quiz）；`recall` 开启且复习词题型为 picture 时降级为 meaning；practice 会话的步骤带 `retry` 标志且不改进度。`[Web:Index]`
- **进入页时**：无 session → 建会话；steps 为空 → 直接回 Today；对本轮出现的词 id 批量预取。`[Web:Learn]`
- **多标签冲突**：owner 是别的标签 → 页面渲染「本轮学习正在另一个页面进行 / 可以回到原页面，或移到这里继续 / 【在此页面继续】（takeSession）【返回今日】」。`[Web:Learn]`
- **词库变化失效**：session 校验失败（词不在库/步骤结构非法）→「本轮词卡已发生变化 / 无法继续原来的题目。可以重置本轮，已学词汇和历史成绩会保留。/【重置本轮并返回】【暂停学习，返回今日】」。`[Web:Learn]`

### 2.2 题目页布局（`Re`）
- header：暂停按钮（aria「暂停学习，返回今日」）、进度条（progressbar 0..len, value=index）、计数「{index+1} / {total}」、设置入口。
- 切步时 `window.scrollTo(instant)` 顶部复位。
- 加载态：三球骨架 `learning-card-loading`（role=status aria「正在加载词卡」）；加载失败：「这张词卡暂时没加载出来 / 进度还在这里。可以重试，也可以稍后继续。/【重新加载】【暂停学习，返回今日】」。`[Web:Learn]`

### 2.3 认识新词（intro 步）
- stage-label「认识新词」（dot-new）+ 词条卡（mode intro）+「继续」大按钮 + 键盘提示 `Enter 继续`。
- 键盘 Enter/Space 均可继续；点击时播 `flip` 音效（sfx 开且非 autoplay 时）。`[Web:Learn]`

### 2.4 四种题型（`We`）
stage-label 文案（`Te`）：meaning「选择词义」、picture「看图，补全这句话」、listen「听发音，选单词」、spell「拼出这个词」；重试题前缀「错词再练 · 」（dot-retry）。`[Web:Learn]`

| 题型 | 提示区 | 作答区 | 细节 |
|---|---|---|---|
| meaning | headword + 发音按钮（label 为「播放发音」或音标） | 4 选项（中文，`options-zh`） | 选项带 `kbd` 序号 1–4 |
| picture | 图 + cloze 例句挖空（未答显示「　　」全角空格，已答显示答案）+ 答后中文译文 `cloze-zh` | 4 选项（英文单词） | recall 模式下降级为 meaning |
| listen | 普通播放（大号）+ **慢速播放**（rate 0.7，label「慢速播放」） | 4 选项（英文） | autoplay 设置时自动播 |
| spell | 图 + pos + 释义 + cloze-sm 例句挖空 + 发音；recall 模式只显示发音 | 字母槽 `slots` + 隐藏 input | 见下 |

- **选项反馈**：pending 后 class = `is-answer`（正确项）/`is-chosen`（错选项）/`is-dim`（其余），加勾/叉图标（`option-mark`）；quiz 根节点 `is-right/is-wrong`。
- **拼写题**：逐字母槽（`slot-space` 空格槽、`is-filled`、`is-caret` 光标、判分后 `is-ok/is-bad` 且错时显示答案字母）；隐藏 input 收集（`autoCapitalize:off autoCorrect:off spellCheck:false enterKeyHint:done`，aria「输入拼写，共 N 个字符」，长度限 len+6）；按钮「**显示字母提示**」（提示数从 0 递增至 len-1，已有输入会强制对齐提示前缀）与「**检查答案 Enter**」；判分用归一化比较。`[Web:Learn]`
- **计时**：每步独立的 `Ee()` 秒表（ready/elapsed，秒）；评分换算 `v4`：`!correct→Again`；hint→Hard；慢阈值 spell 20000ms/其余 9000ms → Hard；spell 快于 6000ms → Easy；否则 Good。**与 Flutter `gradeFor` 完全一致** `[Local:packages/core/lib/src/study/session.dart:178]`。
- **庆祝动画**：答对时从选项/spell 槽元素中心触发粒子：light 主题 burst 粒子、starlight 主题 canvas 流星（`prefers-reduced-motion` 跳过）；答错不播。`[Web:Learn]`
- **音效**：correct / wrong（`sfx && !autoplay` 才播）。`[Web:Learn]`

### 2.5 主动回忆（recall）
- `settings.recall && reviewIds.includes(id)` 时启用（默认开）：
  - 题面先显示 headword + 发音（picture → meaning），stage-label「先回想这个词的意思」；
  - 「开始作答」按钮揭示题目（`learn-recall-reveal`），键盘 Enter 触发。`[Web:Learn]`

### 2.6 键盘（`useKeys`）
- window 级 keydown：忽略 defaultPrevented / meta|ctrl|alt / repeat；忽略 modal 内焦点、INPUT/TEXTAREA（readOnly 的 Enter 除外）、BUTTON 上的 Enter/Space。
- 映射：数字 `1-4` 选选项（spell 题无）；pending 时 `Enter/Space` = 下一题；recall 未揭示时 `Enter` = 揭示/开始作答；intro = `Enter/Space` 继续。`[Web:Learn]`

### 2.7 反馈卡（`Pe`，pending 时渲染）
- `feedback is-right/is-wrong`（role=status），自动 `scrollIntoView(nearest)` 且主按钮聚焦（preventScroll）。
- 内容：缩略图、「答对了」/「这次没答对，看看词义再试」、词 + 音标 + 自动播放发音、前 2 条词义（pos + zh）、例句（高亮词）+ 中文 + 播放例句；「继续」按钮（答对 btn-sage / 答错 btn-terra）。`[Web:Learn]`

### 2.8 总结页（`qe`）
- 进入播 `complete` 音效。
- 星空卡：mini galaxy（highlight 本轮词 + ignite 点亮动画：今日星逐一点亮，约 1400ms + k*180ms，配语音 `voice-galaxy-lit.mp3`）+「本轮学练 N 个词」/ practice:「本轮练习 N 个错词」。mini 模式（autoRotate 0.06、无交互）可直接嵌入总结页。（证据来自 `Galaxy-CUEsijSP.js` / 参考 `Galaxy.tsx:127-168`，详见 `docs/research/me-galaxy.md`）
- 标题「本轮完成」（eyebrow「学习记录」/「错词再练」）；环形**首次正确率**（>=60 sage，否则 terra）+ dl：「新词 n」「复习/练习 m」「用时 x 分钟」（`(finished-started)/60000`）。
- 本轮词列表：图 + 词 + zh，答错标 `is-wrong`；图片带 reveal 点亮动画（delay 500+i*90）。
- 说明：「已根据作答情况安排下次复习。答错的词会更早复习。」/ practice:「这次只练习错词，不改变学习状态、复习安排或首次正确率。」
- 操作：答错词 > 0 →「再练 N 个错词」（以错词 ids + `practice:true` 新建会话，`data-qa=learn-summary-retry`）；非 practice →「分享学习卡」（canvas 1080×1350：最多 9 词缩略图网格 + 日期 + 「本轮学习 N 个词」+ 首次正确率 + 新词/复习/错误数 + 品牌「词光 · Word Atlas / 一词一画，学在语境里」，失败 toast「学习卡生成失败，请重试」）；「返回今日」（自动聚焦）。`[Web:Learn]`

---

## 3. 当前实现对照表

### 3.1 Today
| 能力 | 线上 | 当前 | 差距 |
|---|---|---|---|
| 时段问候 | 5 段切换 + 日期 eyebrow | 固定 `t.today.greeting` [Local:today_page.dart:29] | 缺 |
| 考试计划横幅+设置 | 四态横幅 + Sheet | 无 | 缺 |
| Journey 主卡（三态 + 预计分钟） | 有，含保存状态提示 | 有"开始/继续 + 剩余步数"近似，但无三态文案与分钟预估展示（分钟有） | 部分 |
| 只复习 / 再学 5 个新词 / 空态引导 | 有 3 种 CTA | 仅单一开始按钮 [Local:today_page.dart:60-78] | 缺 |
| 今日新词 teaser | 缩略图 5 张 | 无 | 缺 |
| 学习偏好入口（起点/路线） | 有链接+弹层 | 无（起点在 Me 设置） | 缺 |
| 今日一词卡 | 图/发音/例句/词汇卡 | 无 | 缺 |
| Streak 面板（周柱状+今日答题环形） | 有 | 仅 streak 数字 StatCard | 缺 |
| CEFR 学习路线面板 | 六站双进度 | 无 | 缺 |
| 话题磁贴 | 有 | 无 | 缺 |
| Galaxy 入口卡 | 有 | 无 | 缺 |
| 预取词条 | Today 800ms 预取 10 个 | 无（Learn 仅当前词加载）[Local:learn_controller.dart:263] | 缺 |
| 星图 hero canvas / sky tooltip | starlight 主题 | 无 | 缺（可后置） |
| 开场每日一次（localStorage） | 有 | 无 | 缺 |
| 连续天数口径 | 今天未学从昨天起算 | 一致 [Local:today_controller.dart:93-109] | 一致 |
| recentMistakes | 线上无此面板（错词走总结页再练） | TodayState.recentMistakes 无人用 [Local:today_controller.dart:30] | **当前多余** |

### 3.2 Learn
| 能力 | 线上 | 当前 | 差距 |
|---|---|---|---|
| 四题型 + 干扰项 | 一致 | 一致 [Local:session.dart:65-117] | 一致 |
| 新词 5 组 intro+乱序 quiz | 一致 | 一致 [Local:session.dart:155-165] | 一致 |
| 评分换算阈值 | 一致 | 一致 [Local:session.dart:178-186] | 一致 |
| 错词 retry（index+4，≤2 次，换题型） | 一致（practice 会话 retry 标志） | 一致 [Local:learn_controller.dart:452-483] | 一致 |
| 键盘 1-4 / Enter / Space | 有（useKeys） | 无 [Local:learn_page.dart] | 缺 |
| 主动回忆 recall | 有（picture→meaning 降级） | 无 | 缺 |
| 选项 kbd 序号 + is-answer/is-chosen/is-dim | 有 | 只有背景色标记，无序号/叉勾图标 | 缺 |
| 拼写字母槽 slots | 有 | 普通 TextField [Local:learn_page.dart:498-549] | 缺 |
| 慢速播放 | rate 0.7 | 无（有 UK/US/EX 多按钮） | 缺 |
| 庆祝粒子/流星 | 有 | 无 | 缺 |
| 音效 sfx | correct/wrong/start/flip/complete | 无 | 缺 |
| 反馈卡（词义+例句+发音+继续） | 有 | 仅一行 正确/错误 文本 + 部分发音 [Local:learn_page.dart:228-249] | 缺 |
| 总结页（正确率环/用时/错词再练/分享卡/点亮列表） | 有 | 极简完成页（accuracy + 确认）[Local:learn_page.dart:387-408] | 缺 |
| 会话失效/多标签 owner | 有 | 无（多端同步后可能冲突） | 缺 |
| 首次正确率口径 | r/c 仅计首次作答（`store/store.ts:24-25`） | 一致：`!graded.containsKey && !retry` 才计入 [Local:learn_controller.dart:412]，sessionStats 与 days 回写一致 | 一致（差异仅 Me 页标签与空态文案，见 me-galaxy.md） |
| 手动选评分（Again/Hard/Good/Easy + 间隔预览） | **无**（自动评分提交） | 有 [Local:learn_page.dart:251-288] | **当前多余**（与线上交互模型冲突，见 §7） |
| 加载失败重试 UI | 有 | 无 | 缺 |
| 预取 | 进入页面批量预取 | 无 | 缺 |

---

## 4. 模块内部架构设计

### 4.1 分层与文件
```
feature_today/
  today_controller.dart   // TodayState + 计划/统计计算（riverpod）
  today_page.dart         // 纯 UI，组合各 section widget
  widgets/（建议拆分）
    journey_card.dart     // 三态主卡 + CTA
    exam_banner.dart      // 考试计划横幅 + Sheet
    wotd_card.dart        // 今日一词
    streak_panel.dart     // 周柱状 + 环形进度 + mini-stats
    cefr_path_panel.dart  // CEFR 六站
    topic_tiles.dart      // 话题磁贴
    galaxy_entry.dart     // 星图入口
feature_learn/
  learn_controller.dart   // 会话推进/评分/记账（现状保留）
  learn_page.dart         // 题目路由壳 + 状态机分发
  learn_keyboard.dart     // 键盘映射（Focus + KeyEvent，PC 生效）
  widgets/
    quiz_stage.dart       // 四题型 prompt + options + spell slots
    recall_gate.dart      // recall 揭示层
    feedback_card.dart    // 答题反馈卡
    summary_page.dart     // 总结页
    spell_slots.dart      // 字母槽输入
core/
  study/session.dart      // todayPlan/buildSession/gradeFor（已达标，仅扩展 extra 额度与 reviewOnly 语义）
```

### 4.2 状态模型（关键调整）
- `TodayState` 增加：
  - `todayAnswered`（今日答题数，用于环形进度）、`answeredTarget`（= 基础计划 + min(due,60)）；
  - `weekBars`（7 天 `DayStat.r` 列表，供周柱状图）；
  - `canAddFive`（今日计划已完成但 `startLevel` 起点之后仍有新词）；
  - `wotdId`（日期 hash 选词，选词规则进 `StudySessionService.wordOfTheDay(refs, dayKey)`，cefr>=2 且有图优先）；
  - `resume` 三态细化：`none / resumable / doneButExtra / clear`（驱动 Journey 卡三态 + CTA）。
- `TodayController.startSession({reviewOnly, extra})`：扩展现有 `pendingLearnIds` 通道，`extra` 时以 `dailyNew = today.n + extra` 生成计划；`reviewOnly` 只传 due ids。
- `LearnState` 增加：`recallPending`（recall 揭示前）、`pendingResult`（已答未评分）、`prefetched entries` 批量缓存、`sfx` 开关读取自 settings。
- Learn 结束态不再弹"手动评分"，由 controller 在 `select/submitSpell` 时直接按 `gradeFor` 提交（见 §7 待确认）。

### 4.3 数据流
1. Today build：`atlasSource.loadWordRefs/loadIndex` + `progressStore` → `StudySessionService.todayPlan` → TodayState（现流程不变，增量字段本地计算）。
2. Today → Learn：`pendingLearnIdsProvider.set(plan|reviewOnly|extra ids)` → `context.router.pushPath('/Learn')`（现流程保留 [Local:today_page.dart:60-68]）。
3. Learn build：空 key → 恢复 `Progress.session`；有 ids → `buildSession` 并持久化（现流程 [Local:learn_controller.dart:138-167]）。
4. 作答：UI → `controller.select/submitSpell` → 记 pendingResult + 反馈卡 → `controller.rate(gradeFor)`（自动）→ FSRS 更新 + 统计 + retry 插入 → `_commit` 持久化。
5. 预取：Today data 后 800ms 预取 due 前 4 + fresh 前 6；Learn build 时对本轮全部 id 预取（复用 `pending_learn_ids` 之外的 chunk 缓存，建议在 `AtlasSource` 上加 `prefetchEntries(ids)`，结果放 controller 内 `Map<String,WordEntry>`）。

### 4.4 与 core / ui_kit 的接口
- `StudySessionService`：新增 `wordOfTheDay`、`addExtraNew(progress, settings, extra)`；`todayPlan` 语义不变。
- `FsrsScheduler`：`preview` 保留（若保留专家评分模式）。
- `ui_kit`：复用 `SectionHeader / StatCard / ContentWidth`；建议新增 `RingProgress`（streak/正确率环形）、`BarWeek`（周柱状）为通用组件，Practice/Me 可复用。
- 音效：建议 core 加 `SfxPlayer`（与 autoplay/sfx 设置联动），Learn 与 Today（start）共用。

---

## 5. 交互设计

### 5.1 Today 用户流程
```
进入 Today
├─ 有未完成会话 → Journey 卡「继续学习」→ Learn（恢复 session）
├─ 今日有任务 → 「开始学习」（先复习后新词，预计分钟展示）
│    └─ 辅助「只复习」→ reviewOnly 会话
├─ 今日完成但可加学 → 「再学 5 个新词」→ extra=5 会话
└─ 完全无任务 → 「查看已学词卡」→ Atlas；「打字与听写」→ Practice（刷新日场景）
```

### 5.2 Learn 状态机（单步）
```
step = intro   → 展示词卡 → (Enter/Space/按钮) → next()
step = quiz
  recall? → recallPending（显示词+发音，「开始作答」Enter 揭示）
  作答中：
    choice: select(optionId) → pendingResult{correct}
    spell : submitSpell(v)   → pendingResult{correct}
  pendingResult → 反馈卡（自动评分 gradeFor 已提交 FSRS）
    → (Enter/Space/继续) → rate 提交 → next()（答错已在 rate 中插入 retry）
  → index >= len → 总结页 →「返回今日」pop /「再练错词」新会话
```
- 平台差异：
  - **PC/桌面**（宽度 > 800 或物理键盘）：启用 1–4 数字选择、Enter 提交/下一题、Space 等价 Enter；选项上渲染 kbd 序号。
  - **移动**：隐藏 kbd 序号与键盘提示；所有动作用触摸；spell 题弹出系统键盘（输入框保持焦点）。
- 动效（按优先级）：
  1. P0：选项 is-answer/is-chosen/is-dim 状态色 + 勾叉图标（纯样式，无粒子）。
  2. P1：答对粒子庆祝（移动端用简单 scale/burst；桌面可选 canvas 流星，reduced-motion 跳过）。
  3. P1：反馈卡入场（slide+fade，答对 sage / 答错 terra 色调）。
  4. P2：总结页词列表点亮 reveal（delay 递增）。
- 音效：correct/wrong（作答）、complete（总结）、start（Today 开始）——均受 `settings.sfx && !autoplay` 约束。

### 5.3 会话健壮性
- 断点续学：现状已支持（Progress.session 持久化 + 空 key 恢复）。
- 词库更新导致 session 失效：build 时校验 steps 中 id 是否都在 `byId`，失败 → 失效页（「重置本轮并返回 / 暂停学习，返回今日」）。
- 多端（手机/桌面同时）冲突：本期 Flutter 端不做 owner 仲裁，仅在文档记录为后续项。

---

## 6. 功能开发任务拆分

| 任务ID | 任务描述 | 依赖 | 优先级 | 验收标准 |
|---|---|---|---|---|
| TL-01 | Learn 键盘支持：Focus 系统监听 1-4 选选项、Enter/Space 下一题与揭示，桌面端选项显示 kbd 序号，移动端隐藏 | 无 | P0 | 桌面全流程可纯键盘完成；输入法/spell 输入时不误触 |
| TL-02 | Learn 反馈卡：revealed 后渲染反馈卡（词+音标+发音+前2词义+例句+中文+播放例句），答对 sage/答错 terra，聚焦「继续」 | 无 | P0 | 四题型均出反馈卡；例句发音可播；替换现有文本行反馈 |
| TL-03 | Learn 自动评分闭环：作答即按 gradeFor 提交 FSRS 与统计，移除 4 按钮手动评分（保留 preview 展示可选） | 无 | P0 | 答题后无需二次评分即可前进；FSRS/统计回写与现口径一致 |
| TL-04 | Learn 选项反馈样式：is-answer/is-chosen/is-dim + 勾叉图标 + 整题 is-right/is-wrong | TL-03 | P0 | 视觉状态四态正确；答对/答错颜色区分 |
| TL-05 | Learn 拼写字母槽：slots 视觉（光标/填充/判定 ok-bad/答案揭示）、归一化比较、字母提示递增、隐藏 input 收集 | 无 | P0 | 错拼显示答案字母；提示最多 len-1；空格槽正确渲染 |
| TL-06 | Learn 慢速播放按钮（rate≈0.7）与 listen 题自动播放（settings.autoplay） | 无 | P1 | 慢速可播；autoplay 开启时进题即播 |
| TL-07 | Learn 音效：correct/wrong/complete/start/flip，受 sfx&&!autoplay 约束 | core SfxPlayer | P1 | 设置开关生效；不打断音频播放 |
| TL-08 | Learn 庆祝动效：答对粒子（移动端轻量 burst；reduced-motion/关闭动效跳过） | TL-04 | P1 | 答对触发、答错不触发；性能无明显掉帧 |
| TL-09 | Learn 总结页：首次正确率环形、新词/复习/用时、本轮词列表（错题标红）、说明文案、「返回今日」 | TL-03 | P1 | 数据与会话一致；错词再练可进 practice 会话 |
| TL-10 | Learn 总结页「再练 N 个错词」：错词 ids + practice 会话（retry 标志，不改进度），总结页注明不改状态 | TL-09 | P1 | practice 会话完成后 cards/days 无变化 |
| TL-11 | Learn 会话失效处理：build 校验 steps⊆byId，失效页（重置本轮并返回/暂停返回） | 无 | P1 | 词库变更后旧会话不崩溃，可重置 |
| TL-12 | Learn 预取：build 后批量加载本轮词条（分 chunk 并发），消除逐题加载空白 | 无 | P1 | 全程无「正在加载词卡」骨架出现（常规网络下） |
| TL-13 | Learn 加载失败重试 UI：词条加载失败的错误卡（重新加载/暂停返回） | TL-12 | P2 | 断网可重试；进度不丢 |
| TL-14 | Learn recall 主动回忆：复习词先显示词+发音，「开始作答」揭示；picture 降级 meaning；settings.recall 控制 | TL-03 | P1 | 复习词默认先回想；关闭 recall 行为与现状一致 |
| TL-15 | Today Journey 卡三态重构：本轮未完成/今日学习(复习N·新词M+预计分钟)/今日已完成 三态文案与 CTA（继续学习/开始学习/查看已学词卡） | 无 | P1 | 三态文案与数据一致；CTA 跳转正确 |
| TL-16 | Today「只复习」与「再学 5 个新词」CTA：reviewOnly 会话；extra=5 重建计划（dailyNew=今日已学+5） | TL-15, core 扩展 | P1 | 只复习不出新词；加学后今日新词计数正确累加 |
| TL-17 | Today 时段问候 + 日期 eyebrow（5 段问候） | 无 | P1 | 各时段文案正确，随时间刷新 |
| TL-18 | Today Streak 面板：周柱状（7 天 r 值）+ 今日答题环形（目标=计划+min(due,60)）+ mini-stats（已学/较熟悉/全部词汇） | ui_kit RingProgress | P1 | 数据与 Progress.days 一致；今日柱高亮 |
| TL-19 | Today 今日一词卡：日期 hash 选词（cefr>=2 优先有图）、图+词+发音+释义+例句播放 | 无 | P1 | 同日稳定；点击词可跳词卡 |
| TL-20 | Today CEFR 学习路线面板：六站 seen/mastered 双进度、起点旗标、点击跳 Atlas 级别 | 无 | P2 | 与 Atlas 数据一致 |
| TL-21 | Today 话题磁贴 + Galaxy 入口卡 | 无 | P2 | 跳转 Atlas 对应话题/星图 |
| TL-22 | Today 考试计划横幅 + 设置 Sheet（examDate/targetBand/planAuto），settings 需扩展字段 | 无 | P2 | 四态横幅正确；设置持久化 |
| TL-23 | Today 学习偏好入口（起点/路线/话题 调整弹层） | settings 扩展 route/routeTopic | P2 | 改起点只影响后续新词 |
| TL-24 | Today 预取：data 后 800ms 预取 due(4)+fresh(6) | TL-12 同款 prefetch | P2 | 进入 Learn 首帧即有词条 |
| TL-25 | Today teaser 今日新词缩略图（≤5 张） | 无 | P2 | 图片加载失败降级 |
| TL-26 | starlight hero canvas 开场 + sky 星点交互（每日一次开场、hover/点词） | 美术资源 | P2 | reduced-motion 跳过；每日只播一次 |
| TL-27 | 移除 Today 未用的 recentMistakes 字段（或接入错词入口） | 无 | P2 | 无死代码 |
| TL-28 | core 扩展：StudySessionService.wordOfTheDay / addExtraNew / reviewOnly ids 语义、SfxPlayer | 无 | P1 | 单测覆盖选词稳定性与 extra 计算 |

依赖说明：TL-28 为多个 Today 任务的公共底座；TL-03 是 Learn 交互闭环的前置；TL-12/24 共用同一预取能力。

---

## 7. 待确认问题

1. **手动评分 vs 自动评分**：线上是全自动评分（gradeFor），当前 Flutter 端暴露 Again/Hard/Good/Easy 四按钮（含 FSRS 间隔预览）。建议移动端默认自动（TL-03），是否保留「专家模式」开关？还是彻底移除以对齐线上？
2. **UK/US/EX 多发音按钮**：当前端有三种口音/例句按钮；线上仅单一发音 + 慢速。移动端保留哪个形态？建议：单发音按钮（按 accent）+ 慢速，intro 例外保留例句发音。
3. **星图 hero canvas**：Web 用 canvas 逐帧渲染场景，Flutter 需 CustomPainter 重写或降级为静态图 + 轻量粒子。是否本期投入（TL-26 定 P2 是否够）？
4. **分享学习卡**：依赖图片合成与系统分享，涉及新依赖（canvas→image）。是否纳入本期？
5. **多标签/多端会话 owner**：Web 用 tab uuid 仲裁；Flutter 多设备同步场景是否需要等价机制？
6. **考试计划（examDate/targetBand/planAuto）**：属于 Me 设置还是 Today 模块状态？数据模型需在 Progress/settings 扩展，需产品确认是否为 Flutter 版目标功能。注意其联动面：Me 端禁用手动 dailyNew 滑块（线上范围 1–200）、Today 计划数与「再学 5 个新词」extra 逻辑均受其影响（见 §1.2 末尾）。
7. **话题路线（route:"topic"）**：当前 `StudySessionService.nextNew` 仅支持按 level；话题路线需要按 topic 过滤取新词，是否随 TL-23 一起实现？
8. **recall 的 spell 题慢速**：线上 recall 模式 spell 题只保留发音提示；Flutter spell prompt 当前展示中文释义，是否也改成 recall 先给发音再作答？
9. **总结页 ignite 星图与语音**：Learn 总结页的 mini 星图（TL-09）是否与 Me/Galaxy 模块共用同一 Galaxy 渲染组件（对齐 me-galaxy.md 的 GAL-05）？ignite 点亮语音 `voice-galaxy-lit.mp3` 是否纳入 TL-07 音效体系？
10. **dailyNew 滑块范围**：线上 1–200，当前 Flutter 5–50（Me 端）；若对齐考试自动计划（TL-22）需同步放宽，涉及 TL-28 的 settings 扩展。

---

## 附：证据文件
- 线上 chunk 本地缓存（分析用）：`/tmp/wa-research/{today,learn,index}.js`（今天构建 `Today-D0B8CGDx.js` / `Learn-C_79-UQI.js` / `index-DcKz1XwR.js`）。
