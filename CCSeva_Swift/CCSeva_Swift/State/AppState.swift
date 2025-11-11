import Foundation
import Combine
import UserNotifications

// MARK: - 全局应用状态管理
@MainActor
class AppState: ObservableObject {
    // MARK: - Published状态属性
    @Published var stats: UsageStats?
    @Published var preferences: Preferences
    @Published var isLoading = false
    @Published var currentError: String?
    @Published var currentView: ViewType = .dashboard
    @Published var isPopoverShown = false

    // MARK: - 私有属性
    private let usageService = CCUsageService()
    private let notificationService = NotificationService()
    private var refreshTimer: Timer?
    private var alternateDisplayTimer: Timer?
    private var cancellables = Set<AnyCancellable>()

    // MARK: - 初始化
    init() {
        // DEBUG: 记录初始化
        writeDebugLog("AppState.init() called")

        // 从磁盘加载设置
        self.preferences = SettingsService.loadPreferences()

        // 立即加载一次数据
        Task {
            writeDebugLog("Starting refreshData() task")
            await self.refreshData()
        }

        // 启动30秒定时轮询
        setupAutoRefresh()

        // 监听菜单栏显示模式变化
        setupDisplayModeObserver()
    }

    // MARK: - 数据加载方法

    // 刷新数据
    func refreshData() async {
        writeDebugLog("refreshData() called")
        isLoading = true
        defer { isLoading = false }

        do {
            writeDebugLog("Calling usageService.fetchUsageStats()")
            self.stats = try await usageService.fetchUsageStats()
            self.currentError = nil
            writeDebugLog("✓ Successfully loaded stats")

            // 触发通知检查
            if let stats = stats {
                notificationService.checkAndNotify(stats: stats, preferences: preferences)
            }
        } catch {
            self.currentError = error.localizedDescription
            writeDebugLog("✗ Error loading data: \(error)")
            print("❌ 数据加载失败: \(error)")
        }
    }

    // 手动刷新（重置缓存）
    func forceRefresh() async {
        isLoading = true
        defer { isLoading = false }

        do {
            // 强制重新加载，不使用缓存
            self.stats = try await usageService.fetchUsageStats()
            self.currentError = nil
        } catch {
            self.currentError = error.localizedDescription
        }
    }

    // MARK: - 设置管理

    // 保存偏好设置
    func savePreferences() {
        SettingsService.savePreferences(preferences)
    }

    // 更新计划
    func setPlan(_ plan: Plan) {
        preferences.plan = plan
        savePreferences()
    }

    // 更新菜单栏显示模式
    func setMenuBarDisplayMode(_ mode: DisplayMode) {
        preferences.menuBarDisplayMode = mode
        savePreferences()
    }

    // 更新语言
    func setLanguage(_ language: String) {
        preferences.language = language
        savePreferences()
    }

    // 更新通知设置
    func setNotificationEnabled(percentage: Int, enabled: Bool) {
        if percentage == 70 {
            preferences.enabledNotifications70 = enabled
        } else if percentage == 90 {
            preferences.enabledNotifications90 = enabled
        }
        savePreferences()
    }

    // MARK: - 菜单栏相关

    // 获取菜单栏显示文本
    func getMenuBarText(stats: UsageStats) -> String {
        switch preferences.menuBarDisplayMode {
        case .percentage:
            return String(format: "%d%%", Int(stats.percentageUsed))
        case .cost:
            return String(format: "$%.2f", stats.totalCost)
        case .alternate:
            // 由StatusBarController处理交替显示
            return String(format: "%d%%", Int(stats.percentageUsed))
        }
    }

    // MARK: - 私有辅助方法

    // 启动自动刷新定时器
    private func setupAutoRefresh() {
        refreshTimer = Timer.scheduledTimer(withTimeInterval: 30, repeats: true) { [weak self] _ in
            Task {
                await self?.refreshData()
            }
        }
    }

    // 设置菜单栏显示模式变化监听
    private func setupDisplayModeObserver() {
        $preferences
            .map { $0.menuBarDisplayMode }
            .removeDuplicates()
            .sink { [weak self] mode in
                if mode == .alternate {
                    self?.startAlternateDisplay()
                } else {
                    self?.stopAlternateDisplay()
                }
            }
            .store(in: &cancellables)
    }

    // 启动交替显示定时器
    private func startAlternateDisplay() {
        stopAlternateDisplay()  // 先停止现有的

        alternateDisplayTimer = Timer.scheduledTimer(withTimeInterval: 3, repeats: true) { [weak self] _ in
            self?.objectWillChange.send()
        }
    }

    // 停止交替显示
    private func stopAlternateDisplay() {
        alternateDisplayTimer?.invalidate()
        alternateDisplayTimer = nil
    }

    // MARK: - 清理

    deinit {
        refreshTimer?.invalidate()
        alternateDisplayTimer?.invalidate()
    }
}

// MARK: - 通知服务
class NotificationService {
    private var lastNotificationTime: Date?
    private let cooldownDuration: TimeInterval = 300  // 5分钟冷却
    private var lastWarningLevel: Int = 0  // 0=safe, 1=warning, 2=critical

    // 检查并发送通知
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
        if percentage >= 90, lastWarningLevel < 2, preferences.enabledNotifications90 {
            shouldNotify = true
            lastWarningLevel = 2
            title = "🚨 Critical Usage"
            message = "You've used \(Int(percentage))% of your tokens!"
        }
        // 70% 普通警告
        else if percentage >= 70, lastWarningLevel < 1, preferences.enabledNotifications70 {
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

    // 发送通知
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

        UNUserNotificationCenter.current().add(request) { error in
            if let error = error {
                print("❌ 通知发送失败: \(error)")
            } else {
                print("✅ 通知已发送: \(title)")
            }
        }
    }
}
