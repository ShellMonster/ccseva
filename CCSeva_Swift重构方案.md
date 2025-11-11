# CCSeva Electron → Swift 原生应用1:1重构完整方案

## 📋 项目定位

- **目标**: 1:1功能重构，采用SwiftUI原生风格
- **系统**: macOS 13+ (Ventura)
- **数据源**: 直接解析JSONL文件 (~/.claude/usage_*.jsonl)
- **功能范围**: 完整功能实现 (菜单栏+所有Tab页面)
- **性能目标**: 相比Electron版本降低内存占用80%+

---

## 🏗️ 项目结构与架构

```
CCSeva_Swift/
├── App/
│   ├── CCSevaApp.swift                    # 应用入口与AppDelegate
│   └── AppDelegate.swift                  # macOS应用委托
├── Core/
│   ├── Models/
│   │   ├── UsageModels.swift              # 使用统计相关模型
│   │   ├── SessionModels.swift            # 会话数据模型
│   │   ├── AppSettings.swift              # 应用设置模型
│   │   └── ChartData.swift                # 图表数据模型
│   └── Services/
│       ├── CCUsageService.swift           # JSONL解析与数据处理
│       ├── SettingsService.swift          # 用户偏好持久化
│       ├── NotificationService.swift      # macOS通知管理
│       └── ResetTimeService.swift         # 重置时间计算
├── State/
│   └── AppState.swift                     # 全局状态管理
├── UI/
│   ├── Views/
│   │   ├── MainContentView.swift          # 主容器视图
│   │   ├── Dashboard/
│   │   │   ├── DashboardView.swift
│   │   │   ├── CircularProgressChart.swift
│   │   │   ├── KeyMetricsRow.swift
│   │   │   └── ModelUsageItem.swift
│   │   ├── Analytics/
│   │   │   ├── AnalyticsView.swift
│   │   │   ├── AreaChartView.swift
│   │   │   ├── LineChartView.swift
│   │   │   ├── BarChartView.swift
│   │   │   ├── DonutChartView.swift
│   │   │   └── ControlTabs.swift
│   │   ├── SettingsPanel.swift
│   │   ├── TerminalView.swift
│   │   ├── LiveMonitoringView.swift
│   │   ├── NavigationTabs.swift
│   │   ├── LoadingScreen.swift
│   │   └── ErrorStateView.swift
│   ├── Components/
│   │   ├── StatCard.swift                 # 统计卡片组件
│   │   ├── GlassCard.swift                # 玻璃态卡片
│   │   ├── ProgressBar.swift              # 进度条组件
│   │   ├── ToastNotification.swift        # Toast通知组件
│   │   └── LoadingIndicator.swift         # 加载指示器
│   └── Styles/
│       ├── Colors.swift                   # 颜色系统
│       ├── Fonts.swift                    # 字体定义
│       └── ViewModifiers.swift            # 自定义修饰符
└── Utilities/
    ├── JSONLParser.swift                  # JSONL解析工具
    ├── DateFormatter.swift                # 日期格式化
    └── FileManager+Extensions.swift       # 文件管理扩展
```

---

## 📊 分阶段实施计划

### 阶段0: 项目初始化 (1-2天)

#### 0.1 清理Xcode模板
- 删除CoreData相关代码
- 删除示例ContentView
- 重建项目目录结构

#### 0.2 创建核心数据模型

**UsageModels.swift** - 使用统计主模型
```swift
struct UsageStats: Codable {
    var totalTokens: Int
    var totalCost: Double
    var percentageUsed: Double
    var currentPlan: Plan
    var tokenLimit: Int
    var burnRate: Double           // tokens/hour
    var remainingHours: Double?    // 到达限制的小时数
    var dailyUsage: [DailyData]
    var modelBreakdown: [ModelUsageDetail]
    var sessionBlocks: [SessionBlock]
    var resetTime: String?         // "X小时Y分钟"格式
}

struct ModelUsageDetail: Codable, Identifiable {
    let id = UUID()
    var modelName: String
    var inputTokens: Int
    var outputTokens: Int
    var cacheReadTokens: Int
    var cacheCreationTokens: Int

    var totalTokens: Int {
        inputTokens + outputTokens + cacheReadTokens + cacheCreationTokens
    }
    var costUSD: Double
}

struct DailyData: Codable, Identifiable {
    let id = UUID()
    var date: Date
    var totalTokens: Int
    var totalCost: Double
    var inputTokens: Int
    var outputTokens: Int
}
```

