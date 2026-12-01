# D2 决策分析：Learn 手动评分四按钮 vs 线上自动评分

> 结论先行：**推荐方案 C（默认自动评分 + 可选专家模式）**，分两阶段交付——本期先落地与线上一致的全自动主流程（即方案 A 的全部内容）以解锁 TL-03 任务链，专家模式作为 P2 后置增强。经 team-lead 核实：`gradeFor` 本就是自动推荐主链路、四按钮仅是对推荐值的覆盖层，因此两阶段均**无需改动 FSRS 链路**。详见第 4 节。

---

## 1. 问题陈述与约束

### 1.1 待决策问题

线上产品 Learn 是**全自动评分**：作答后由 `gradeFor` 按计时与正确性自动提交 Again/Hard/Good/Easy，反馈卡上只有"继续"，没有手动四按钮（`docs/research/today-learn.md:115`、`:128-130`、`:182`）。当前 Flutter 实现则暴露**手动四按钮评分 + FSRS 间隔预览**：作答后展示四档按钮，用户点选才提交评分（`learn_page.dart:251-288`、`learn_controller.dart:397-450`）。需决策：对齐线上移除按钮、保留现状、还是折中。

### 1.2 关键事实（基于真实代码与任务文档）

| 事实 | 证据 |
|---|---|
| 线上评分规则 v4：`!correct→Again`；`hinted→Hard`；慢阈值 spell 20000ms / 其余 9000ms → Hard；spell 快于 6000ms → Easy；否则 Good | `today-learn.md:115`，标注"与 Flutter `gradeFor` 完全一致" |
| Flutter `gradeFor` 实现与上述逐字一致 | `packages/core/lib/src/study/session.dart:178-186` |
| 线上**无**手动四按钮；反馈卡只有"继续" | `today-learn.md:128-130`、`:182`（对照表标手动按钮"当前多余，与线上交互模型冲突"） |
| **评分主链路本就是自动的**：作答时 `_recommended()` 已调用 `gradeFor` 算出推荐评分（`learn_controller.dart:218`），`select`/`submitSpell`/`reveal` 把它记入 `recommendedGrade`；四按钮只是对推荐值的**覆盖层**（`:395` 注释"UI 可覆盖 gradeFor 的推荐值"），`rate(grade)` 用传入 grade 提交 FSRS/统计/mistakes/retry | `learn_controller.dart:217-218`、`:325-393`、`:395`、`:397-450` |
| 四按钮 UI 用 `preview[g]` **仅展示**四档间隔，推荐档高亮（`recommendedGrade == g`）；preview 不参与提交 | `learn_page.dart:184`、`:251-288` |
| `preview` 与 `review` 间隔完全一致（同一公式，含 fuzz 对齐） | `fsrs.dart:213-217`，测试 `fsrs_test.dart:62-68` |
| 任务文档已明确倾向：TL-03 为 P0 前置，要求"作答即按 gradeFor 提交，移除 4 按钮（保留 preview 展示可选）" | `today-learn.md:290`、`:317`；`:226`、`:232` 数据流已按自动闭环设计 |
| §7 明确把"手动 vs 自动"列为待确认，并提问是否保留"专家模式"开关 | `today-learn.md:323` |
| 用户偏好：重视 FSRS 评分能力与可解释性 | 项目记忆 / 任务说明 |
| 评分口径已有测试覆盖：`gradeFor` 四档 + `preview` 与 `review` 一致 | `verification.md:24`、`session_test.dart:100-107`、`fsrs_test.dart:62-68` |

### 1.3 约束

- 只读源码，唯一可写文件为本文档。
- **TL-03 是 Learn 交互闭环的前置**：TL-04（选项反馈样式）、TL-09（总结页）、TL-14（recall）均依赖它（`today-learn.md:290-301`、`:317`）。
- 评分口径必须与线上一致（阈值 9000/20000/2500/6000ms，见第 6.1 节的精确语义）。
- 决策交由 team-lead 拍板，本文给出明确推荐与可执行边界。

---

## 2. 三个候选方案

### 方案 A：纯移除按钮，全自动评分

**实现范围**
- `learn_controller.dart`：**评分计算零改动**——作答时 `recommendedGrade` 已由 `gradeFor` 自动算出（`learn_controller.dart:218`）。只需在作答后用该推荐值自动触发现有 `rate(grade)` 提交逻辑（FSRS `review`、session.graded、days、mistakes、retry 插入、`_commit` 全部原样复用）；"继续"按钮只做 `next()`。FSRS 链路不动，仅改变 `rate()` 的触发方与入参来源。
- `learn_page.dart`：删除 `:251-288` 四按钮与"选择下次复习间隔"文案；反馈区只展示对错/词义（配合 TL-02 反馈卡）。
- `core`：`gradeFor` 与 `fsrs.preview` 原样保留（算法能力不删，Learn 交互不再依赖 preview）。

