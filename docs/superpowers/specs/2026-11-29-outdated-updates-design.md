# Outdated 更新页设计（短版）

## 意图和原因

当前 Outdated 页面把 `port outdated` 的输出解析为旧格式，因此在本机 MacPorts 2.12 上显示为空；同时页面只有升级按钮，没有检测 ports tree / selfupdate 新鲜度，也无法在页面内查看每个 outdated port 的细节。用户需要的是一个通用更新中心：动态检测当前 MacPorts 状态，展示每个可更新项目的细节，并直接提供更新操作。

## 目标

- 动态读取当前 MacPorts 的可更新端口、每个端口详情、ports tree 新鲜度。
- Outdated 页面内联展开每个 outdated 项目的细节。
- 每个项目提供单项升级按钮；页面提供全部升级按钮。
- 页面提供 Selfupdate 状态与操作，用于更新 ports tree / MacPorts 定义。
- 写操作沿用现有确认弹窗、提权策略、命令日志和操作后刷新逻辑。
- 不写死端口名、版本或更新列表；所有数据来自当前 MacPorts 环境。

## 非目标 / 反目标

- 不实现自定义 prefix。
- 不自动执行 selfupdate 或 upgrade；所有写操作必须显式确认。
- 不改变 `port info` / `port upgrade` 的底层语义。
- 不把外部 Markdown 工具、Homebrew 概念或固定版本表带进项目。

## 约束

- macOS 13+，Swift 5.9，SwiftUI + Foundation/Combine。
- Core 层保持可单测；新增解析和状态判断必须是纯函数。
- `PortOutputParser.parseOutdated` 必须兼容当前表格格式 `name installed < available` 和旧格式 `name @version (available: ...)`。
- `DoctorProbes.daysSinceSelfupdate()` 已存在，复用它检测 tree 新鲜度；不要再引入新的固定路径判断。
- 写操作通过 `PrivilegeExecutor` 与 `PendingWrite` 确认流程执行。

## 实现方案

考虑过三种方式：

1. **Outdated 页面内联展开详情（选定）**  
   在 Outdated 列表行内展开 `port -q info <name>` 的结果，显示版本、简介、主页、变体、依赖、平台、许可证、维护者。顶部显示 selfupdate 新鲜度与 Selfupdate 按钮，底部显示 Upgrade outdated。  
   优点：最符合“更新页面需要提供每个 outdated 项目细节”。  
   缺点：页面代码量和视图状态略多。

2. **复用右侧详情面板**  
   点击 outdated 行后在右侧 DetailPane 展示 `port info`。  
   优点：改动少；缺点：细节不在 Outdated 页面内，和你的选择不符。

3. **内联摘要 + 右侧完整详情**  
   两处都展示。  
   优点：信息最全；缺点：复杂且重复，不是当前目标。

选择方案 1。

## 怎么做

### Core 数据模型

- 扩展 `OutdatedPort`：保留 name、installedVersion、availableVersion；新增可选的预览字段（例如 summary、homepage、variants、dependencies），由异步详情加载填充。
- 扩展/复用 `PortDetail`：确认 `parseInfo` 支持当前 `port -q info` 输出；如需要，补充 `Runtime Dependencies` 解析。
- 新增 `UpdateStatus` 或等价模型：描述 tree 新鲜度（days）、是否建议 selfupdate、显示文本。
- 保持解析纯函数，并为表格格式、旧格式、无 outdated、selfupdate 新鲜度阈值写测试。

### Service 行为

- `loadOutdated()` 继续动态执行 `port outdated`。
- 新增 `loadOutdatedDetails(for:)`：执行 `port -q info <name>`，将解析结果写入 outdated 项的详情字段。
- 新增 `loadUpdateStatus()`：调用 `DoctorProbes.daysSinceSelfupdate()` 计算 tree 新鲜度。
- 新增 `pendingSelfupdate()` 已存在，Outdated 页面直接使用。
- 修正 `pendingUpgradeAll()`：使用官方推荐 selector `port upgrade outdated`，而不是 `port upgrade --all`。
- `executeWrite` 成功后刷新 installed、outdated、tree status；selfupdate 成功后再刷新 outdated。
- `bootstrap()` 在启用 outdated 检查时同样刷新 tree status。

### UI

- Outdated 页面顶部增加更新状态卡片：
  - “Ports tree is up to date / N days old / age unknown”；
  - “Selfupdate now” 按钮，走现有确认弹窗。
- 列表每行可展开：
  - 收起态：name、installed → available、Upgrade 按钮。
  - 展开态：summary、homepage、variants、dependencies、平台、许可证、维护者。
- 展开时懒加载详情；加载失败显示错误，不阻塞列表。
- 底部保留 “Upgrade all (n)” 按钮并改为 `port upgrade outdated`。

## 验证

- `swift test` 全部通过，包括新增解析/状态测试。
- 手动/集成检查：
  - Outdated 页面显示本机 73 个可升级项；
  - 展开任一项能看到 `port -q info` 详情；
  - 单项升级、Selfupdate、Upgrade all 都经过确认弹窗；
  - 命令日志显示实际命令与退出码。

请确认这份短设计；确认后我会调用 writing-plans 形成实现计划并开始编码。