**SessionModels.swift** - 会话级别数据
```swift
struct SessionBlock: Codable, Identifiable {
    let id: String
    var startTime: Date
    var endTime: Date
    var isActive: Bool
    var isGap: Bool
    var entries: [UsageEntry]
    var tokenCounts: TokenCounts
    var costUSD: Double
    var models: [String]

    var tokenCount: Int {
        tokenCounts.input + tokenCounts.output +
        tokenCounts.cacheRead + tokenCounts.cacheCreation
    }
}

struct UsageEntry: Codable {
    var timestamp: Date
    var model: String
    var inputTokens: Int
    var outputTokens: Int
    var cacheCreationTokens: Int
    var cacheReadTokens: Int
    var costUSD: Double
}

struct TokenCounts: Codable {
    var input: Int
    var output: Int
    var cacheRead: Int
    var cacheCreation: Int
}
```

**AppSettings.swift** - 应用设置模型
```swift
enum Plan: String, Codable, CaseIterable {
    case auto = "auto"
    case pro = "pro"      // 7k
    case max5 = "max5"    // 35k
    case max20 = "max20"  // 140k
    case custom = "custom"

    var tokenLimit: Int {
        switch self {
        case .pro: return 7000
        case .max5: return 35000
        case .max20: return 140000
        default: return 0
        }
    }
}

struct Preferences: Codable {
    var timezone: String = TimeZone.current.identifier
    var plan: Plan = .auto
    var customTokenLimit: Int = 0
    var menuBarDisplayMode: DisplayMode = .percentage
    var language: String = "en"
    var notificationEnabled: Bool = true
    var enabledNotifications70: Bool = true
    var enabledNotifications90: Bool = true
}

enum DisplayMode: String, Codable {
    case percentage = "percentage"
    case cost = "cost"
    case alternate = "alternate"
}
```

#### 0.3 配置项目基础

- 创建目录结构
- 设置minimum deployment target为macOS 13
- 配置Bundle ID

---

### 阶段1: 基础架构与菜单栏 (3-5天)

#### 1.1 JSONL解析服务

**CCUsageService.swift** 核心功能：
- `loadUsageData()` - 读取JSONL文件并计算统计
- `calculatePlan()` - 根据token限制推断用户计划
- `calculateBurnRate()` - 基于过去24小时计算token/hour
- `parseJSONL(at:)` - 解析JSONL格式文件
- 3秒缓存机制

**JSONLParser.swift** 辅助工具：
- 逐行解析JSONL
- 错误处理与验证
- 日期格式转换

#### 1.2 菜单栏与窗口管理

**AppDelegate.swift** - macOS应用生命周期
```swift
class AppDelegate: NSObject, NSApplicationDelegate {
    var statusBarController: StatusBarController?
    var appState: AppState!

    func applicationDidFinishLaunching(_ notification: Notification) {
        // 初始化全局状态
        appState = AppState()

        // 创建菜单栏
        statusBarController = StatusBarController(appState: appState)

        // 请求通知权限
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        return false  // 关闭窗口后应用继续运行
    }
}
```

**StatusBarController.swift** - 菜单栏控制
- NSStatusBar集成
- Popover窗口管理
- 菜单栏文本动态更新 (3种模式切换)
- 右键菜单 (刷新/退出)

#### 1.3 全局状态管理

