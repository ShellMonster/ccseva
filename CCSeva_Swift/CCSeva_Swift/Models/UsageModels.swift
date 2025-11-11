import Foundation

// MARK: - 主要使用统计模型
struct UsageStats: Identifiable {
    let id = UUID()
    var totalTokens: Int
    var totalCost: Double
    var percentageUsed: Double
    var currentPlan: Plan
    var tokenLimit: Int
    var burnRate: Double                // tokens/hour
    var remainingHours: Double?         // 到达限制的小时数
    var dailyUsage: [DailyData]
    var modelBreakdown: [ModelUsageDetail]
    var sessionBlocks: [SessionBlock]
    var resetTime: String?              // "X小时Y分钟"格式

    // 判断使用状态
    var usageStatus: UsageStatus {
        if percentageUsed >= 90 {
            return .critical
        } else if percentageUsed >= 70 {
            return .warning
        } else {
            return .safe
        }
    }
}

// MARK: - 模型使用详情
struct ModelUsageDetail: Codable, Identifiable {
    var id: String { modelName }
    var modelName: String
    var inputTokens: Int
    var outputTokens: Int
    var cacheReadTokens: Int
    var cacheCreationTokens: Int
    var costUSD: Double

    var totalTokens: Int {
        inputTokens + outputTokens + cacheReadTokens + cacheCreationTokens
    }

    // 为了显示用途的简化名称
    var displayName: String {
        // 简化模型名称，移除版本号和其他后缀
        let parts = modelName.split(separator: "-")
        if parts.isEmpty {
            return modelName
        }
        return String(parts[0])
    }
}

// MARK: - 每日使用数据
struct DailyData: Codable, Identifiable {
    var id: String { date.ISO8601Format() }
    var date: Date
    var totalTokens: Int
    var totalCost: Double
    var inputTokens: Int
    var outputTokens: Int
    var cacheReadTokens: Int
    var cacheCreationTokens: Int

    enum CodingKeys: String, CodingKey {
        case date
        case totalTokens = "total_tokens"
        case totalCost = "total_cost"
        case inputTokens = "input_tokens"
        case outputTokens = "output_tokens"
        case cacheReadTokens = "cache_read_tokens"
        case cacheCreationTokens = "cache_creation_tokens"
    }
}

// MARK: - 使用状态枚举
enum UsageStatus {
    case safe
    case warning
    case critical

    var color: Color {
        switch self {
        case .safe:
            return .green
        case .warning:
            return .orange
        case .critical:
            return .red
        }
    }

    var description: String {
        switch self {
        case .safe:
            return "Safe"
        case .warning:
            return "Warning"
        case .critical:
            return "Critical"
        }
    }
}

// MARK: - 计划枚举
enum Plan: String, Codable, CaseIterable {
    case auto = "auto"
    case pro = "pro"            // 7k
    case max5 = "max5"          // 35k
    case max20 = "max20"        // 140k
    case custom = "custom"

    var tokenLimit: Int {
        switch self {
        case .pro:
            return 7000
        case .max5:
            return 35000
        case .max20:
            return 140000
        default:
            return 0
        }
    }

    var displayName: String {
        switch self {
        case .auto:
            return "Auto-detect"
        case .pro:
            return "Pro (7k/day)"
        case .max5:
            return "Max5 (35k/day)"
        case .max20:
            return "Max20 (140k/day)"
        case .custom:
            return "Custom"
        }
    }
}

// MARK: - 用于图表的数据点
struct ChartPoint: Identifiable {
    let id = UUID()
    let date: Date
    let value: Double
    var formattedDate: String {
        let formatter = DateFormatter()
        formatter.dateFormat = "MM/dd"
        return formatter.string(from: date)
    }
}

// MARK: - 菜单栏显示模式
enum DisplayMode: String, Codable, CaseIterable, Hashable {
    case percentage = "percentage"
    case cost = "cost"
    case alternate = "alternate"

    var displayName: String {
        switch self {
        case .percentage:
            return "Percentage"
        case .cost:
            return "Cost"
        case .alternate:
            return "Alternate (3s)"
        }
    }
}

// MARK: - 视图类型
enum ViewType: String {
    case dashboard
    case analytics
    case terminal
    case liveMonitoring = "live_monitoring"
    case settings

    var displayName: String {
        switch self {
        case .dashboard:
            return "Dashboard"
        case .analytics:
            return "Analytics"
        case .terminal:
            return "Terminal"
        case .liveMonitoring:
            return "Live"
        case .settings:
            return "Settings"
        }
    }
}

// 导入必要的框架
import SwiftUI
