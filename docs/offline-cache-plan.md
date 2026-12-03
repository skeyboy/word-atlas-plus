# 本地离线缓存方案（文字 / 图片 / 音频 / 文章）

> 状态：方案已定稿，待实施（2026-12-03）
> 前置调研：`docs/research/` 三份只读审计（数据面、存储层、UX 与等级分布）
> 相关文档：`docs/verification.md`、`docs/development-roadmap.md`、`docs/licensing/`

## 1. 目标与非目标

### 目标

1. 同一词 / 句 / 文章在**断网**下可查看：词表可浏览搜索、词条正文可读、插画可显示、单词与例句朗读可播、短文可读、书房章节可读。
2. 词库**入库**：索引级数据（7298 词的 id / 词形 / 释义 / 音标 / CEFR / 话题 / 媒体位）与词条正文落本地数据库，重启不再全量重下。
3. **按等级 + 按媒体类型**选择性缓存，并提供若干预设方案与自定义组合。
4. 缓存可查看占用、可清理、有容量上限与淘汰策略，**失败永不影响在线阅读与学习**。

### 非目标（明确不做）

- **不把用户进度搬进数据库**。`Progress` / `AppSettings` / 私有词库继续留在 `shared_preferences`（理由见 §3.2）。
- 不做跨设备同步、不做增量 diff 协议（静态 JSON 无 ETag/版本协商，按文件粒度重下即可）。
- 不缓存 `paraphrase.json` / `confusables.json` 到未授权构建（见 §9）。
- 不在本轮做 Web 平台。

## 2. 事实基线（实测，非推算）

### 2.1 数据端点

Base：`https://0xlei.tech/words/`，全静态 JSON，无鉴权、无分页。

| 端点 | 主键 | 体量（实测） | 备注 |
| --- | --- | --- | --- |
| `atlas/index.json` | 词 id（=单词） | 510,974 B | 7298 行紧凑数组，`chunk=100`，`license: CC BY 4.0` |
| `atlas/entries/{chunk}.json` | 词 id | 87,993 B / 100 词 | 73 个 chunk，合计 6.77 MB |
| `atlas/img/{id}.webp` | — | 17–40 KB/张 | 全图 7298 张 |
| `atlas/thumb/{id}.webp` | — | ~11 KB/张 | 缩略图 7298 张 |
| `atlas/audio/{uk\|us}/{id}.mp3` | — | 8–9.5 KB/个 | 单词英音 / 美音 |
| `atlas/audio/ex/{id}.mp3` | — | 24–33 KB/个 | 例句朗读 |
| `atlas/audio/ex2/{id}.mp3` | — | 仅 A1 全量 + A2 前 226 词 | 第二例句朗读 |
| `atlas/extras/readings/index.json` | 短文 id | 278,175 B / 732 篇 | 纯文本，无媒体 |
| `atlas/extras/readings/{id}.json` | 短文 id | 按 64 KB/篇估 | 正文 + 中文对照 + 测验 |
| `books/index.json` | 书 id | 9,945 B / 1 本书 27 章 | 含封面/插画/章音频路径 |
| `books/{id}/ch-{n}.json` | (书 id, 章号) | 远小于 1 MiB/章 | 段级音频、句/字级时间轴 |
| `atlas/extras/paraphrase.json` | — | 1,876,235 B | **未授权私有数据** |
| `atlas/extras/confusables.json` | — | 273,892 B | **未授权私有数据** |

### 2.2 按 CEFR 等级的媒体体积（实测，`du` + 文件大小逐项累加）

统计口径：读 `reference/word-atlas/public/atlas/index.json` 的 `words[i]`（`[id, word, zh, ipa, cefrIndex, topicIndex, mediaFlags]`），按 `mediaFlags` 位命中后累加对应文件的真实 `st_size`。

