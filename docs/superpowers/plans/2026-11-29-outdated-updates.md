# Outdated 更新中心实现计划

> **面向 AI 代理的工作者：** 必需子技能：使用 subagent-driven-development（推荐）或 executing-plans 逐任务实现此计划。步骤使用复选框（`- [ ]`）语法来跟踪进度。

**目标：** 让 Outdated 页面通用、动态地检测当前 MacPorts 的可更新端口和 ports tree 新鲜度，并在页面内展示每个 outdated 项目细节与更新操作。

**架构：** Core 层继续负责调用 `port`、解析输出、暴露纯数据模型；SwiftUI 层只消费服务状态与 `PendingWrite`。Outdated 页面使用可展开行懒加载 `port -q info <name>`，同时显示 selfupdate 新鲜度。所有写操作复用现有确认弹窗、提权与日志流程。

**技术栈：** Swift 5.9、SwiftUI、Foundation/Combine、swift-testing、macOS 13+。

**规格：** `docs/superpowers/specs/2026-11-29-outdated-updates-design.md`

## 全局约束

- macOS 13+，Swift 5.9，SwiftUI + Foundation/Combine。
- 不写死端口名、版本或更新列表；所有数据来自当前 MacPorts 环境。
- `port outdated` 解析必须兼容当前表格格式 `name installed < available` 和旧格式 `name @version (available: ...)`。
- 所有写操作必须通过现有 `PendingWrite` 确认弹窗、`PrivilegeExecutor` 和命令日志。
- 不自动执行 selfupdate 或 upgrade；用户必须显式点击并确认。
- 不支持自定义 prefix；沿用 `/opt/local` 默认安装。
- 写操作成功后必须刷新相关只读状态。

## 审查重点（Review Focus）

- 当前 MacPorts 2.12 的 `port outdated` 表格输出（含尾随空格、header 行）必须解析成完整列表，不能为空。
- `port -q info <name>` 的 `Runtime Dependencies` 等新字段不能丢失，展开详情应显示有意义的依赖与摘要。
- `port upgrade outdated` 是官方推荐的全部升级方式；不能误用不存在的 `port upgrade --all`。
- Selfupdate 只通过显式确认执行；执行成功或失败都必须反映到状态与日志，不能静默失败。
- 某个项目详情加载失败时，Outdated 列表仍可用，不能让整页崩溃或清空列表。

---

### 任务 1：兼容 `port outdated` 当前输出格式

**文件：**
- 修改：`Sources/MacPortsUICore/Parsers.swift`
- 测试：`Tests/MacPortsUITests/ParsersTests.swift`

- [x] **步骤 1：编写失败的测试**

已在 `ParsersTests.swift` 增加 `parsesOutdatedTableFormat`，使用真实格式：

```swift
The following installed ports are outdated:
aom                            3.15.1_0 < 3.15.3_0
openssl                        3_32 < 3_33
sqlite3                        3.53.4_0 < 3.54.1_1
```

断言 3 项，并断言 name、installedVersion、availableVersion。

- [x] **步骤 2：运行测试验证失败**

运行：`swift test --filter ParsersTests/parsesOutdatedTableFormat`

已确认失败：`(parsed.count → 0) == 3`。

- [x] **步骤 3：在 `Sources/MacPortsUICore/Parsers.swift` 中实现兼容解析**

`parseOutdated(_:)` 先匹配表格格式 `^\s*(\S+)\s+(\S+)\s*<\s*(\S+)\s*$`，再回退到旧格式 `^\s*(\S+) @(\S+?)\s*\(available:\s*(\S+)\)\s*$`。

- [x] **步骤 4：运行测试验证通过**

运行：`swift test`

已确认 47 个测试全部通过。

- [ ] **步骤 5：Commit**

```bash
git add Sources/MacPortsUICore/Parsers.swift Tests/MacPortsUITests/ParsersTests.swift
git commit -m "fix: parse current port outdated output"
```

### 任务 2：丰富 outdated 详情模型与解析

**文件：**
- 修改：`Sources/MacPortsUICore/Models.swift`
- 修改：`Sources/MacPortsUICore/Parsers.swift`
- 测试：`Tests/MacPortsUITests/ParsersTests.swift`

- [ ] **步骤 1：编写失败的测试**

在 `ParsersTests.swift` 增加测试 `parsesRuntimeDependencies`：

```swift
let text = """
py314-docutils @0.23 (python, textproc)
Build Dependencies:   py314-build, py314-installer, py314-flit_core
Library Dependencies: python314
Runtime Dependencies: py314-roman, docutils_select
"""
let d = try #require(PortOutputParser.parseInfo(text))
#expect(d.runtimeDeps == ["py314-roman", "docutils_select"])
```