**对用户的影响**：答题后看反馈、点继续即前进，零二次操作；无法覆盖算法评分；不展示四档间隔对比。主流程与线上**完全一致**。

### 方案 B：保留现状手动评分

**实现范围**：不改评分交互，跳过或降级 TL-03。

**对用户的影响**：维持四按钮 + 四档间隔预览 + 推荐档高亮，用户点击才提交。与线上交互模型**冲突**（`today-learn.md:182` 已标注"当前多余"）。

### 方案 C：默认自动评分 + 可选专家模式（推荐）

**实现范围**（主流程严格等于 A，专家模式为增量）
- 第一阶段（P0，本期）：完整实现方案 A 的主流程——作答后自动以已算好的 `recommendedGrade` 触发现有 `rate()`，移除主路径四按钮。
- 第二阶段（P2，后置）：`AppSettings` 新增 `expertRating: bool`（默认 `false`，纳入 TL-28 的 settings 扩展与持久化往返）；设置入口置于深层（Me/设置），文案标明"高级用户"。
- `learn_page.dart` 条件渲染：`expertRating == false` 走自动路径（反馈卡只读展示"本次已安排 X 后复习"的一行文案，提供可解释性）；`true` 时**原样恢复现有四按钮 + 四档 `preview` + 推荐高亮**——这部分 UI 代码不需重写，只加一个显隐开关。
- `learn_controller.dart`：评分主链路（`gradeFor` → `recommendedGrade` → `rate(grade)`）本就存在，两种模式**共用同一条链路**；区别仅是 `rate()` 入参来自自动推荐值还是用户点击覆盖值。FSRS/统计/retry 逻辑零改动。

**对用户的影响**：普通用户与线上一致；高级用户可覆盖评分、看到四档间隔，可解释性最强。默认路径**与线上一致**，专家模式是 opt-in 的产品超集。

---

## 3. 五维度对比表

| 维度 | A 纯移除全自动 | B 保留现状手动 | C 默认自动 + 专家模式 |
|---|---|---|---|
| **产品对齐** | 完全一致（线上既定事实） | 冲突：手动按钮被文档标为"当前多余" | 默认一致；专家模式为显式 opt-in 超集，不污染默认体验 |
| **算法正确性与用户可控** | `gradeFor` 客观推断（耗时/正确性/提示），避免误评；但无法纠正算法偏差，可控性低 | 用户自评更贴近真实记忆强度（符合 SRS 经典实践），但易误评、耗时判断不准 | 默认客观推断保证一致性与低负担；专家可纠正偏差，二者分层兼顾 |
| **实现风险** | **低**：评分计算本就自动（`learn_controller.dart:218`），只需让作答后自动以推荐值触发现有 `rate()`；FSRS/统计/retry/commit 逻辑全不动，仅回归触发时机 | 高：TL-03 无法交付，连带阻塞 TL-04/TL-09/TL-14，任务链断裂 | **低**：主流程同 A（零算法改动）；增量仅 1 个 settings 字段 + 四按钮显隐开关（现成 UI 原样保留），无需改 FSRS 链路；仅需管理双分支测试 |
| **与既有投入兼容** | 中：`gradeFor`/`preview` 保留，但四按钮 UI 与 `rate()` 覆盖能力被弃用，可解释性下降 | 高：完全保留现状 | 高：`preview`、`rate(int grade)` 覆盖能力、四按钮 UI 全部复用，用户偏好的 FSRS 可解释性得以保留 |
| **可测试性** | 高：单一路径，口径易对照线上 | 中：需额外验证用户覆盖值回写 | 高：默认路径与专家路径可分别用例化；阈值用例共用 |

> 说明：SRS 工程最佳实践本身推崇"用户自评记忆状态"（Anki/FSRS 标准交互），而本项目线上产品选择"用行为代理指标自动推断"以降低认知负担、避免误评。**纯算法视角 B 更"正统"，纯产品视角 A 更"对齐"；C 把两者放到不同层级，是该矛盾的最小代价解。**

---

## 4. 明确推荐结论

**推荐方案 C：默认自动评分 + 可选专家模式**，并明确分阶段，避免复杂度失控：

