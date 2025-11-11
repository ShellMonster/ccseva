import SwiftUI

// MARK: - Analytics分析视图
struct AnalyticsView_Full: View {
    @EnvironmentObject var appState: AppState
    @State private var selectedChartType: ChartType = .area
    @State private var selectedTimeRange: TimeRange = .sevenDays
    @State private var selectedMetric: MetricType = .tokens

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                if let stats = appState.stats {
                    // 控制选项
                    VStack(spacing: 12) {
                        HStack(spacing: 12) {
                            Picker("Chart", selection: $selectedChartType) {
                                ForEach(ChartType.allCases, id: \.self) { type in
                                    Text(type.displayName).tag(type)
                                }
                            }
                            .pickerStyle(.segmented)

                            Spacer()
                        }

                        HStack(spacing: 12) {
                            Picker("Range", selection: $selectedTimeRange) {
                                ForEach(TimeRange.allCases, id: \.self) { range in
                                    Text(range.displayName).tag(range)
                                }
                            }
                            .pickerStyle(.segmented)

                            Spacer()
                        }

                        HStack(spacing: 12) {
                            Picker("Metric", selection: $selectedMetric) {
                                ForEach(MetricType.allCases, id: \.self) { metric in
                                    Text(metric.displayName).tag(metric)
                                }
                            }
                            .pickerStyle(.segmented)

                            Spacer()
                        }
                    }
                    .padding(12)
                    .background(Color(.controlBackgroundColor))
                    .cornerRadius(8)
                    .padding(.horizontal, 16)

                    // 图表区域
                    SimpleChartView(stats: stats, type: selectedChartType, metric: selectedMetric)
                        .frame(height: 240)
                        .padding(.horizontal, 16)

                    // 分析摘要
                    AnalyticsSummaryView(stats: stats)
                        .padding(.horizontal, 16)

                    // 模型分布甜甜圈图
                    if !stats.modelBreakdown.isEmpty {
                        VStack(alignment: .leading, spacing: 12) {
                            Text("Model Distribution")
                                .font(.headline)

                            SimpleDonutChartView(models: stats.modelBreakdown)
                                .frame(height: 240)

                            // 模型列表
                            VStack(spacing: 8) {
                                ForEach(stats.modelBreakdown.prefix(5), id: \.id) { model in
                                    HStack {
                                        Text(model.displayName)
                                            .font(.caption)
                                        Spacer()
                                        Text(String(format: "%.0f%%", Double(model.totalTokens) / Double(stats.totalTokens) * 100))
                                            .font(.system(.caption, design: .monospaced))
                                            .foregroundColor(.secondary)
                                    }
                                    .padding(.vertical, 6)
                                    .padding(.horizontal, 10)
                                    .background(Color(.controlBackgroundColor))
                                    .cornerRadius(6)
                                }
                            }
                        }
                        .padding(.horizontal, 16)
                    }

                    Spacer(minLength: 20)
                }
            }
            .padding(.vertical, 16)
        }
    }
}

// MARK: - 简化图表视图
struct SimpleChartView: View {
    let stats: UsageStats
    let type: ChartType
    let metric: MetricType

    var body: some View {
        Canvas { context, size in
            let dataPoints = stats.dailyUsage.suffix(7).enumerated().map { index, data in
                ChartDataPoint(
                    date: data.date,
                    value: metric == .tokens ? Double(data.totalTokens) : data.totalCost,
                    label: "\(index)"
                )
            }

            guard !dataPoints.isEmpty else { return }

            let maxValue = dataPoints.map { $0.value }.max() ?? 1
            let padding: CGFloat = 30
            let plotWidth = size.width - padding * 2
            let plotHeight = size.height - padding * 2

            // 绘制网格
            for i in 0...4 {
                let y = padding + CGFloat(i) / 4 * plotHeight
                var path = Path()
                path.move(to: CGPoint(x: padding, y: y))
                path.addLine(to: CGPoint(x: size.width - padding, y: y))
                context.stroke(path, with: .color(.gray.opacity(0.1)), lineWidth: 0.5)
            }

            // 计算点坐标
            var points: [CGPoint] = []
            for (index, point) in dataPoints.enumerated() {
                let x = padding + CGFloat(index) / CGFloat(dataPoints.count - 1) * plotWidth
                let normalizedValue = point.value / maxValue
                let y = size.height - padding - normalizedValue * plotHeight
                points.append(CGPoint(x: x, y: y))
            }

            // 根据图表类型绘制
            switch type {
            case .area:
                // 绘制面积
                var areaPath = Path()
                areaPath.move(to: CGPoint(x: padding, y: size.height - padding))
                for point in points {
                    areaPath.addLine(to: point)
                }
                areaPath.addLine(to: CGPoint(x: size.width - padding, y: size.height - padding))
                areaPath.closeSubpath()

                context.fill(areaPath, with: .linearGradient(
                    Gradient(colors: [Color.blue.opacity(0.3), Color.blue.opacity(0.05)]),
                    startPoint: CGPoint(x: 0, y: padding),
                    endPoint: CGPoint(x: 0, y: size.height - padding)
                ))

            case .line, .bar:
                // 绘制线条或柱子
                if type == .line {
                    var linePath = Path()
                    if let first = points.first {
                        linePath.move(to: first)
                    }
                    for point in points.dropFirst() {
                        linePath.addLine(to: point)
                    }
                    context.stroke(linePath, with: .color(.blue), lineWidth: 2)
                } else {
                    // 柱状图
                    let barWidth = (plotWidth / CGFloat(max(1, dataPoints.count))) * 0.7
                    for (index, point) in points.enumerated() {
                        let rect = CGRect(
                            x: point.x - barWidth / 2,
                            y: point.y,
                            width: barWidth,
                            height: size.height - padding - point.y
                        )
                        context.fill(Path(roundedRect: rect, cornerRadius: 2), with: .color(.blue))
                    }
                }
            }

            // 绘制数据点
            for point in points {
                let rect = CGRect(x: point.x - 4, y: point.y - 4, width: 8, height: 8)
                context.fill(Path(ellipseIn: rect), with: .color(.blue))
            }
        }
        .background(Color(.controlBackgroundColor))
        .cornerRadius(8)
        .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.gray.opacity(0.2)))
    }
}

