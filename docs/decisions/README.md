# 决策与实施方案（线上对齐）

> 本文汇总 3 个待拍板决策（D1/D2/D3）与版权合规分析，是 `docs/development-roadmap.md` 中"待确认"项的收敛结果。
> 每个决策的完整论证见同目录独立文档；本文给出**拍板结论、执行要点与对任务链的影响**。

---

## 决策总览

| 决策 | 问题 | **拍板结论** | 完整论证 |
| --- | --- | --- | --- |
| **D1** | Books/Reading 状态并入 `Progress` 还是独立存储 | **并入 `Progress`** + `@Default` 迁移；`BooksStore` 保留为委托 `ProgressStore` 的瘦门面 | [d1-storage.md](d1-storage.md) |
| **D2** | Learn 移除手动评分四按钮 | **默认自动评分**（P0）+ **opt-in 专家模式**（P2）；算法链路零改动 | [d2-rating.md](d2-rating.md) |
| **D3** | 星图移除还是并入图鉴视图 | **并入图鉴第三视图**（用户已定）；三步分期，先解循环依赖 | [d3-galaxy-merge.md](d3-galaxy-merge.md) |
| **版权** | Books/Reading 数据能否使用 | 词库 CC BY 4.0 可署名用；《小王子》为**受保护演绎作品**，仅内部验证可用、上架需授权链 | [licensing.md](licensing.md) |

---

## D1 — 状态并入 Progress（已拍板）

**结论**：Books 阅读状态与 Reading `drills` 全部并入 `Progress`，沿用单一 `ProgressStore` 与统一 JSON 备份；`BooksStore` 仅作委托门面，**取消独立 SharedPreferences key 与第二套备份格式**。

**理由（三条）**：
1. 备份导出/导入是用户可见的产品承诺（`me_page.dart`），独立 key 会让阅读进度/书签/答题记录游离于唯一备份之外，换设备静默丢失。
2. 迁移成本被高估：freezed `@Default` 已保证旧备份缺字段时自动补默认（`version ?? 2`、`typing ?? const []` 是现成先例），Flutter 端无存量独立 key 数据要搬。
3. 瘦门面保住模块边界：`feature_books` 仍与 `Progress` 结构解耦，不牺牲可测试性。

**对任务链调整**：
- BK-04（storage 独立 key 落盘）→ 改为"委托 `ProgressStore` 的瘦门面 + 700ms 防抖/已读判定"。
- BK-20 → 改名为"JSON 往返测试覆盖 books/drills 字段"，不再做独立备份格式。
- R1 新增 `Progress.drills` 字段沿用此结论；Reading 不设独立 store，直接用 `progressStoreProvider`。
- 章节正文/大对象**不进** `Progress`（仍走内存缓存），避免模型膨胀。

---

## D2 — 默认自动评分 + 专家模式（已拍板）

**结论**：采用方案 C 分两阶段——**P0 落地全自动评分主流程**（对齐线上、解锁 TL-03 下游任务链），**P2 提供"专家评分模式"开关**（默认关闭，开启后恢复四按钮 + 四档间隔预览 + 手动覆盖）。

**关键事实**：当前 `gradeFor` 本就是自动推荐主链路（`learn_controller.dart:218`），四按钮只是对推荐值的覆盖层（`:395`），`preview` 仅用于展示（不参与提交）。因此两阶段**均无需改动 FSRS 链路**，成本低。

**对任务链调整**：
- TL-03 重述为"默认自动闭环（P0）+ 专家模式可覆盖（P2）"，验收拆两段。
- 新增 **TL-03b**：`AppSettings.expertRating` 持久化 + 设置入口 + Learn 条件渲染（P2，依赖 TL-03/TL-28）。
- 澄清 TL-03 原文"移除四按钮"= 默认路径移除，`preview`/覆盖能力在专家模式保留，**不是从代码库彻底删除**。

**评分口径验收**（与线上一致）：答错→Again；提示→Hard；spell 且 ms<6000→Easy；spell>20000 或非 spell>9000→Hard；其余→Good。注意一个实现细节：非 spell 的 2500ms fast 阈值因 `gradeFor` 里 `&& kind == spell` 条件实际不触发 Easy，属线上同源行为，照搬即可。

---

## D3 — 星图并入图鉴视图（用户已定，一版方案）

完整方案见 [d3-galaxy-merge.md](d3-galaxy-merge.md)（620 行，含类签名/文件清单/代码片段/验收）。核心如下：

### 前置硬条件：解循环依赖
当前 `feature_galaxy → feature_atlas + feature_learn`（`feature_galaxy/pubspec.yaml:20-25`），若直接让 `feature_atlas` 依赖 `feature_galaxy` 会形成 pub 循环依赖。**Step 1 必须先做依赖反转**（抽出无依赖的 `GalaxyView` 组件 + 宿主回调注入），不可跳过。

### 三步分期（每步可独立编译/验收）