- **本期（P0，必达）**：交付方案 A 的全部内容——默认自动评分闭环、主路径移除四按钮，严格对齐线上，解锁 TL-03 及 TL-04/TL-09/TL-14。
- **后置（P2，可选增强）**：设置中提供"专家评分模式"开关，默认关闭；开启后恢复四按钮 + 四档间隔预览 + 手动覆盖评分。

**推荐理由**

1. **产品对齐是底线**：线上自动评分是既定事实（`today-learn.md:115/182`），默认主流程必须对齐；B 直接出局。
2. **用户偏好不可丢弃**：用户明确重视 FSRS 评分能力与可解释性。A 虽对齐，但把前期投入的四按钮/间隔预览能力完全删除，可解释性下降；C 通过 opt-in 通道保留，不必二选一。
3. **算法与产品的最佳实践分层**：默认用 `gradeFor` 的客观代理指标保证一致性与低负担；专家模式保留用户自评，满足高级用户对真实记忆强度的干预需求与 SRS 经典实践。
4. **实现成本极低（team-lead 已核实代码）**：评分主链路本就是自动的——`learn_controller.dart:218` 的 `_recommended()` 在作答时已调用 `gradeFor` 算出推荐评分，四按钮（`:395` 注释"UI 可覆盖 gradeFor 的推荐值"）只是**覆盖层**，`preview`（`learn_page.dart:184`）仅用于展示。因此 A/C 都**不必改 FSRS 链路**：默认自动只需用已算好的 `recommendedGrade` 触发现有 `rate()`，专家模式只需给现有四按钮加显隐开关。且 `gradeFor`/`preview`/`rate` 均已有测试覆盖（`verification.md:24`、`session_test.dart:100-107`、`fsrs_test.dart:62-68`）。
5. **不阻塞任务链**：C 的第一阶段就是 TL-03 要求的自动闭环，下游任务可照常推进；专家模式是独立后置任务，不影响 P0 交付节奏。

**明确否决 B**：与线上交互模型冲突，且会把 P0 前置 TL-03 变成"无法交付"，连带阻塞 TL-04/TL-09/TL-14，是任务链风险最高的选项。

**降级路径**：若 team-lead 判断专家模式的设置项/双分支复杂度不可接受，可直接退化为方案 A——本文第 5、6 节对默认路径的调整建议与验收标准仍然适用，只需删掉第二阶段（专家模式）。即在最坏情况下，推荐结论自然收敛到 A，不会出现"既不对齐又阻塞任务链"的结果。

---

## 5. 推荐方案对 TL-01~14 任务链的调整建议

| 任务 | 调整建议 |
|---|---|
| **TL-03** | 范围重述为"默认自动闭环（P0） + 专家模式可覆盖（P2）"。验收拆两段：默认路径答题后无需二次评分即可前进、FSRS/统计回写与现口径一致（本期必达）；专家模式开关作为后置验收项。 |
| **TL-04** | 依赖 TL-03 不变。选项 is-answer/is-chosen/is-dim 在自动路径反馈阶段展示；无需因评分方式改动。 |
| **TL-09** | 依赖 TL-03 不变。总结页在自动提交完成后读取 session/cards/days；口径不变。 |
| **TL-10** | 依赖 TL-09 不变。 |
| **TL-14** | 依赖 TL-03 不变。recall 揭示后同样走自动提交（加入 `hinted`/计时语义），关闭 recall 时行为与默认路径一致。 |
| **TL-01 / TL-02 / TL-05~08 / TL-11~13** | 无变化。 |
| **新增 TL-03b**（建议编号） | "专家评分模式开关"：`AppSettings.expertRating` 持久化 + 设置入口 + Learn 条件渲染（默认关闭）；依赖 TL-03、TL-28；P2。 |
| **TL-28** | settings 扩展需包含 `expertRating` 字段；单测覆盖默认值 `false` 与 JSON 持久化往返。 |

**范围澄清（防止实现者误读）**：`today-learn.md:290` 中 TL-03 原文"移除 4 按钮手动评分（保留 preview 展示可选）"，在方案 C 下应理解为——**默认路径移除四按钮；`preview` 能力在专家模式保留**。不可理解为"从代码库彻底删除 preview/覆盖能力"。若最终降级为 A，则该句按字面执行（主路径无四按钮，preview 保留在 core 供其他模块使用）。

---

## 6. 验收标准

### 6.1 评分口径与线上一致（核心）