| 等级 | 词数 | 全图 | 缩略图 | 英音 | 美音 | 例句 | 二例句 | 音频小计 | 含缩略图合计 |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| A1 | 785 | 20.7 | 7.8 | 6.0 | 6.2 | 19.7 | 42.8 | 74.7 | 103.2 |
| A2 | 1039 | 27.3 | 10.3 | 8.3 | 8.6 | 27.0 | 12.5 | 56.5 | 94.2 |
| B1 | 1465 | 38.5 | 14.6 | 12.2 | 12.7 | 39.6 | 0 | 64.5 | 117.7 |
| B2 | 2127 | 56.4 | 21.3 | 18.4 | 19.1 | 60.1 | 0 | 97.6 | 175.3 |
| C1 | 1608 | 43.5 | 16.4 | 14.4 | 15.0 | 47.5 | 0 | 77.0 | 137.0 |
| C2 | 274 | 7.2 | 2.7 | 2.5 | 2.6 | 8.3 | 0 | 13.4 | 23.3 |
| **合计** | **7298** | **193.7** | **73.2** | **61.8** | **64.4** | **202.3** | **55.3** | **383.7** | **650.7** |

单位 MB。**结论：体积 99% 在音频与图上，文本只占 7.3 MB（1.1%）。**

因此缓存策略的关键不是"要不要存文本"，而是"**选哪些等级的哪些媒体**"。

### 2.3 现状缓存盘点

| 对象 | 现状 | 位置 | 上限 / 淘汰 |
| --- | --- | --- | --- |
| 词库索引 + 词条 | **零磁盘缓存**，仅内存 Map，重启全量重下 | — | — |
| 词图 | `cached_network_image` 默认 `DefaultCacheManager` | 系统缓存目录 | 无自定义上限，OS 可随时清 |
| 音频 | **零磁盘缓存**，7 处 `setUrl` 全流式 | — | — |
| 短文 | `ReadingAssetCache` 文件级 LRU | `getApplicationSupportDirectory()/reading/` | 100 篇 / 16 MiB |
| 书房章节 | `CachedBooksSource`（内存 4 章 → 磁盘 12 章/3 MiB → 网络） | `.../books-cache/{bookId}/ch-{n}.json` + `index.json` | 按 lastUsed 双上限淘汰 |
| 书房资产 | `BooksAssetCache` 文件缓存 | `.../books-cache/assets/` | 无上限、无淘汰 |
| 书房离线包 | `BookOfflineManager` 标记文件 | `.../books-cache/offline/{bookId}.json` | 64 章 / 24 MiB |

### 2.4 硬约束（来自代码事实）

1. **音频零磁盘缓存**：全仓无 `setFilePath` / `LockCachingAudioSource` / 音频缓存管理器。离线听音频必须新增下载链路。
2. **`ProgressStore.progress` 是同步 getter**（`packages/core/lib/src/ports.dart:19`），40 处消费、多数在 UI 构建路径同步读，20 个测试文件用 `overrideWithValue(FakeProgressStore)`。改异步 = 全仓连锁重构。
3. **`Progress` 整块 JSON 写盘**（`local_progress_store.dart:178-183`），无 debounce。再加媒体缓存进去会让每次学习都重写数 MB JSON。
4. **目录对齐点已存在**：`booksCacheSupportDirectory()` = `getApplicationSupportDirectory()`（`packages/storage/lib/src/books_cache_host.dart:9`），network 包不依赖 Flutter，靠宿主注入目录。
5. **`CachedBooksSource.clearCache` 会整删 `books-cache` 根**，连带离线包标记与资产缓存。新缓存必须放**独立子目录**，不能被它误删。
6. **single isolate 内存模型**：现有缓存类全靠 `_inflight` 去重、无锁。DB 用单连接即可。

## 3. 架构决策

### 3.1 选 drift，但必须锁在 2.31.x 且不做代码生成（已实测）