| Step | 内容 | 第 3 位 tab | 验收 |
| --- | --- | --- | --- |
| **Step 1** 结构并入（AT-06 + GAL-01 前半） | 解环 + 抽 `GalaxyView` + 图鉴三视图（grid/list/galaxy）+ 搜索 focus + 偏好持久化 | 仍为星图（旧 `GalaxyRoute` 兼容壳） | 图鉴内可切三视图；星图入口图鉴内+旧 tab 双可达；重启保持视图 |
| **Step 2** 导航让位（NAV-01/NAV-02，依赖书房骨架） | 删 `GalaxyRoute`、加 `ReadRoute`(/read)、`/galaxy` 重定向、shell 换图标与快捷键 | 书房（先占位壳） | 两端五项导航；`/galaxy` 深链落到图鉴 galaxy 视图；1~5 快捷键正确 |
| **Step 3** 手势增强（GAL-02，可选） | 拖拽旋转/wheel+pinch 缩放/dwell/两段式点击；`GalaxyPage` 标 deprecated | 不变 | 手势状态机按 me-galaxy.md §5.3 逐条验收；拖动不误触词卡 |

### 关键设计决策（lead 确认）
1. **视图偏好放 `AppSettings.view`**（`@Default('grid')`），不新建独立 key——沿用统一设置/备份链路，随备份跨设备一致，旧备份自动回落无需 version 迁移。URL `?view=` 只做会话覆盖/深链。
2. **旧 `/galaxy` 重定向**用 auto_route 11 内置 `RedirectRoute(path:'/galaxy', redirectTo:'/atlas?view=galaxy')`（已核实 `auto_route_config.dart:315` 支持）。⚠️ 不确定点：根级 fullMatch 重定向到 `MainRoute` 子路由 + query 合并行为，Step 2 需真机实测；回退方案是保留一个 wrapper 页 `pushReplace` 到图鉴。
3. **本期不补 GAL-02 手势**（Step 1/2 保持 `onTapUp` 点击拾取），避免结构迁移被渲染/拾取复杂度阻塞；Step 2 后星图仍可通过图鉴 galaxy 视图到达，不存在功能临时消失。
4. **搜索 focus**：复用 `AtlasState.filtered`（`atlas_controller.dart:6-31`）的 id 集合传入 `GalaxyView`，高亮命中星点并取均值坐标居中；当前无 flyTo 相机，最小可行即"高亮+居中"，不做 3D 飞行。
5. **过渡期不让位**：书房模块未落地前第 3 位 tab 继续指向星图兼容壳，书房骨架就绪后一次性换 `ReadRoute`，避免中间态"星图无处可达"。

---

## 版权合规结论（重要更正）

> ⚠️ **早期"《小王子》为原创占位文本"的判断已证伪**：那句文案只存在于 fixture（预览）分支，而 `fixture` 在生产路径恒为 `false`，是死代码。线上真实版本说明是「Antoine de Saint-Exupéry 原著 · 据法文原作 · 本站新译」——即**受著作权保护的翻译演绎作品**。更正依据见 [licensing.md](licensing.md) §2.1。

| 资产 | 内部验证 | 测试分发 | 正式上架 |
| --- | --- | --- | --- |
| 仓库代码（MIT） | ✅ | ✅ 保留版权声明 | ✅ 保留 LICENSE |
| 词库文本/插画/录音（CC BY 4.0） | ✅ | ✅ 署名 | ✅ 署名+修改声明 |
| Reading 271 篇短文 | ⚠️ | 需授权确认 | 需授权确认 |
| **Books《小王子》正文/音频/封面** | ⚠️ **仅内部不分发** | ❌ 需授权 | ❌ **高风险勿用** |
| 8 本名著元数据 | ✅ | ✅ | ✅（简介自行改写） |
| 8 本名著封面图 | ⚠️ 内部 | 需授权/自绘替换 | 需授权/自绘替换 |
| 界面声音 sfx | ✅ | 需授权确认 | 需授权确认 |

**正式上架前必做**：①《小王子》翻译权授权链 + 分辖区法务确认（作者卒于 1944，中国大陆原著已 PD，但法国/欧盟可能保护至约 2032）；②《老人与海》原著仍在版权期（美国至 2048），需出版方授权或换书；③ Reading 短文确认权利归属。技术验证阶段可用隔离的 `BooksSource`（fixture/remote 分离）避免数据硬编码进正式产物。

---

## 对路线图的净影响

- D1/D2/D3 三项从"待确认"转为"已定"，`development-roadmap.md` §5 已同步。
- Phase 0 模型：新增 `AppSettings.view`、`Progress.drills`、`Progress.books`（带 `@Default`，无需 version 迁移）。
- Phase 1 解锁：D2 方案 C 的 P0 自动评分 = TL-03，下游 TL-04/TL-09 可推进；D3 Step 1 是 AT-06/GAL-01 前置。
- 新增任务：**TL-03b**（专家模式，P2）；BK-04/BK-20 按 D1 调整语义；NAV-01/NAV-02 按 D3 Step 2。
- 版权风险等级上调：Books 正式分发从"需确认"升为"高风险勿用"，技术验证需用隔离数据源。

## 文档索引

- [architecture.md](../architecture.md) / [development-roadmap.md](../development-roadmap.md)：全局架构与任务总表
- [research/](../research/)：四份模块一手调研（today-learn / atlas-books / practice-reading / me-galaxy）
- 本目录：[d1-storage.md](d1-storage.md) · [d2-rating.md](d2-rating.md) · [d3-galaxy-merge.md](d3-galaxy-merge.md) · [licensing.md](licensing.md)