**AppState.swift** - 核心状态容器
```swift
class AppState: ObservableObject {
    @Published var stats: UsageStats?
    @Published var preferences: Preferences
    @Published var isLoading = false
    @Published var currentError: String?
    @Published var currentView: ViewType = .dashboard

    private let usageService = CCUsageService()
    private let settingsService = SettingsService()
    private let notificationService = NotificationService()
    private var refreshTimer: Timer?

    init() {
        self.preferences = SettingsService.loadPreferences()
        Task { await self.refreshData() }
        setupAutoRefresh()
    }

    private func setupAutoRefresh() {
        // 30秒轮询
        refreshTimer = Timer.scheduledTimer(withTimeInterval: 30, block: { [weak self] _ in
            Task { await self?.refreshData() }
        })
    }

    @MainActor
    func refreshData() async {
        isLoading = true
        defer { isLoading = false }

        do {
            self.stats = try await usageService.fetchUsageStats()
            self.currentError = nil

            // 触发通知检查
            if let stats = stats {
                notificationService.checkAndNotify(
                    stats: stats,
                    preferences: preferences
                )
            }
        } catch {
            self.currentError = error.localizedDescription
        }
    }

    func savePreferences() {
        SettingsService.savePreferences(preferences)
    }
}

enum ViewType: String {
    case dashboard
    case analytics
    case terminal
    case liveMonitoring = "live_monitoring"
    case settings
}
```

---

### 阶段2: Dashboard仪表板 (5-7天)

#### 2.1 Dashboard主视图结构

**DashboardView.swift**
- 圆形进度图占比约30%
- 关键指标卡片网格 2x2
- 模型使用详情列表
- 完整的数据流从AppState到子组件

#### 2.2 核心组件实现

**CircularProgressChart.swift** - 圆形进度图
```swift
struct CircularProgressChart: View {
    let percentage: Double
    let status: UsageStatus
    let label: String

    var body: some View {
        ZStack {
            // 背景圆环
            Circle()
                .stroke(Color.gray.opacity(0.2), lineWidth: 12)

            // 进度圆环
            Circle()
                .trim(from: 0, to: min(percentage / 100, 1))
                .stroke(status.color, style: StrokeStyle(lineWidth: 12, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .animation(.easeOut(duration: 1), value: percentage)

            // 中心内容
            VStack(spacing: 8) {
                Text("\(Int(percentage))%")
                    .font(.system(size: 48, weight: .bold, design: .monospaced))

                Text(label)
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
        }
        .aspectRatio(1, contentMode: .fit)
    }
}

enum UsageStatus {
    case safe, warning, critical

    var color: Color {
        switch self {
        case .safe: return .green
        case .warning: return .orange
        case .critical: return .red
        }
    }
}
```

**KeyMetricsRow.swift** - 关键指标卡片
- 2x2网格布局
- 四个关键指标: Plan / Burn Rate / Time Left / Cost Today
- 彩色图标与背景

**ModelUsageItem.swift** - 模型使用项
- 显示模型名称
- 输入/输出/缓存token分解
- 成本显示
- 可交互选择

---

### 阶段3: Analytics分析视图 (7-10天)

#### 3.1 图表绘制技术

使用SwiftUI Canvas实现所有图表:
- **面积图** (Area Chart): 历史token使用趋势
- **折线图** (Line Chart): 成本变化趋势
- **柱状图** (Bar Chart): 每日token对比
- **甜甜圈图** (Donut Chart): 模型分布占比

#### 3.2 关键功能

**ControlTabs.swift** - 控制选项卡
- 图表类型切换 (Area/Line/Bar)
- 时间范围选择 (Today/7Days/30Days/All)
- 指标选择 (Tokens/Cost)