| 方案 | 依赖组合 | 原生库来源 | 判定 |
| --- | --- | --- | --- |
| **A（采用，已落地）** | `drift ">=2.31.0 <2.32.0"` + `drift_flutter ^0.2.8` + `sqlite3 ^2.9.4` + `sqlite3_flutter_libs ^0.5.42`；**无 `drift_dev`、无 codegen**，DDL 手写 | 走平台工具链（Maven / CocoaPods / CMake），边界见 §3.1.1 | ✅ `pub get --offline` 与 `flutter test` 完全离线 |
| B（已验证不可行） | `drift 2.35.4` + `drift_flutter 0.2.8` + `drift_dev ^2.35.3` + `sqlite3 2.9.4` | — | ❌ 版本约束自相矛盾，见下方实测报错 |
| C（不采用） | `drift_flutter 0.3.1` + `sqlite3 3.9.1` | 构建期 hooks 从 GitHub Releases 下载预编译库（sha256 校验） | ❌ 弱网/离线构建直接失败 |

**实测不可行的组合**（原方案 A 的组合，2026-12-03 spike 真跑）：

1. `drift` 自身也换轨了：`drift 2.35.4` 依赖 `sqlite3 ^3.4.0`，`drift 2.31.0` 才是最后一个 `sqlite3 ^2.6.0`。所以「drift 2.35.x + sqlite3 2.9.4」本身就不成立，`drift_dev` 更进不来：

   ```text
   Because drift_dev >=2.35.1 depends on sqlite3 ^3.0.0 and word_atlas_storage depends on sqlite3 ^2.9.4, drift_dev >=2.35.1 is forbidden.
   So, because word_atlas_storage depends on drift_dev ^2.35.3, version solving failed.
   ```

2. 退到唯一兼容 `sqlite3 2.x` 的 `drift_dev 2.31.0`，又撞两处：

   ```text
   Because word_atlas_storage depends on drift_dev 2.31.0 which depends on cli_util ^0.4.0, cli_util ^0.4.0 is required.
   And because melos 8.10.1 depends on cli_util >=0.5.0 <0.7.0, melos 8.10.1 is forbidden.
   ```

   并且 `drift_dev 2.31.0` 约束 `analyzer >=8.1.0 <11.0.0`，工作区是 `analyzer 13.3.0`（`freezed 4.0.1` 要求 `>=13.0.0`）。

3. 查 pub.dev 全量版本表确认：`drift_dev 2.32.0` 起一律 `sqlite3 ^3.0.0`。结论是**「留在 sqlite3 2.x」与「drift 代码生成」在本工作区不可兼得**。

**取舍**：drift 只当 `QueryExecutor` 用——测试走 `NativeDatabase.memory()`，宿主走 `driftDatabase()`（落到 `<appSupport>/offline/offline.sqlite`）；schema 用与 §4 逐字对应的手写 DDL，原因写在 `packages/storage/lib/src/offline/cache_database.dart` 文件头。将来若能接受 `sqlite3 3.x`，补上 `drift_dev` 生成表类即可，表名列名不变、无需迁移。

仍然成立的理由：

1. **构建可重复**：`sqlite3_flutter_libs 0.6.0+eol` 是空包（README 明写「0.6.0 起不再做任何事」），配套的 `sqlite3 3.x` 把原生库获取挪到构建期 hooks（`downloadIntoOutputDirectoryShared`）。方案 A 至少保证 pub 解析与测试阶段离线，边界见 §3.1.1。
2. **Windows 是一等发布目标**：`release.yml` 有独立 windows job；sqflite 官方不含 Windows，drift 一套 API 覆盖 Android / iOS / macOS / Windows。
3. **不新增 build_runner 步骤**：没有 `drift_dev`，bootstrap 的 `melos exec build_runner build` 列表不变，也不产生 `drift_schemas/` 迁移快照。
4. **测试可跑**：`NativeDatabase.memory()` 纯 Dart 单测无需平台通道。

> 已核（推翻批注）：`sqlite3_flutter_libs 0.5.42` 的 `android/` 目录没有任何 Kotlin/Java 源，`build.gradle` 只 `implementation` 引 AAR 装 jniLibs，因此批次 12 踩过的 AGP 9 + `builtInKotlin=false` Kotlin 编译问题不适用于它。

### 3.1.1 构建期联网的真实边界（实测，勿再宣称「全离线」）

