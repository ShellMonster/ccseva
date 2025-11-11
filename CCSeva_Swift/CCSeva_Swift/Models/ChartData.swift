import Foundation
import SwiftUI

// MARK: - 图表数据相关模型

// 图表类型枚举
enum ChartType: String, CaseIterable {
    case area
    case line
    case bar

    var displayName: String {
        switch self {
        case .area: return "Area Chart"
        case .line: return "Line Chart"
        case .bar: return "Bar Chart"
        }
    }
}

// 时间范围枚举
enum TimeRange: String, CaseIterable {
    case today = "today"
    case sevenDays = "7d"
    case thirtyDays = "30d"
    case all

    var displayName: String {
        switch self {
        case .today: return "Today"
        case .sevenDays: return "7 Days"
        case .thirtyDays: return "30 Days"
        case .all: return "All Time"
        }
    }

    func numberOfDays: Int {
        switch self {
        case .today: return 1
        case .sevenDays: return 7
        case .thirtyDays: return 30
        case .all: return Int.max
        }
    }
}

// 指标类型枚举
enum MetricType: String, CaseIterable {
    case tokens
    case cost

    var displayName: String {
        switch self {
        case .tokens: return "Tokens"
        case .cost: return "Cost ($)"
        }
    }
}

// MARK: - 图表数据点
struct ChartDataPoint: Identifiable {
    let id = UUID()
    let date: Date
    let value: Double
    let label: String

    var formattedDate: String {
        let formatter = DateFormatter()
        formatter.dateFormat = "M/d"
        return formatter.string(from: date)
    }
}

// MARK: - 图表数据集合
struct ChartDataSet {
    let dataPoints: [ChartDataPoint]
    let minValue: Double
    let maxValue: Double
    let average: Double

    init(dataPoints: [ChartDataPoint]) {
        self.dataPoints = dataPoints
        let values = dataPoints.map { $0.value }
        self.minValue = values.min() ?? 0
        self.maxValue = values.max() ?? 0
        self.average = values.isEmpty ? 0 : values.reduce(0, +) / Double(values.count)
    }

    func normalizedPoints(height: CGFloat, padding: CGFloat = 30) -> [CGPoint] {
        guard !dataPoints.isEmpty else { return [] }

        let plotHeight = height - padding * 2
        let plotWidth = 300.0  // 这会由Canvas调整
        let range = max(maxValue - minValue, 1)  // 避免除以零

        return dataPoints.enumerated().map { index, point in
            let x = CGFloat(index) / CGFloat(max(1, dataPoints.count - 1)) * plotWidth
            let normalizedValue = (point.value - minValue) / range
            let y = height - padding - normalizedValue * plotHeight
            return CGPoint(x: x, y: y)
        }
    }
}

// MARK: - 模型分布信息
struct ModelDistribution: Identifiable {
    let id = UUID()
    let modelName: String
    let totalTokens: Int
    let percentage: Double
    let costUSD: Double
    let color: Color

    var displayName: String {
        // 简化模型名称
        let parts = modelName.split(separator: "-")
        if parts.isEmpty {
            return modelName
        }
        return String(parts[0])
    }

    static func fromModelDetails(_ models: [ModelUsageDetail]) -> [ModelDistribution] {
        let total = models.reduce(0) { $0 + $1.totalTokens }
        let colors: [Color] = [.blue, .orange, .green, .purple, .red, .cyan, .pink, .yellow]

        return models.enumerated().map { index, model in
            let percentage = total > 0 ? Double(model.totalTokens) / Double(total) * 100 : 0
            return ModelDistribution(
                modelName: model.modelName,
                totalTokens: model.totalTokens,
                percentage: percentage,
                costUSD: model.costUSD,
                color: colors[index % colors.count]
            )
        }
    }
}

// MARK: - 分析数据摘要
struct AnalyticsSummary {
    let totalTokens: Int
    let totalCost: Double
    let averageCostPerToken: Double
    let topModel: ModelUsageDetail?
    let maxDailyTokens: Int
    let minDailyTokens: Int
    let averageDailyTokens: Int

    init(stats: UsageStats) {
        self.totalTokens = stats.totalTokens
        self.totalCost = stats.totalCost
        self.averageCostPerToken = stats.totalTokens > 0 ? stats.totalCost / Double(stats.totalTokens) : 0
        self.topModel = stats.modelBreakdown.max(by: { $0.totalTokens < $1.totalTokens })

        let dailyTokens = stats.dailyUsage.map { $0.totalTokens }
        self.maxDailyTokens = dailyTokens.max() ?? 0
        self.minDailyTokens = dailyTokens.min() ?? 0
        self.averageDailyTokens = dailyTokens.isEmpty ? 0 : dailyTokens.reduce(0, +) / dailyTokens.count
    }
}