**AreaChartView.swift** - 面积图实现
```swift
struct AreaChartView: View {
    let dataPoints: [ChartPoint]
    let height: CGFloat = 240

    var body: some View {
        Canvas { context, size in
            guard !dataPoints.isEmpty else { return }

            let maxValue = dataPoints.map { $0.value }.max() ?? 1
            let padding: CGFloat = 30
            let plotWidth = size.width - padding * 2
            let plotHeight = size.height - padding * 2

            // 绘制网格
            for i in 0...5 {
                let y = padding + CGFloat(i) / 5 * plotHeight
                var path = Path()
                path.move(to: CGPoint(x: padding, y: y))
                path.addLine(to: CGPoint(x: size.width - padding, y: y))
                context.stroke(path, with: .color(.gray.opacity(0.2)), lineWidth: 0.5)
            }

            // 计算点坐标
            var points: [CGPoint] = []
            for (index, point) in dataPoints.enumerated() {
                let x = padding + CGFloat(index) / CGFloat(dataPoints.count - 1) * plotWidth
                let normalizedValue = point.value / maxValue
                let y = size.height - padding - normalizedValue * plotHeight
                points.append(CGPoint(x: x, y: y))
            }

            // 绘制面积填充
            var areaPath = Path()
            areaPath.move(to: CGPoint(x: padding, y: size.height - padding))
            for point in points {
                areaPath.addLine(to: point)
            }
            areaPath.addLine(to: CGPoint(x: size.width - padding, y: size.height - padding))
            areaPath.closeSubpath()

            context.fill(areaPath, with: .linearGradient(
                Gradient(colors: [.blue.opacity(0.4), .blue.opacity(0.05)]),
                startPoint: CGPoint(x: 0, y: padding),
                endPoint: CGPoint(x: 0, y: size.height - padding)
            ))

            // 绘制线条和数据点
            var linePath = Path()
            if let first = points.first {
                linePath.move(to: first)
            }
            for point in points.dropFirst() {
                linePath.addLine(to: point)
            }
            context.stroke(linePath, with: .color(.blue), lineWidth: 2)

            // 绘制数据点圆点
            for point in points {
                let rect = CGRect(x: point.x - 4, y: point.y - 4, width: 8, height: 8)
                context.fill(Path(ellipseIn: rect), with: .color(.blue))
            }
        }
        .frame(height: height)
        .background(Color(.controlBackgroundColor))
        .cornerRadius(12)
    }
}

struct ChartPoint: Identifiable {
    let id = UUID()
    let date: Date
    let value: Double
}
```

**DonutChartView.swift** - 甜甜圈图实现
- 计算每个模型的占比
- 动态着色 (循环使用6种颜色)
- 中心显示总token数

---

### 阶段4: 设置面板与通知系统 (3-5天)

#### 4.1 SettingsPanel.swift

**功能模块:**
1. 时区显示 (自动检测)
2. Claude计划选择
   - Auto-detect
   - Pro (7k tokens/day)
   - Max5 (35k tokens/day)
   - Max20 (140k tokens/day)
   - Custom (自定义)
3. 菜单栏显示模式
   - Percentage Only
   - Cost Only
   - Alternate (3秒切换)
4. 通知设置
   - 70% 警告启用/禁用
   - 90% 严重启用/禁用
5. 语言选择 (English / 简体中文)

#### 4.2 NotificationService.swift

**通知逻辑:**
```swift
class NotificationService: ObservableObject {
    private var lastNotificationTime: Date?
    private let cooldownDuration: TimeInterval = 300  // 5分钟冷却
    private var lastWarningLevel: Int = 0  // 0=safe, 1=warning, 2=critical

    func checkAndNotify(stats: UsageStats, preferences: Preferences) {
        let percentage = stats.percentageUsed
        let now = Date()

        // 检查冷却时间
        if let lastTime = lastNotificationTime,
           now.timeIntervalSince(lastTime) < cooldownDuration {
            return
        }

        var shouldNotify = false
        var title = ""
        var message = ""

        // 90% 严重警告
        if percentage >= 90 && lastWarningLevel < 2 && preferences.enabledNotifications90 {
            shouldNotify = true
            lastWarningLevel = 2
            title = "🚨 Critical Usage"
            message = "You've used \(Int(percentage))% of your tokens!"
        }
        // 70% 普通警告
        else if percentage >= 70 && lastWarningLevel < 1 && preferences.enabledNotifications70 {
            shouldNotify = true
            lastWarningLevel = 1
            title = "⚠️ Usage Warning"
            message = "You've used \(Int(percentage))% of your tokens."
        }
        // 低于70% 重置
        else if percentage < 70 {
            lastWarningLevel = 0
        }

        if shouldNotify {
            sendNotification(title: title, message: message)
            lastNotificationTime = now
        }
    }

    private func sendNotification(title: String, message: String) {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = message
        content.sound = .default

        let request = UNNotificationRequest(
            identifier: UUID().uuidString,
            content: content,
            trigger: nil
        )

        UNUserNotificationCenter.current().add(request)
    }
}
```