`sqlite3_flutter_libs 0.5.42` 不是自包含的下载替代品：

| 平台 | 原生库来源 | 构建期联网 |
| --- | --- | --- |
| Android | Maven `eu.simonbinder:sqlite3-native-library:3.52.0` | 是（Maven） |
| iOS / macOS | CocoaPods `sqlite3 ~> 3.52.0`（含 fts5 / rtree 等 subspec） | 是（CocoaPods） |
| Windows | `windows/CMakeLists.txt` 的 `FetchContent_Declare` 拉 `https://sqlite.org/2026/sqlite-autoconf-3520000.tar.gz` | 是 |
| Linux | `linux/CMakeLists.txt` 同样 `FetchContent_Declare` | 是 |

准确口径分两条独立链路：

- **`flutter pub get --offline` 与 `flutter test`：完全离线**。测试进程里 `package:sqlite3 2.x` 的库解析顺序是（`lib/src/ffi/load_library.dart`）
  - macOS：插件 framework → 进程内符号 → `/usr/lib/libsqlite3.dylib`；
  - Linux：可执行文件里的插件符号 → `DynamicLibrary.open('libsqlite3.so')`，GitHub Actions 的 `ubuntu-latest`（24.04 镜像）预装 `libsqlite3-dev`，unversioned 软链存在，**CI 的 verify job 无需 `apt install`**；
  - Windows：`sqlite3.dll` → 系统 `winsqlite3.dll` 回落。
- **平台构建（含 Windows）：仍与所有插件一样需要联网**。相对 `sqlite3 3.x` hooks 的收益是去掉「pub 解析与测试阶段的下载」，不是平台构建全离线。

> 2026-11 起 `ubuntu-latest` 切 26.04，届时要复核该镜像是否仍预装 `libsqlite3-dev`。

### 3.2 进度与设置不搬

`Progress` / `AppSettings` / 私有词库 JSON 保持在 `shared_preferences`，键结构不变（`word-atlas:v2:<datasetId>`、`word-atlas:settings`、`word-atlas:wordbook:private`）。

收益：

- **备份契约零变动**：`app='word-atlas'` / `version=2` / `progress.version=2` 那套门禁、只读保护、跨词库对齐全部照旧。
- **降级链免费**：DB 打不开（磁盘满 / 文件损坏 / 沙盒拒写）就当缓存未命中回源网络，用户进度零风险。
- 避开 40 处同步读 API 与 20 个测试文件的连锁改造。

### 3.3 文本进 DB，媒体进文件 + 表登记

- 文本（索引行、词条正文、短文、章节）是**结构化小数据**，进 SQLite 才能做「按等级筛选 / 离线搜索 / 统计覆盖率」。
- 图片与音频是**二进制大块**，塞 BLOB 会让 DB 膨胀到数百 MB、备份与 VACUUM 都变慢，且无法走系统文件缓存、无法单文件续传。所以：**文件本体落磁盘，DB 只登记 `(word_id, kind) → rel_path + bytes + cached_at + last_used`**。

### 3.4 目录布局

```
<getApplicationSupportDirectory()>/
├── reading/{id}.json                 # 既有：短文文件缓存（不动）
├── books-cache/                      # 既有：书房章节/资产/离线包标记（不动，clearCache 会整删）
└── offline/                          # 新增：词库离线缓存根
    ├── offline.sqlite                # drift 数据库
    ├── media/img/{id}.webp
    ├── media/thumb/{id}.webp
    └── media/audio/{uk|us|ex|ex2}/{id}.mp3
```

**独立根目录**是硬要求：不能被 `CachedBooksSource.clearCache` 误删。

## 4. 数据库 schema（v1）

