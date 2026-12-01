# D1 决策：Books / Reading 状态"并入 Progress" vs "独立存储"

> 状态：分析完成，待 team-lead 拍板（本文给出**明确推荐**）
> 关联：路线图 D1（`docs/development-roadmap.md:59`）、BK-02 / BK-04 / BK-20、R1、ME-09
> 证据来源：`docs/research/atlas-books.md`、`docs/research/practice-reading.md` 及当前源码

---

## 1. 问题陈述与约束

### 1.1 要决策什么

线上 `https://0xlei.tech/words` 把 Books 阅读状态放在两套独立 localStorage key（`word-atlas:books`、`word-atlas:books:reader`，见 `atlas-books.md §2.6`），把 Reading 答题记录放在 `progress.drills["read:<id>"]={n,c,last}`（见 `practice-reading.md §4.5`）。当前 Flutter 只有**单一** `ProgressStore` 端口（`packages/core/lib/src/ports.dart:14-22`）与单一 `LocalProgressStore`（两个 SharedPreferences key：`word-atlas:v2:word-atlas-open`、`word-atlas:settings`，见 `packages/storage/lib/src/local_progress_store.dart:15-16`），备份导出/导入完全围绕 `Progress.toJson()`（`local_progress_store.dart:66-86`）。

D1 要定的是：**新增的 Books 阅读状态与 Reading drills，是并入 `Progress` 单一模型（方案 A），还是另起独立 SharedPreferences key + 扩展备份格式（方案 B）**。

### 1.2 两个必须先澄清的事实（避免基于错误前提拍板）

1. **当前 Flutter `Progress` 并没有 `drills` 字段**。`packages/core/lib/src/domain/progress.dart:115-124` 的字段只有 `version/datasetId/cards/bookmarks/days/typing/session/mistakes`。`Progress.drills` 是 `practice-reading.md §4.5` 规划**新增**的字段，尚不存在。`version=2`、`typing: List<TypingRound>` 是现状（`progress.dart:116,121`）。
2. **Flutter 端 Books / Reading 尚未上线**，不存在需要搬迁的"旧独立 key 数据"。因此方案 A 的"迁移"只需保证**新增字段不破坏旧 `Progress` 备份的导入**，不需要从线上遗留 key 搬迁数据——这是迁移成本低的关键前提，务必在决策时计入。

### 1.3 约束（不可协商）

| # | 约束 | 证据 |
| --- | --- | --- |
| C1 | 备份是用户可见的产品承诺："备份已导出"、导入成功"已恢复进度与设置"、重置前提示"建议先导出备份" | `feature_me/lib/src/me_page.dart:228,240,252` |
| C2 | `core` 不依赖 Flutter；端口放 `core/ports.dart`、injectable 注册 | `atlas-books.md §7.2`、`development-roadmap.md:59` |
| C3 | `version=2` 的存量备份必须能导入，不得静默丢数据 | `progress.g.dart:135-162` |
| C4 | 单一数据源、单一备份 JSON 文件覆盖全部进度（C1 的内在要求） | `local_progress_store.dart:66-86` |
| C5 | 不新增原生依赖、不改宿主路由（本决策只涉及存储层） | 路线图范围 |

---

## 2. 两个方案：机制与代码影响面

### 2.1 方案 A — 并入 `Progress` + 版本迁移（推荐）

**机制**：在 `Progress` 增加带 `@Default` 的字段，让 freezed 生成的 `fromJson` 对旧备份缺字段自动补默认值；`exportBackup/importBackup` 无需改动，`Progress.toJson()` 自动带上新字段。

**代码影响面（精确到文件/类/字段）**：