---

### 阶段5: 其他Tab页面 (3-5天)

#### 5.1 TerminalView.swift

模拟终端风格的数据展示:
- 黑色背景 + 绿色/青色文字
- 以键值对形式显示数据
- 显示内容:
  - plan (当前计划)
  - total_tokens (总token数)
  - percentage (使用百分比)
  - burn_rate (燃烧速率)
  - cost_today (今日成本)
  - hours_remaining (剩余小时数)

#### 5.2 LiveMonitoringView.swift

实时监控视图:
- 显示最近5个活动会话块
- 每个会话块显示:
  - 开始时间
  - 活跃状态 (绿色点表示活跃)
  - Token数量
  - 成本
- 每秒更新一次展示时间

#### 5.3 NavigationTabs.swift

选项卡导航:
- Segmented Control或Tab按钮
- 5个选项卡:
  1. Dashboard (仪表板)
  2. Analytics (分析)
  3. Terminal (终端)
  4. Live (实时监控)
  5. Settings (设置)
- 平滑的视图切换动画

---

### 阶段6: 性能优化与测试 (3-5天)

#### 6.1 性能优化

**内存优化:**
- 使用`@StateObject`而非`@ObservedObject`避免重复创建
- 图表使用`Canvas`缓存而非动态重绘
- 列表项使用`Equatable`协议减少不必要重绘
- 大数据集分页加载 (每页20条)
- 及时释放定时器和发布者

**响应速度:**
- 异步加载JSONL文件 (Task)
- 缓存3秒防止频繁读取
- 菜单栏更新在主线程异步执行

#### 6.2 完整测试清单

**功能测试:**
- [ ] 菜单栏点击正确显示/隐藏Popover
- [ ] 30秒自动刷新数据
- [ ] 手动刷新按钮正常工作
- [ ] 所有Tab页面能正确切换
- [ ] JSONL文件正确解析
- [ ] 计划自动检测逻辑正确

**数据测试:**
- [ ] 使用统计计算准确
- [ ] 燃烧速率计算正确
- [ ] 剩余时间推算准确
- [ ] 成本计算无误
- [ ] 模型分布正确聚合

**UI/UX测试:**
- [ ] 图表绘制无闪烁
- [ ] 进度图动画平滑
- [ ] 文字颜色清晰可读
- [ ] 响应式布局适配不同窗口大小

**设置测试:**
- [ ] 计划选择保存到磁盘
- [ ] 菜单栏模式切换生效
- [ ] 语言切换有效 (需i18n配置)
- [ ] 通知设置生效

**通知测试:**
- [ ] 70% 触发警告通知
- [ ] 90% 触发严重通知
- [ ] 5分钟冷却生效
- [ ] 通知内容准确

**异常处理:**
- [ ] JSONL文件不存在时优雅降级
- [ ] 网络/权限错误显示错误提示
- [ ] 大数据集不导致内存溢出
- [ ] 应用意外退出时设置保留

---

## ⏱️ 时间估算总表