```sql
-- 元信息：schema 版本、迁移标记、授权态
CREATE TABLE meta (
  key   TEXT PRIMARY KEY,
  value TEXT NOT NULL
);

-- 词库（当前只有 open / private）
CREATE TABLE dataset (
  id          TEXT PRIMARY KEY,      -- 'word-atlas-open' / 'word-atlas-private'
  name        TEXT NOT NULL,
  word_count  INTEGER NOT NULL,
  chunk_size  INTEGER NOT NULL,
  cefr_table  TEXT NOT NULL,         -- JSON: ["A1","A2","B1","B2","C1","C2"]
  topics      TEXT NOT NULL,         -- JSON
  license     TEXT,
  fetched_at  INTEGER NOT NULL      -- epoch ms
);

-- 词（索引级，够渲染列表、搜索、按级统计）
CREATE TABLE word (
  dataset_id TEXT    NOT NULL REFERENCES dataset(id) ON DELETE CASCADE,
  id         TEXT    NOT NULL,       -- 'library'
  word       TEXT    NOT NULL,
  zh         TEXT    NOT NULL,
  ipa        TEXT    NOT NULL,
  cefr       INTEGER NOT NULL,       -- 0..5
  topic      INTEGER NOT NULL,
  media      INTEGER NOT NULL,       -- 位标记 1 img / 2 uk / 4 us / 8 ex / 16 ex2
  ord        INTEGER NOT NULL,
  PRIMARY KEY (dataset_id, id)
);
CREATE INDEX idx_word_cefr ON word(dataset_id, cefr);
CREATE INDEX idx_word_ord  ON word(dataset_id, ord);

-- 词条正文（可全量，也可按等级懒加载）
CREATE TABLE entry (
  dataset_id TEXT    NOT NULL,
  word_id    TEXT    NOT NULL,
  chunk      INTEGER NOT NULL,
  payload    TEXT    NOT NULL,       -- WordEntry.toJson 原文，无损回填
  cached_at  INTEGER NOT NULL,
  PRIMARY KEY (dataset_id, word_id)
);
CREATE INDEX idx_entry_chunk ON entry(dataset_id, chunk);

-- 媒体文件登记（文件本体在磁盘）
CREATE TABLE media (
  word_id   TEXT    NOT NULL,
  kind      TEXT    NOT NULL,        -- img | thumb | uk | us | ex | ex2
  rel_path  TEXT    NOT NULL,        -- 相对 offline/ 的路径
  bytes     INTEGER NOT NULL,
  cached_at INTEGER NOT NULL,
  last_used INTEGER NOT NULL,
  PRIMARY KEY (word_id, kind)
);
CREATE INDEX idx_media_kind_used ON media(kind, last_used);

-- 短文（与既有 ReadingAssetCache 并存；DB 只做索引与离线判定）
CREATE TABLE reading (
  id        TEXT PRIMARY KEY,
  title     TEXT NOT NULL,
  title_zh  TEXT NOT NULL,
  topic     TEXT NOT NULL,
  cefr      INTEGER NOT NULL,
  word_ids  TEXT NOT NULL,           -- JSON string[]
  payload   TEXT,                    -- 正文 JSON，null = 仅索引
  cached_at INTEGER
);

-- 书房章节索引（正文仍走 CachedBooksSource，这里只登记离线覆盖）
CREATE TABLE book_chapter (
  book_id   TEXT    NOT NULL,
  chapter   INTEGER NOT NULL,
  bytes     INTEGER NOT NULL DEFAULT 0,
  cached_at INTEGER NOT NULL,
  PRIMARY KEY (book_id, chapter)
);

-- 缓存方案与选择（用户偏好，便于跨启动恢复）
CREATE TABLE cache_selection (
  dataset_id TEXT NOT NULL,
  cefr       INTEGER NOT NULL,       -- 0..5
  enabled    INTEGER NOT NULL,       -- 0/1
  PRIMARY KEY (dataset_id, cefr)
);
```

**关键不变量**

- `dataset_id` 与 `progressDatasetId(progress.datasetId)` 同名空间（`word-atlas-open` / `word-atlas-private`），与进度键可对齐但互不依赖。
- `media.rel_path` 永不越出 `offline/` 根：落盘前做与 `BooksAssetCache` 相同的路径白名单校验。
- `entry.payload` 存原始 JSON 而非拆表，避免 WordEntry 结构演进时二次迁移；查询需求（等级/话题）由 `word` 表承担。