// MARK: - 简化甜甜圈图
struct SimpleDonutChartView: View {
    let models: [ModelUsageDetail]

    var body: some View {
        Canvas { context, size in
            let total = models.reduce(0) { $0 + $1.totalTokens }
            let colors: [Color] = [.blue, .orange, .green, .purple, .red, .cyan, .pink, .yellow]
            let centerX = size.width / 2
            let centerY = size.height / 2
            let radius = min(size.width, size.height) / 2 - 20

            var startAngle: Double = -90
            for (index, model) in models.enumerated() {
                let percentage = Double(model.totalTokens) / Double(total)
                let angle = percentage * 360

                // 绘制弧形
                var path = Path()
                path.addArc(
                    center: CGPoint(x: centerX, y: centerY),
                    radius: radius,
                    startAngle: .degrees(startAngle),
                    endAngle: .degrees(startAngle + angle),
                    clockwise: false
                )

                let strokeColor = colors[index % colors.count]
                context.stroke(
                    path,
                    with: .color(strokeColor),
                    lineWidth: 16
                )

                startAngle += angle
            }

            // 中心文字
            var textContext = context
            textContext.translateBy(x: centerX, y: centerY)

            let text = Text("\(total)")
                .font(.system(size: 20, weight: .bold, design: .monospaced))
            textContext.draw(text, at: CGPoint(x: 0, y: -8))

            let labelText = Text("tokens")
                .font(.system(size: 10))
                .foregroundColor(Color.secondary)
            textContext.draw(labelText, at: CGPoint(x: 0, y: 8))
        }
        .background(Color(.controlBackgroundColor))
        .cornerRadius(8)
    }
}

// MARK: - 分析摘要
struct AnalyticsSummaryView: View {
    let stats: UsageStats

    var body: some View {
        VStack(spacing: 12) {
            Text("Summary")
                .font(.headline)

            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
                SummaryItemView(
                    label: "Avg Daily",
                    value: "\(stats.dailyUsage.isEmpty ? 0 : stats.dailyUsage.map { $0.totalTokens }.reduce(0, +) / max(1, stats.dailyUsage.count))",
                    subtext: "tokens/day"
                )

                SummaryItemView(
                    label: "Avg Cost/1K",
                    value: stats.totalTokens > 0 ? String(format: "%.4f", stats.totalCost / Double(stats.totalTokens) * 1000) : "N/A",
                    subtext: "USD"
                )

                SummaryItemView(
                    label: "Max Daily",
                    value: "\(stats.dailyUsage.map { $0.totalTokens }.max() ?? 0)",
                    subtext: "tokens"
                )

                SummaryItemView(
                    label: "Days Tracked",
                    value: "\(stats.dailyUsage.count)",
                    subtext: "days"
                )
            }
        }
        .padding(12)
        .background(Color(.controlBackgroundColor))
        .cornerRadius(8)
    }
}

struct SummaryItemView: View {
    let label: String
    let value: String
    let subtext: String

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label)
                .font(.caption)
                .foregroundColor(.secondary)

            HStack {
                Text(value)
                    .font(.system(.body, design: .monospaced, weight: .semibold))
                Spacer()
            }

            Text(subtext)
                .font(.system(.caption2, design: .monospaced))
                .foregroundColor(.secondary)
        }
    }
}