| 文件 | 改动 |
| --- | --- |
| `packages/core/lib/src/domain/progress.dart` | 新增 freezed 类 `DrillRecord{n,c,last}`、`BookPosition{n,pid,pct,at}`、`BookMark{book,n,pid,at}`、`BooksPrefs{mode,size,leading,speed,highlight,language,ambience}`；`Progress` 新增 `drills / booksPrefs / booksPos / bookMarks / readerPos / booksRead`，**全部带 `@Default`**；`version` 默认值升到 3（仅作格式标记，不写破坏性分支）。 |
| `progress.freezed.dart` / `progress.g.dart` | build_runner 重生成；`_$ProgressFromJson` 对每个新字段生成 `?? const ...`（先例见 `progress.g.dart:136,151-161`）。 |
| `packages/storage/lib/src/local_progress_store.dart` | **零改动**：key、exportBackup、importBackup 保持原样（`_progressKey` 仍单 key，`exportBackup` 仍为 `{app,exportedAt,progress,settings}`）。`importAndSave`（:88-92）不变。 |
| `packages/core/lib/src/ports.dart` | 新增 `BooksStore` 瘦端口（见 §2.3），**去掉** `exportState/importState`；Reading 不新增端口。 |
| `packages/storage/lib/src/` 新增 `progress_backed_books_store.dart` | `@LazySingleton(as: BooksStore)`，内部委托 `ProgressStore`，`savePosition` 走 `store.saveProgress(p.copyWith(booksPos: ...))`。 |
| `packages/feature_books`（规划中） | controller 通过 `BooksStore` 读写；700ms 防抖、`pct>=0.9` 标记已读在门面/controller 层实现（`atlas-books.md §2.5.6`）。 |
| `packages/feature_reading`（规划中） | `ReadingController.answer` 完成时按 `practice-reading.md §4.5` 写 `progress.drills`。 |
| `packages/feature_me/lib/src/me_controller.dart` | **零改动**：`_isValidBackup`（:151-166）用 `Progress.fromJson` 校验，自动兼容旧备份。 |
| `packages/network/test/atlas_flow_test.dart` | 在既有 JSON 往返测试（:160-213）扩展断言新字段；新增"旧备份缺字段"回归测试。 |

**Map 键细节**：线上 `reader.pos[book]["1"]` 的章号是**字符串键**（`atlas-books.md §2.6`）。Flutter 侧统一用 `Map<String, ...>` + `'$n'` 作键，正好对齐线上 schema，避免 `Map<int,...>` 经 JSON 往返后键类型变化（这是整个方案唯一需要小心的序列化细节）。

### 2.2 方案 B — 独立 key + 扩展备份格式

**机制**：按 `atlas-books.md §4.1/§4.3/§6.2` 原规划，新增 `BooksStore` 端口 + `LocalBooksStore`（两套 SharedPreferences key `word-atlas:books` / `word-atlas:books:reader`），Reading drills 再起一个 key（如 `word-atlas:drills`）；备份从单段扩展为多段。

**代码影响面**：

| 文件 | 改动 |
| --- | --- |
| `packages/core/lib/src/ports.dart` | 新增 `BooksStore`（含 `exportState/importState`，签名见 `atlas-books.md §4.3`）+ 可选 `DrillsStore`。 |
| `packages/storage/lib/src/local_books_store.dart`（新增） | 两套 key、严格校验、跨隔离区同步、`isDurable`（BK-04）。 |
| `packages/storage/lib/src/local_progress_store.dart` | `exportBackup` 改为**聚合多 key**，`importBackup` 改为**分发到多 store**；语义从"一个 JSON = 全部进度"变成"容器 + 多段"。 |
| `packages/feature_me/lib/src/me_controller.dart` | `MeActions.importBackup`（:140-148）与 `_isValidBackup`（:151-166）须逐段校验；UI 可能要区分"部分恢复"。 |
| `packages/feature_books` / `feature_reading` | 各自持有不同 store 引用，写入路径分裂：books 700ms 防抖落 books key，答题落 drills key。 |
| 测试 | 需为三套 key 各写往返测试；现有 `atlas_flow_test.dart:160-213` 只覆盖 `Progress`，覆盖不到新增部分。 |

**方案 B 的隐性成本**：多段备份的原子性（导入某段失败如何回滚）、旧版 App 读到新多段备份时**忽略未知段 → 静默丢 books/drills**、三套 store 的 save 顺序与跨 tab 同步。这些都是方案 A 不存在的问题。

### 2.3 关键取舍：并入后还要不要 `BooksStore`？

**明确建议：保留 `BooksStore` 端口作为领域门面，但取消它的独立 key 实现与 `exportState/importState`，改为委托 `ProgressStore` 的适配器。**

