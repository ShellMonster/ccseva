import Foundation

// MARK: - 应用偏好设置
struct Preferences: Codable {
    var timezone: String
    var plan: Plan
    var customTokenLimit: Int
    var menuBarDisplayMode: DisplayMode
    var language: String
    var notificationEnabled: Bool
    var enabledNotifications70: Bool
    var enabledNotifications90: Bool

    init(
        timezone: String = TimeZone.current.identifier,
        plan: Plan = .auto,
        customTokenLimit: Int = 0,
        menuBarDisplayMode: DisplayMode = .percentage,
        language: String = "en",
        notificationEnabled: Bool = true,
        enabledNotifications70: Bool = true,
        enabledNotifications90: Bool = true
    ) {
        self.timezone = timezone
        self.plan = plan
        self.customTokenLimit = customTokenLimit
        self.menuBarDisplayMode = menuBarDisplayMode
        self.language = language
        self.notificationEnabled = notificationEnabled
        self.enabledNotifications70 = enabledNotifications70
        self.enabledNotifications90 = enabledNotifications90
    }

    enum CodingKeys: String, CodingKey {
        case timezone
        case plan
        case customTokenLimit = "custom_token_limit"
        case menuBarDisplayMode = "menu_bar_display_mode"
        case language
        case notificationEnabled = "notification_enabled"
        case enabledNotifications70 = "enabled_notifications_70"
        case enabledNotifications90 = "enabled_notifications_90"
    }
}

// MARK: - 重置时间信息
struct ResetTimeInfo: Codable {
    var nextResetTime: Date
    var formattedTimeRemaining: String

    var hoursRemaining: Int {
        let interval = nextResetTime.timeIntervalSinceNow
        return max(0, Int(interval) / 3600)
    }

    var minutesRemaining: Int {
        let interval = nextResetTime.timeIntervalSinceNow
        return max(0, (Int(interval) % 3600) / 60)
    }

    var formattedRemaining: String {
        let hours = hoursRemaining
        let minutes = minutesRemaining
        if hours > 0 {
            return String(format: "%d小时%d分钟", hours, minutes)
        } else {
            return String(format: "%d分钟", minutes)
        }
    }
}

// MARK: - 菜单栏数据（用于显示）
struct MenuBarData {
    var percentageUsed: Double
    var cost: Double
    var status: UsageStatus
    var plan: Plan

    init(stats: UsageStats) {
        self.percentageUsed = stats.percentageUsed
        self.cost = stats.totalCost
        self.status = stats.usageStatus
        self.plan = stats.currentPlan
    }
}