### 4.1 实施偏差（P0/P1 落地时定稿）

1. **无 codegen**：`drift_dev` 加不进来（§3.1），表定义改为手写 DDL；schema 仍是上面这 8 张表 + 4 个索引，`schemaVersion = 1` 由 `PRAGMA user_version` 承载。drift 只负责执行器与跨平台库路径。
2. **`evictToLimit` 返回 `EvictionResult`**（`bytesFreed` + `removed: List<MediaRow>`）而不是 `int`：需要把被删行的 `rel_path` 交回调用方删文件，`int` 表达不了。约定仍是「只删行、不碰文件」。
3. **extras 不建第 9 张表**：`paraphrase` / `confusables` 存 `meta` 的 `extras:<kind>` 键，保持「8 张表」口径；未授权清理是 `DELETE FROM meta WHERE key LIKE 'extras:%'`。授权门控用与 network 包同款注入（`OfflineCacheStore(db, copyrightGate: ...)`，默认读 `ContentPolicy.remoteCopyrightedEnabled`），`putExtras` 第一句即检查，未授权抛 `StateError` 且零写入。

### 4.2 实现坑（后来人必读）

- drift 传给 `beforeOpen` 的是 `_BeforeOpeningExecutor`，**不先 `ensureOpen` 直接 `runCustom`** 会抛 `Bad state: Tried to run an operation without first calling QueryExecutor.ensureOpen()`；`beginTransaction()` 拿到的 `TransactionExecutor` 同理。`CacheDatabase` 已经把这两处包好了，别绕过它直接拿 `executor` 发语句。
- 损坏的 DB 文件在 `NativeDatabase(file)` 上**不是打开即抛**，而是首个查询抛 `SqliteException`。测试按「异常可捕获且类型明确」断言，不要断言具体消息（SQLite 版本间措辞会变）。

## 5. 缓存范围模型

三维：**等级 × 媒体类型 × 动作**。

- 等级：A1..C2（6 档，可多选）。文本与媒体分别受等级约束。
- 媒体类型：`img`（全图）、`thumb`（缩略图）、`uk`、`us`、`ex`（例句）、`ex2`（第二例句）。
- 动作：`ensure`（补齐）/ `drop`（清理）/ `recompute`（按新选择重算）。

### 预设方案（基于 §2.2 实测）

| 方案 | 内容 | 体量（全等级） |
| --- | --- | --- |
| 文本优先 | 索引 + 词条正文（7.3 MB），媒体不缓存 | **7.3 MB** |
| 通勤听力 | 文本 + `uk` + `us` + `ex` | **335.8 MB** |
| 看图记词 | 文本 + `thumb` + `img` + `uk` | **310.3 MB** |
| 例句精听 | 文本 + `ex` + `ex2` | **264.9 MB** |
| 完整离线 | 文本 + 全部媒体 | **658.0 MB** |
| 自定义 | 任意等级 × 任意媒体类型 | 见下表插值 |

### 分等级累计（含缩略图）

| 选到 | 累计体量 |
| --- | --- |
| A1 | 103.2 MB |
| A1–A2 | 197.4 MB |
| A1–B1 | 315.1 MB |
| A1–B2 | 490.4 MB |
| A1–C1 | 627.4 MB |
| A1–C2 | 650.7 MB |

**产品口径（建议默认）**：

- 默认只做「文本优先」（7.3 MB），这是离线可用的最低成本，也解决「断网连词表都打不开」。
- 媒体缓存默认**不自动开启**，由用户在缓存管理页按等级勾选。
- 单一方案体量上限默认 **512 MB**，超出时按 `last_used` 升序淘汰（与既有 books/reading 一致）。

## 6. 音频离线链路改造

现状 7 处 `AudioPlayer().setUrl(...)` 全流式。改造为统一入口：

```dart
// core/ports.dart 新增
abstract interface class MediaCache {
  Future<String?> localPath(String wordId, MediaKind kind);
  Future<MediaFetchResult> ensure(String wordId, MediaKind kind);
  Future<int> totalBytes();
  Future<void> clear({MediaKind? kind});
}
```