- **为什么保留端口**：`atlas-books.md §7.2` 与 BK-02 已规划把 `BooksSource/BooksStore` 放 `core/ports.dart`，让 `feature_books` 通过端口读写，可测试、可替换。若让 `feature_books` 直接依赖 `Progress.books*` 字段，UI 层就耦合了领域结构，违背架构约定。
- **为什么要改实现**：造成备份分裂的是**独立持久化 key + 第二套 export/import**，不是端口本身。瘦实现示意：

```dart
@LazySingleton(as: BooksStore)
class ProgressBackedBooksStore implements BooksStore {
  ProgressBackedBooksStore(this._progress);
  final ProgressStore _progress;

  @override
  Future<void> savePosition(String book, int n, String pid, double pct) async {
    final p = _progress.progress;                 // 每次都读最新，避免覆盖并发写入
    await _progress.saveProgress(p.copyWith(
      booksPos: {
        ...p.booksPos,
        book: BookPosition(n: n, pid: pid, pct: pct, at: DateTime.now().millisecondsSinceEpoch),
      },
      // pct >= 0.9 → 加入 booksRead（线上语义）
      booksRead: pct >= 0.9
          ? {...p.booksRead, book: [...(p.booksRead[book] ?? const <int>[]), n].toSet().toList()..sort()}
          : p.booksRead,
    ));
  }
}
```

- **取舍结论**：保留 BK-02 的端口契约（读方法 `chapterPosition/isChapterRead/prefs` 等），砍掉 BK-04 的"两套 key 落盘"和 BK-20 的"Books 状态并入导出/导入"独立任务——BK-20 在方案 A 下退化为"在 JSON 往返测试中断言 books/drills 字段"。Reading 不设端口，直接用 `progressStoreProvider`（`packages/ui_kit/lib/src/state/app_providers.dart:12`），与现有 `MeActions` 写入方式一致（`me_controller.dart:119-123`）。

---

## 3. 五维度对比

| 维度 | 方案 A（并入 Progress） | 方案 B（独立 key） | 判定 |
| --- | --- | --- | --- |
| **备份统一性** | `Progress.toJson()` 单文件全覆盖；`exportBackup/importBackup` 零改动；与"已恢复进度与设置"承诺一致。**5/5** | 备份须扩展多段；唯一 JSON 文件承诺被打破，换设备易漏读 books/drills 段；旧版 App 忽略新段会静默丢数据。**2/5** | **A 显著优** |
| **模型内聚 vs 膨胀** | `Progress` 增加约 6 字段 / 4 个小类，"大而全"；但进度数据单一归属、无重复序列化，且新类都是扁平小对象。**4/5** | `Progress` 保持精简、贴近线上；但状态分散在 3 个 store，跨模块读取要注入多个端口。**3/5** | **A 略优** |
| **版本迁移成本** | 加 `@Default` + build_runner 重生成；`progress.g.dart:135-162` 已证明旧备份缺字段补默认；Flutter 无存量独立 key 需搬迁。**5/5** | 无 `Progress` 迁移，但要设计多段格式、聚合导入、原子性/回滚、旧版兼容。**2/5** | **A 显著优** |
| **DI / 端口设计** | 保留单一 `ProgressStore`；`BooksStore` 瘦门面委托；injectable 注册不增持久化 store。**5/5** | 新增 `BooksStore + LocalBooksStore`(+可选 DrillsStore)，端口/实现翻倍，备份逻辑跨 store 聚合。**3/5** | **A 优** |
| **测试与可维护性** | 沿用 `atlas_flow_test.dart:160-213` 的 JSON 往返测试扩断言即可；一条写入路径；`_isValidBackup` 不变。**5/5** | 三套 key 三套往返测试；导入校验分散在 `MeActions` 与各 store；故障面扩大。**2/5** | **A 优** |
| **合计** | **24 / 25** | **12 / 25** | — |

---

## 4. 明确推荐结论

**推荐方案 A：Books 阅读状态与 Reading drills 全部并入 `Progress`，沿用单一 `ProgressStore` 与统一 JSON 备份；`BooksStore` 仅保留为委托 `ProgressStore` 的瘦门面，取消独立 key 与第二套备份格式。**

核心理由：