再增加测试 `parsesOutdatedDetailFields`，验证当前表格行可映射到 `OutdatedPort` 的详情字段（该测试只验证模型可用，不依赖网络/进程）：构造 `OutdatedPort(name:installedVersion:availableVersion:summary:homepage:variants:dependencies:platforms:license:maintainers:)`，断言字段保存正确。

- [ ] **步骤 2：运行测试验证失败**

运行：`swift test --filter ParsersTests/parsesRuntimeDependencies`

预期：编译失败，因为 `PortDetail.runtimeDeps` 和扩展后的 `OutdatedPort` 初始化器还不存在。

- [ ] **步骤 3：实现模型与解析**

在 `Models.swift`：

- 给 `PortDetail` 添加 `public let runtimeDeps: [String]`。
- 更新 `PortDetail.init`，新增参数 `runtimeDeps: [String] = []`，放在 `libraryDeps` 之后。
- `allDependencies` 改为 `(extractDeps + buildDeps + libraryDeps + runtimeDeps).uniqued()`。
- 给 `OutdatedPort` 添加可选展示字段：`summary: String?`、`homepage: String?`、`variants: [String]`、`dependencies: [String]`、`platforms: [String]`、`license: String?`、`maintainers: [String]`。
- 更新 `OutdatedPort.init` 签名：前三个参数必填，新参数全部有默认值；保留现有调用点无需修改。

在 `Parsers.swift`：

- `parseInfo` 增加 `var runtimeDeps: [String] = []`。
- `switch true` 中增加 `case line.hasPrefix("Runtime Dependencies:")`，用 `list(tail(line, "Runtime Dependencies:"))` 填充。
- 构造 `PortDetail` 时传入 `runtimeDeps: runtimeDeps`。

- [ ] **步骤 4：运行测试验证通过**

运行：`swift test`

预期：PASS，所有既有测试仍通过。

- [ ] **步骤 5：Commit**

```bash
git add Sources/MacPortsUICore/Models.swift Sources/MacPortsUICore/Parsers.swift Tests/MacPortsUITests/ParsersTests.swift
git commit -m "feat: add outdated detail fields"
```

### 任务 3：Service 层加载状态与更新命令

**文件：**
- 修改：`Sources/MacPortsUICore/MacPortsService.swift`
- 测试：`Tests/MacPortsUITests/UpdateStatusTests.swift`（新建）

- [ ] **步骤 1：编写失败的测试**

新建 `UpdateStatusTests.swift`，测试纯状态判断函数：

```swift
@Test func updateStatusFreshTree() {
    let s = UpdateStatus.evaluate(daysSinceSelfupdate: 5)
    #expect(s.needsSelfupdate == false)
    #expect(s.title.contains("up to date"))
}

@Test func updateStatusStaleTree() {
    let s = UpdateStatus.evaluate(daysSinceSelfupdate: 45)
    #expect(s.needsSelfupdate == true)
    #expect(s.title.contains("days old"))
}

@Test func updateStatusUnknownTree() {
    let s = UpdateStatus.evaluate(daysSinceSelfupdate: nil)
    #expect(s.needsSelfupdate == true)
    #expect(s.detail.contains("unknown"))
}
```

- [ ] **步骤 2：运行测试验证失败**

运行：`swift test --filter UpdateStatusTests`

预期：编译失败，因为 `UpdateStatus` 不存在。

- [ ] **步骤 3：实现 `UpdateStatus` 与服务方法**

在 `MacPortsService.swift`（或同目录新增 `UpdateStatus.swift`，若选择新增文件需同步更新计划/commit 命令）：

```swift
public struct UpdateStatus: Sendable {
    public let title: String
    public let detail: String
    public let needsSelfupdate: Bool
    public static func evaluate(daysSinceSelfupdate: Double?) -> UpdateStatus
}
```

阈值：`< 30` 天为 up to date，`>= 30` 天为 stale，`nil` 为 unknown 且建议 selfupdate。

在 `MacPortsService` 中：

- 添加 `@Published public var updateStatus: UpdateStatus = .evaluate(daysSinceSelfupdate: nil)`。
- 添加 `@discardableResult public func loadUpdateStatus() async -> UpdateStatus`，在 detached task 中调用 `DoctorProbes.daysSinceSelfupdate()`。
- 添加 `@discardableResult public func loadOutdatedDetails(for name: String) async -> PortDetail?`，调用 `runAndLog(["-q", "info", name])`，解析后把字段写回 `outdatedPorts` 中同名项；不要清空 `outdatedPorts`。
- 修改 `pendingUpgradeAll()`：args 改为 `["upgrade", "outdated"]`，title 保持 `"Upgrade all outdated ports"`。
- `bootstrap()` 在 `settings.autoRefreshOutdated` 为 true 时调用 `loadUpdateStatus()`。
- `executeWrite(_:password:)` 成功后：除 `loadInstalled()`、`loadOutdated()` 外，还调用 `loadUpdateStatus()`。