播放侧新增一个解析函数（纯逻辑，可单测）：

```dart
/// 有本地文件就返回 file://，否则返回远程 URL。
Uri resolveAudioUri({required String wordId, required MediaKind kind, required String? remoteUrl, required String? localPath});
```

7 个调用点改为：先 `localPath` → 命中走 `setFilePath`，未命中走原 `setUrl`（不因缓存未命中而阻塞播放）。

`word_prefetch.dart` 的缩略图预取改为「先查本地缓存，未命中才走 `CachedNetworkImageProvider`」。

## 7. 下载编排

- **并发**：每条媒体独立任务，并发上限 4（参照 `ReadingAssetCache._inflight` 的去重模式，扩成带并发闸门）。
- **进度**：`(done, total, bytes)` 三元组，复用 Reading 的 `(int,int)` 进度条模式。
- **断点续传**：单文件写入用 `.part` 临时名 + 完成后 rename，失败残留启动时清理。不做 HTTP Range（静态小文件，8–40 KB，续传收益低于复杂度）。
- **失败策略**：单条失败不中断整批，汇总 `succeeded / failed / errors`（与 `ReadingOfflinePackResult` 同构）。
- **容量回落**：写入后若超上限，按 `media.last_used` 升序删除文件并删行，`protect` 正在下载的 id。

## 8. 读取路径改造（离线优先）

`AtlasSource` 增加本地优先层：

```
MemoryCache → SQLite(index/entry) → 网络 → 回填 SQLite
```

- `loadIndex()`：DB 有且 `dataset.fetched_at` 在 TTL（建议 7 天）内 → 直接用；否则网络，成功后事务写入。
- `loadEntry(id)`：DB 命中直接返回；否则按 chunk 拉取并写入整块（100 词，一次写 100 行比逐条省事）。
- 网络失败且有 DB 数据 → 用旧数据并标记 `stale`（不弹错，与 `CachedBooksSource` 的「网络失败回退磁盘」一致）。

## 9. 授权红线

- 主词库 license = **CC BY 4.0**，可自由缓存。
- `paraphrase.json`（1.88 MB）与 `confusables.json`（274 KB）是**未授权私有数据**，现有数据源在 `load()` 第一行检查 `ContentPolicy.remoteCopyrightedEnabled`，未授权直接返回空列表且不发请求。
- **写库前必须重复一次该检查**：`OfflineCacheWriter.putExtras()` 入口断言 `ContentPolicy.remoteCopyrightedEnabled`，false 时抛/静默拒绝。
- 防御式：启动时若 `!remoteCopyrightedEnabled`，执行 `DELETE FROM ... WHERE table IN ('paraphrase','confusable')`，清掉调试构建可能留下的残留。
- 书房正文/音频属受版权内容，离线包入口已有 7 处 UI 门控；DB 化的章节登记沿用同一门控，且不把正文搬进 DB（仍走 `CachedBooksSource`）。

## 10. 实施阶段与分工

### P0 依赖 spike（阻塞项，必须先做）

- 在 `packages/storage` 落 drift 依赖与 v1 schema，`NativeDatabase.memory()` 跑通单测。
- 真跑：`packages/storage` 的 `flutter test`、`flutter build macos --debug --no-pub`、`flutter build apk --debug --no-pub`。
- 若 `sqlite3_flutter_libs 0.5.42` 在 AGP 9 下编译失败 → 见 §10.3 回退。

### P1 数据层

- schema + DAO（`packages/storage/lib/src/offline/`）：`OfflineCacheStore`，纯数据、无 UI。
- `AtlasSource` 本地优先装饰器 + TTL/stale 语义。
- 文本导入：索引 + 词条（可按等级限定）。

### P2 媒体层

- `MediaCache` 端口 + 文件缓存实现 + `media` 表登记 + 容量回落。
- 7 处播放调用点改造 + 缩略图预取改造。
- 批量下载编排器（并发 4、进度、失败汇总）。