1. **备份是用户可见的产品承诺**（`me_page.dart:228,240,252`）：独立 key 会让阅读进度、书签、答题记录游离于唯一备份文件之外，用户换设备时静默丢失——这是不可接受的用户体验倒退，也是方案 B 最大的硬伤。
2. **迁移成本被高估**：`progress.g.dart:135-162` 已证明 freezed `@Default` 会让旧备份缺字段时自动补默认（`version ?? 2`、`typing ?? const []` 就是现成先例），且 Flutter 端无存量独立 key 数据要搬；反观方案 B 要设计多段备份、聚合导入、原子性与旧版兼容，成本更高、坑更多。
3. **不牺牲模块边界**：保留 `BooksStore` 瘦门面后，`feature_books` 仍与 `Progress` 结构解耦，满足 `atlas-books.md §7.2` 的可测试性要求；"模型膨胀必然牺牲内聚"的担忧不成立。

**为什么 B 不够好**：它用"贴近线上实现"换取了备份分裂与多 store 维护成本。线上之所以独立，是历史 localStorage 架构（跨 tab 直接写多个 key）所致；Flutter 已有统一的 `ProgressStore` 与 freezed 备份链路，没有理由复制线上的技术债。在"数据字段与键名（`read:<id>`、章号字符串键）与线上保持一致"的前提下，方案 A 反而更利于将来与 Web 版互导备份。

---

## 5. 推荐方案的实施步骤（含迁移伪代码）

### 5.1 步骤

1. **core 建模**（BK-01 / R1）：在 `progress.dart` 新增 `DrillRecord / BookPosition / BookMark / BooksPrefs`，`Progress` 加 6 个带 `@Default` 的字段，`version` 默认升 3（仅标记）。
2. **重生成代码**：`build_runner` 重生成 `progress.freezed.dart` / `progress.g.dart`；核对 `fromJson` 对新字段生成 `?? const ...`。
3. **瘦门面**（BK-02 调整）：`ports.dart` 新增 `BooksStore`（去掉 `exportState/importState`）；`storage` 新增 `ProgressBackedBooksStore` 委托 `ProgressStore`。700ms 防抖、`pct>=0.9` 标已读在门面/controller 层实现。
4. **Reading 写入**：`ReadingController.answer` 答完按 `practice-reading.md §4.5` 写 `drills`；UI 偏好（`read-size`/`read-bilingual`）落 `AppSettings`（`practice-reading.md §4.7`）。
5. **测试**：扩展 `atlas_flow_test.dart:160-213` 断言新字段往返；**新增旧备份回归测试**（见 §5.3）。
6. **备份/设置**：`LocalProgressStore`、`MeActions` 均无需改动；BK-20 改名为"JSON 往返测试覆盖 books/drills"。

### 5.2 迁移伪代码

```dart
// packages/core/lib/src/domain/progress.dart（节选，仅列新增）
@freezed
abstract class DrillRecord with _$DrillRecord {
  const factory DrillRecord({
    @Default(0) int n,          // 累计练习次数
    @Default(0) int c,          // 累计全对次数
    @Default(0) int last,       // 最后练习时间（毫秒）
  }) = _DrillRecord;
  factory DrillRecord.fromJson(Map<String, dynamic> json) => _$DrillRecordFromJson(json);
}

@freezed
abstract class Progress with _$Progress {
  const factory Progress({
    @Default(3) int version,    // 升 3 作格式标记；兼容不依赖它
    // ... 既有 7 个字段保持不变 ...
    @Default(<String, DrillRecord>{}) Map<String, DrillRecord> drills,
    @Default(BooksPrefs()) BooksPrefs booksPrefs,
    @Default(<String, BookPosition>{}) Map<String, BookPosition> booksPos,
    @Default(<BookMark>[]) List<BookMark> bookMarks,
    // 外层 key = book id，内层 key = 章号字符串（对齐线上 "1"）
    @Default(<String, Map<String, BookPosition>>{})
    Map<String, Map<String, BookPosition>> readerPos,
    @Default(<String, List<int>>{}) Map<String, List<int>> booksRead,
  }) = _Progress;
  factory Progress.fromJson(Map<String, dynamic> json) => _$ProgressFromJson(json);
}
```

### 5.3 `@Default` 如何保证旧备份兼容

build_runner 重新生成后，`fromJson` 的关键形态（对照现有 `progress.g.dart:135-162`）：

