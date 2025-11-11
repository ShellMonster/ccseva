import SwiftUI

// MARK: - Dashboard仪表板视图
struct DashboardView_Full: View {
    @EnvironmentObject var appState: AppState
    @State private var selectedModel: String?

    var body: some View {
        ScrollView {
            VStack(spacing: 20) {
                if let stats = appState.stats {
                    // 主进度圆形图
                    CircularProgressView(stats: stats)
                        .frame(height: 280)
                        .padding(.horizontal, 16)

                    // 关键指标网格
                    KeyMetricsGridView(stats: stats)
                        .padding(.horizontal, 16)

                    // 模型使用分布
                    if !stats.modelBreakdown.isEmpty {
                        VStack(alignment: .leading, spacing: 12) {
                            Text("Model Usage")
                                .font(.headline)
                                .padding(.horizontal, 16)

                            VStack(spacing: 8) {
                                ForEach(stats.modelBreakdown, id: \.id) { model in
                                    ModelUsageItemView(
                                        model: model,
                                        isSelected: selectedModel == model.modelName
                                    )
                                    .onTapGesture {
                                        withAnimation {
                                            selectedModel = selectedModel == model.modelName ? nil : model.modelName
                                        }
                                    }
                                }
                            }
                            .padding(.horizontal, 16)
                        }
                    }

                    Spacer(minLength: 20)
                } else {
                    VStack {
                        ProgressView()
                        Text("Loading data...")
                            .foregroundColor(.secondary)
                    }
                    .frame(maxHeight: .infinity)
                }
            }
            .padding(.vertical, 16)
        }
    }
}

// MARK: - 圆形进度图表
struct CircularProgressView: View {
    let stats: UsageStats

    var body: some View {
        VStack(spacing: 16) {
            ZStack {
                // 背景圆环
                Circle()
                    .stroke(Color.gray.opacity(0.2), lineWidth: 12)

                // 进度圆环
                Circle()
                    .trim(from: 0, to: min(stats.percentageUsed / 100, 1))
                    .stroke(
                        stats.usageStatus.color,
                        style: StrokeStyle(lineWidth: 12, lineCap: .round)
                    )
                    .rotationEffect(.degrees(-90))
                    .animation(.easeOut(duration: 1), value: stats.percentageUsed)

                // 中心内容
                VStack(spacing: 8) {
                    Text("\(Int(stats.percentageUsed))%")
                        .font(.system(size: 48, weight: .bold, design: .monospaced))

                    Text("This Period")
                        .font(.system(.caption, design: .monospaced))
                        .foregroundColor(.secondary)
                }
            }
            .aspectRatio(1, contentMode: .fit)

            // 状态和计划显示
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Status")
                        .font(.caption)
                        .foregroundColor(.secondary)
                    HStack(spacing: 6) {
                        Circle()
                            .fill(stats.usageStatus.color)
                            .frame(width: 8, height: 8)
                        Text(stats.usageStatus.description)
                            .font(.system(.caption, design: .monospaced))
                    }
                }

                Spacer()

                VStack(alignment: .trailing, spacing: 4) {
                    Text("Plan")
                        .font(.caption)
                        .foregroundColor(.secondary)
                    Text(stats.currentPlan.displayName)
                        .font(.system(.caption, design: .monospaced))
                }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
            .background(Color(.controlBackgroundColor))
            .cornerRadius(8)
        }
    }
}

// MARK: - 关键指标网格
struct KeyMetricsGridView: View {
    let stats: UsageStats