### P3 UI 与文案

- Me 页新增 `CacheSection`（插在 `ExamSection` 与 `DataSection` 之间）：摘要行（已缓存 x 词 / 约 y MB）+ 入口。
- 缓存管理子页：等级多选（每级显示词数与体积）、媒体类型开关、预设方案、进度条、清理。
- i18n：`me.cache*` 约 18–22 个 key（zh/en 同步），文案可大量借义 `books.offline*`。

### P4 验证

- 断网场景：飞行模式下词表可浏览、词条可开、图可显、单词音频可播。
- 授权：未授权构建下 extras 表必须为空。
- 容量：超上限淘汰后 `totalBytes` 收敛。
- 全仓 14 目录回归 + 三平台构建。

### 10.3 回退预案（spike 结论：不启用）

P0/P1 数据层已在 `packages/storage` 跑通（8 表 4 索引、107 条测试全绿、`dart analyze` 零 issue），**未触发回退条件，不切换到 `sembast` / `hive_ce`**。

原预案的两点更正：

- 触发条件不再是「`sqlite3_flutter_libs 0.5.42` 编译失败」：该插件 `android/` 无 Kotlin/Java 源、只引 AAR，AGP 9 的 Kotlin 编译风险不适用（§3.1）。
- 真正可能先破的是 **Windows / Linux 的 CMake `FetchContent` 在受限网络下拉不到 sqlite.org 的 sqlite3 源码**。若发生，优先**预置 sqlite3 源码缓存**（把 `sqlite-autoconf-3520000.tar.gz` 放进构建机 / CMake 离线目录），而不是换数据库。

只有「`sqlite3` 这条原生链在本仓所有目标平台都不可用」时，才考虑 `sembast` / `hive_ce`：代价是失去 SQL 查询能力，需在 `word` 上用内存索引替代「按等级筛选」，方案不会失效、只是查询性能下降。

## 11. 验收标准

> 每条标注了范围：`✅ 已通过` 是 P0/P1 实测结论，`待 P2` / `待 P4` / `待统一验收` 是后续阶段才可判定的条目，不要当既成事实读。

1. ✅ 已通过（P0/P1）——`packages/storage` 新增测试覆盖：schema 建表、索引/词条往返、媒体登记与路径白名单、容量淘汰、授权拒绝、DB 损坏。其中 DB 损坏的行为是：**DAO 抛出明确异常（`SqliteException`），由上层装饰器降级为缓存未命中**；用户进度不受影响（仍在 `shared_preferences`）。
2. 待 P4——断网手工验证：飞行模式下打开 Atlas → 词表与词条正常；播放单词音频成功；短文已缓存的可读。
3. 待 P2——`media` 表与磁盘文件一致性：删除文件后下次读取自动剔除行并回源（参照 `CachedBooksSource` 的「记录被外部删除就剔除」）。**这是计划行为，尚未实现。**
4. 待统一验收——全仓 `flutter analyze` 零 issue，14 个测试目录全绿（当前仅 `packages/storage` 已验证）。
5. 待统一验收——三平台构建通过，macOS 签名产物可在沙盒内正常读写 `offline/` 目录。

## 12. 未决事项（需产品拍板）

| # | 问题 | 现状 | 建议 |
| --- | --- | --- | --- |
| 1 | 换词库后旧缓存保留还是清 | 无机制 | 保留（仅 open/private 两库，体量可控），清理走手动入口 |
| 2 | 缓存是否进备份 | 备份仅 progress+settings，30 MiB 上限 | 不进备份；仅备份「缓存选择偏好」 |
| 3 | 缩略图与全图是否都缓存 | 默认都缓存会多 73 MB | 默认只缓存实际用到的尺寸：网格用 thumb，详情页用 img |
| 4 | 是否引入联网状态提示 | 无 `connectivity_plus` | 暂不引入，靠 `stale` 标记静默降级 |
| 5 | 私有词库按等级缓存 | `voiced=0`，只有 img 位 | 私有库只开放「插画」一项，其他类型置灰 |