```dart
_Progress _$ProgressFromJson(Map<String, dynamic> json) => _Progress(
  version: (json['version'] as num?)?.toInt() ?? 3,   // 旧备份 version=2 → 保留 2，不抛错
  // ...既有字段...
  drills: (json['drills'] as Map<String, dynamic>?)?.map(
        (k, e) => MapEntry(k, DrillRecord.fromJson(e as Map<String, dynamic>)))
      ?? const <String, DrillRecord>{},               // 旧备份缺 drills → 空 Map
  booksRead: (json['booksRead'] as Map<String, dynamic>?)?.map(
        (k, e) => MapEntry(k, (e as List<dynamic>).cast<int>()))
      ?? const <String, List<int>>{},
  // ...
);
```

要点：

- `@Default` 让生成代码在**缺字段时走 `?? 默认值`**，不需要手写版本分支；`version` 仍是 2 的旧备份照常解析成功，新字段取默认值，用户原有 `cards/days/settings` 完全无损。
- `exportBackup`/`importBackup`（`local_progress_store.dart:66-86`）与 `MeActions._isValidBackup`（`me_controller.dart:151-166`）**不改一字**，新字段自动进 `progress` 段。
- `fromJson` 保持纯解析，不写副作用（不读独立 key、不做数据搬迁）。若将来真要迁移线上遗留独立 key 数据，应放在 `LocalProgressStore.initialize()` 里做一次性导入，与 `fromJson` 解耦。
- **必须新增的回归测试**：

```dart
test('旧备份（version=2，无 books/drills 字段）可导入且新字段取默认值', () {
  final p = Progress.fromJson({'version': 2, 'cards': {}, 'days': {}});
  expect(p.version, 2);
  expect(p.drills, isEmpty);
  expect(p.booksRead, isEmpty);
  expect(p.booksPos, isEmpty);
});
```

- 现有 JSON 往返测试（`atlas_flow_test.dart:188-202`）的写法须沿用：经 `jsonEncode → jsonDecode → fromJson`，不要直接在内存里 `fromJson(toJson())`（嵌套 freezed 子类需要先经 JSON 字符串变成纯 `Map`）。

---

## 6. 风险与缓解

| 风险 | 说明 | 缓解 |
| --- | --- | --- |
| `Progress` 模型膨胀 | 新增约 6 字段 / 4 类，构造与 `toJson` 变长 | 都是带默认值的扁平小类；用瘦 `BooksStore` 门面隔离 `feature_books`；章节正文/大对象不进 `Progress`（仍走内存缓存，`atlas-books.md §4.4`） |
| 写入竞争 | Books 700ms 防抖保存与 Learning 写入共用 `saveProgress`，存在互相覆盖风险 | `saveProgress` 本身是全量替换（`local_progress_store.dart:48-51`）；门面每次写入前读最新 `store.progress` 再 `copyWith`；SharedPreferences 串行写入，不会并发丢数据 |
| JSON Map 键类型 | 章号 `int` 键经 JSON 往返会变字符串 | 统一用 `Map<String, ...>` + `'$n'`，与线上 `reader.pos[book]["1"]` 一致；禁止 `Map<int, ...>` |
| `version` 语义误用 | 有人误以为必须先升 version 才能导入新备份 | 文档与测试固化：`version` 仅作标记，`fromJson` 无版本分支；回归测试覆盖 `version=2` 旧备份 |
| 备份体积 | marks ≤5000、reader.pos ≤10000 章（`atlas-books.md §2.6`），JSON 变大 | 仍在合理范围；首版不做裁剪，必要时在 `exportBackup` 去空章 |
| 与线上实现不一致 | 线上是独立 key，Flutter 并入 `Progress` | 线上是历史 localStorage 架构；以 Flutter 的备份承诺优先。字段语义与键名（`read:<id>`、章号字符串键）保持与线上一致，便于将来 Web 版互导 |
| 备份导入部分失败 | 方案 A 下整份备份一次解析，格式错误则整体拒绝 | 现有 `MeActions._isValidBackup`（:151-166）先全量校验再写入，避免半套内存状态；无需额外改造 |

---

## 7. 一句话交付

> **选 A**：把 Books/Reading 状态并入 `Progress`，`@Default` 兜住旧备份、瘦 `BooksStore` 门面保住解耦；唯一 JSON 备份的产品承诺不打折。方案 B 的"贴近线上"是以备份分裂和多 store 维护为代价，不值得复制。