    var body: some View {
        LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
            // 总Token数
            MetricCardView(
                icon: "sum.fill",
                label: "Total Tokens",
                value: "\(stats.totalTokens)",
                color: .blue
            )

            // 燃烧速率
            MetricCardView(
                icon: "flame.fill",
                label: "Burn Rate",
                value: String(format: "%.1f tk/hr", stats.burnRate),
                color: .orange
            )

            // 总成本
            MetricCardView(
                icon: "dollarsign.circle.fill",
                label: "Total Cost",
                value: String(format: "$%.2f", stats.totalCost),
                color: .green
            )

            // 剩余时间
            let remainingText = stats.remainingHours.map { hours -> String in
                let wholeHours = Int(hours)
                let minutes = Int((hours - Double(wholeHours)) * 60)
                if wholeHours > 0 {
                    return "\(wholeHours)h \(minutes)m"
                } else {
                    return "\(minutes)m"
                }
            } ?? "N/A"

            MetricCardView(
                icon: "hourglass.end.fill",
                label: "Time Left",
                value: remainingText,
                color: .teal
            )

            // 每日使用
            let todayUsage = stats.dailyUsage.last?.totalTokens ?? 0
            MetricCardView(
                icon: "calendar",
                label: "Today",
                value: "\(todayUsage)",
                color: .purple
            )

            // 限额百分比
            MetricCardView(
                icon: "percent",
                label: "Of Limit",
                value: String(format: "%.0f%%", stats.percentageUsed),
                color: stats.usageStatus.color
            )
        }
    }
}

// MARK: - 指标卡片
struct MetricCardView: View {
    let icon: String
    let label: String
    let value: String
    let color: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Image(systemName: icon)
                    .font(.system(size: 14))
                    .foregroundColor(color)

                Spacer()
            }

            Text(label)
                .font(.system(.caption, design: .monospaced))
                .foregroundColor(.secondary)

            Text(value)
                .font(.system(.body, design: .monospaced, weight: .semibold))
                .lineLimit(1)
        }
        .padding(12)
        .background(Color(.controlBackgroundColor))
        .cornerRadius(8)
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .stroke(color.opacity(0.2), lineWidth: 1)
        )
    }
}

// MARK: - 模型使用项视图
struct ModelUsageItemView: View {
    let model: ModelUsageDetail
    let isSelected: Bool

    var body: some View {
        VStack(spacing: 8) {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text(model.displayName)
                        .font(.system(.body, design: .monospaced, weight: .semibold))

                    HStack(spacing: 8) {
                        Text("Input: \(model.inputTokens)")
                            .font(.system(.caption, design: .monospaced))
                            .foregroundColor(.blue)

                        Text("Output: \(model.outputTokens)")
                            .font(.system(.caption, design: .monospaced))
                            .foregroundColor(.green)

                        if model.cacheReadTokens > 0 || model.cacheCreationTokens > 0 {
                            Text("Cache: \(model.cacheReadTokens + model.cacheCreationTokens)")
                                .font(.system(.caption, design: .monospaced))
                                .foregroundColor(.purple)
                        }
                    }
                }

                Spacer()

                VStack(alignment: .trailing, spacing: 4) {
                    Text(String(format: "$%.3f", model.costUSD))
                        .font(.system(.body, design: .monospaced, weight: .semibold))

                    Text("\(model.totalTokens) tokens")
                        .font(.system(.caption, design: .monospaced))
                        .foregroundColor(.secondary)
                }
            }

            if isSelected {
                Divider()

                // 详细信息
                VStack(alignment: .leading, spacing: 6) {
                    DetailRowView(label: "Input Tokens", value: model.inputTokens)
                    DetailRowView(label: "Output Tokens", value: model.outputTokens)
                    DetailRowView(label: "Cache Read", value: model.cacheReadTokens)
                    DetailRowView(label: "Cache Creation", value: model.cacheCreationTokens)
                    DetailRowView(label: "Total", value: model.totalTokens)
                }
                .font(.system(.caption, design: .monospaced))
                .foregroundColor(.secondary)
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .padding(12)
        .background(Color(.controlBackgroundColor))
        .cornerRadius(8)
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .stroke(Color.gray.opacity(0.2), lineWidth: 1)
        )
    }
}

// MARK: - 详细行视图
struct DetailRowView: View {
    let label: String
    let value: Int

    var body: some View {
        HStack {
            Text(label)
            Spacer()
            Text("\(value)")
                .monospacedDigit()
        }
    }
}

#Preview {
    DashboardView_Full()
        .environmentObject(AppState())
}