| 阶段 | 任务描述 | 预计时间 | 备注 |
|------|--------|--------|------|
| 0 | 初始化与数据模型创建 | 1-2天 | 奠定数据结构基础 |
| 1 | JSONL服务+菜单栏+状态管理 | 3-5天 | 核心基础架构 |
| 2 | Dashboard仪表板实现 | 5-7天 | 主要UI工作 |
| 3 | Analytics复杂图表 | 7-10天 | 最高难度部分 |
| 4 | 设置面板+通知系统 | 3-5天 | 完整性功能 |
| 5 | Terminal+Live+Tab导航 | 3-5天 | 剩余视图 |
| 6 | 优化+测试+打磨 | 3-5天 | 质量保证 |
| **总计** | **完整可发布应用** | **28-39天** | 单人全职开发 |

---

## 🎯 关键成功指标

1. **内存占用**: 相比Electron版本降低80%+
   - Electron版本: ~300-500MB (React + Chromium)
   - Swift版本目标: <60MB

2. **启动速度**: <2秒完整启动
   - 点击菜单栏到Popover显示: <500ms

3. **刷新延迟**: <100ms响应时间
   - 数据更新到UI刷新: <100ms

4. **功能完整性**: 100%重现原功能
   - 所有计算逻辑一致
   - UI布局功能等价

5. **代码质量**: Swift最佳实践遵循
   - 遵循MVVM架构
   - 合理的文件组织
   - 充分的错误处理

---

## ⚠️ 关键风险与缓解方案

| 风险 | 影响程度 | 缓解方案 |
|------|--------|--------|
| JSONL格式版本变更 | 高 | 实现robust的错误处理 + 版本检测 |
| 大数据集性能问题 | 中 | 分页加载 + 虚拟列表 + Canvas缓存 |
| 字体与颜色精确性 | 低 | 采用SwiftUI原生系统字体和颜色 |
| macOS版本兼容性 | 中 | 使用条件编译和API可用性检查 |
| 数据计算逻辑复杂性 | 高 | 详尽单元测试 + 对标Electron版本验证 |

---

## 📚 参考资源

**Electron原版本核心逻辑:**
- CCUsageService.ts - 数据获取与缓存
- SettingsService.ts - 设置持久化
- NotificationService.ts - 通知系统
- ResetTimeService.ts - 重置时间计算

**Swift最佳实践:**
- MVVM架构设计
- Combine框架状态管理
- Canvas自定义绘图
- UserDefaults持久化

---

## 🚀 开发流程建议

### 日常开发规范
1. 每个功能完成后创建commit
2. commit message格式: `feat/fix/refactor: 中文描述`
3. 每日结束前推送代码
4. 遇到卡点时及时调整方案

### 测试验证步骤
1. 在模拟器上运行测试
2. 在实体Mac上验证
3. 对标原Electron版本功能
4. 内存和CPU性能检测

### 灰度发布策略
1. 先发布beta版本
2. 收集用户反馈
3. 修复bug
4. 正式版发布

---

## 附录A: 数据模型关键字段说明

| 字段名 | 类型 | 说明 |
|-------|-----|------|
| totalTokens | Int | 本周期使用的总token数 |
| percentageUsed | Double | 相对于计划限额的使用百分比 |
| burnRate | Double | 平均每小时消耗token数 (基于过去24小时) |
| remainingHours | Double? | 按当前速率到达限额需要的小时数 |
| currentPlan | Plan | 自动检测的用户计划 |
| tokenLimit | Int | 当前计划的每日token限制 |
| resetTime | String? | "X小时Y分钟"格式的到下一次重置的时间 |

---

## 附录B: 关键算法

### 计划自动检测
```
if totalTokens <= 7000 → Pro
else if totalTokens <= 35000 → Max5
else if totalTokens <= 140000 → Max20
else → Custom (用户手动设置)
```

### 燃烧速率计算
```
burnRate = 过去24小时token数 / 24
```

### 剩余时间推算
```
if burnRate > 0:
    remainingHours = (tokenLimit - alreadyUsed) / burnRate
else:
    remainingHours = nil
```

---

文档更新日期: 2025-11-11
版本: 1.0