对照 `today-learn.md:115` 的线上 v4 规则，在 `StudySessionService.gradeFor`（`session.dart:178-186`）上逐条验证：

| 场景 | 期望评分 | 代码依据 |
|---|---|---|
| `correct=false`（任意 ms / hinted） | Again (1) | `session.dart:179` |
| `correct=true, hinted=true` | Hard (2) | `session.dart:180` |
| 非 spell，`ms=9000` | Good (3) | `ms > slow` 才 Hard，边界不触发 |
| 非 spell，`ms=9001` | Hard (2) | `slow=9000`（`session.dart:181`） |
| spell，`ms=20000` | Good (3) | 边界不触发 |
| spell，`ms=20001` | Hard (2) | `slow=20000` |
| spell，`ms=5999` | Easy (4) | `fast=6000`，`ms < fast` 触发 |
| spell，`ms=6000` | Good (3) | 边界不触发 |
| 非 spell，`ms=2500` 或更小 | Good (3) | **`fast=2500` 对非 spell 不产生 Easy**（`session.dart:184` 的 Easy 分支附加了 `kind == QuizKind.spell` 条件） |

> **特别提示**：任务说明中的"2500ms"是非 spell 的 `fast` 变量，**实际不影响最终评级**——Easy 仅对 spell 生效。测试切勿误写成"非 spell 快速 → Easy"。这是线上 v4 与 Flutter `gradeFor` 的共同口径，`session_test.dart:101-107` 已覆盖主要分支，建议补充上述边界值用例。

### 6.2 自动提交闭环

- 默认路径下，`select`/`submitSpell`/`reveal` 用已算好的 `s.recommendedGrade`（源自 `learn_controller.dart:218` 的 `gradeFor`）自动触发现有 `rate()`；用户点"继续"之前，`Progress.cards[step.id]`、`Progress.days[dayKey]`、`Progress.session.graded` 已写入（`learn_controller.dart:414-432` 的提交逻辑原样复用，仅触发方式由"点按钮"改为"自动"）。
- `session.graded[step.id] == s.recommendedGrade == gradeFor(kind, correct: s.correct, ms: s.lastElapsedMs, hinted: s.hinted)`。
- 答错仍在 `index+4` 插入换题型 retry（≤2 次），与现口径一致（`learn_controller.dart:452-483`）。
- "继续"按钮仅调用 `next()`，不再触发评分。

### 6.3 preview 与 review 一致

- 对四档评分 `g`，`fsrs.preview(card, now)[g] == fsrs.review(card, g, now).due - now.millisecondsSinceEpoch`（`fsrs.dart:213-217`，已有测试 `fsrs_test.dart:62-68`）。
- 专家模式下四按钮展示的间隔，与点击 `rate(g)` 后实际写入的 `due` 一致（同一 `review` 公式，含 fuzz 对齐）。

### 6.4 专家模式（第二阶段）

- 默认 `expertRating=false`：不展示四按钮，主流程与线上一致，无二次评分卡点。
- 开启后：四按钮出现、推荐档高亮；点击 `rate(g)` 以用户覆盖值提交，`cards`/`days`/统计按覆盖值回写。
- 关闭后回归默认路径用例，确认专家模式未污染主流程状态。

### 6.5 回归与端到端

- 既有测试全绿：`session_test.dart`、`fsrs_test.dart`、`network/test/atlas_flow_test.dart`（`verification.md:24` 已覆盖 `gradeFor + review + preview` 一致）。
- 四题型（meaning/listen/picture/spell）均可通过自动闭环完成，无"必须二次评分"的卡点；首次正确率口径（`!graded.containsKey && !retry` 才计入，`learn_controller.dart:412`）保持不变。

---

## 附：证据索引

- `docs/research/today-learn.md`:115（线上评分 v4）、:128-130（反馈卡）、:182（手动按钮"当前多余"）、:226/:232（自动闭环数据流）、:290/:317（TL-03 与依赖）、:323（待确认问题）
- `packages/feature_learn/lib/src/learn_controller.dart`:217-218、:325-393（作答只记推荐值）、:397-450（`rate` 提交）、:452-483（retry）
- `packages/feature_learn/lib/src/learn_page.dart`:184（preview）、:251-288（四按钮）
- `packages/core/lib/src/study/session.dart`:178-186（`gradeFor`）
- `packages/core/lib/src/fsrs/fsrs.dart`:213-217（`preview`）
- `docs/verification.md`:24、`packages/core/test/session_test.dart`:100-107、`packages/core/test/fsrs_test.dart`:62-68（测试覆盖）