- [ ] **步骤 4：运行测试验证通过**

运行：`swift test`

预期：PASS；`DetailActionTests` 等既有测试仍通过。

- [ ] **步骤 5：Commit**

```bash
git add Sources/MacPortsUICore/MacPortsService.swift Tests/MacPortsUITests/UpdateStatusTests.swift
git commit -m "feat: add update center service state"
```

### 任务 4：Outdated 页面内联详情与更新按钮

**文件：**
- 修改：`Sources/MacPortsUI/Views/CenterPages.swift`
- 测试：无 SwiftUI 单元测试；用 `swift build` 与运行检查验证

- [ ] **步骤 1：编写失败测试（编译期契约）**

在 `CenterPages.swift` 的 `OutdatedPage` 中先改视图调用：

- 使用 `@State private var expandedPort: String?`。
- 列表行改调用新的 `OutdatedRow` 视图，签名：

```swift
OutdatedRow(
    port: p,
    isExpanded: expandedPort == p.name,
    detail: service.outdatedPorts.first { $0.name == p.name },
    onToggle: { ... },
    onUpgrade: { onRequestWrite(service.pendingUpgrade(p.name)) }
)
```

单独定义：

```swift
private struct OutdatedRow: View {
    let port: OutdatedPort
    let isExpanded: Bool
    let detail: OutdatedPort?
    let onToggle: () -> Void
    let onUpgrade: () -> Void
}
```

此时 `OutdatedRow` 尚不存在，运行 `swift build` 应编译失败。

- [ ] **步骤 2：运行验证失败**

运行：`swift build`

预期：编译失败，提示 `OutdatedRow` 未定义或参数不匹配。

- [ ] **步骤 3：实现 UI**

在 `OutdatedPage`：

- 顶部增加状态区：显示 `service.updateStatus.title` 与 `detail`；若 `needsSelfupdate` 为 true，显示 `Selfupdate now` 按钮，点击调用 `onRequestWrite(service.pendingSelfupdate())`。
- 列表每行显示 name、`installedVersion → availableVersion`、展开按钮和 `Upgrade` 按钮。
- 展开时调用 `Task { await service.loadOutdatedDetails(for: port.name) }`，并展示 `detail` 中的 summary、homepage、variants、dependencies、platforms、license、maintainers。
- 底部 `Upgrade all (n)` 继续调用 `onRequestWrite(service.pendingUpgradeAll())`。
- 点击展开时必须避免同时触发选中详情；本任务不修改右侧 DetailPane。

- [ ] **步骤 4：运行构建和完整测试验证通过**

运行：

```bash
swift build
swift test
```

预期：两者均成功；`swift test` 所有测试通过。

- [ ] **步骤 5：Commit**

```bash
git add Sources/MacPortsUI/Views/CenterPages.swift
git commit -m "feat: expand outdated details in update page"
```

### 任务 5：端到端验证与使用说明

**文件：**
- 修改：`README.md`（仅补充运行说明，如必要）
- 不修改生产代码，除非验证暴露缺陷

- [ ] **步骤 1：构建与测试**

运行：

```bash
swift build
swift test
```

预期：构建成功，测试全绿。

- [ ] **步骤 2：验证本机动态检测**

运行应用并进入 Outdated 页面：

```bash
swift run MacPortsUI
```

检查：

- 页面显示本机 `port outdated` 的 73 项（数量随本机状态动态变化，不写死）。
- 展开任一项显示 `port -q info` 细节。
- 顶部显示 tree freshness 状态和 Selfupdate 按钮。
- 单项 Upgrade、Upgrade all、Selfupdate 都打开确认弹窗。
- 命令日志包含实际执行的命令和退出码。

- [ ] **步骤 3：修复验证中发现的问题**

若验证发现缺陷，在对应任务文件中用 TDD 方式补测试并修复；不要绕过根因。

- [ ] **步骤 4：Commit（如有文档或修复变更）**

```bash
git add README.md <changed-files>
git commit -m "docs: document update center behavior"
```

---

## 执行交接

计划已完成并保存到 `docs/superpowers/plans/2026-11-29-outdated-updates.md`。

由于你已给出执行方式倾向为继续在当前会话实现，我将使用 **executing-plans** 技能逐任务实现。
