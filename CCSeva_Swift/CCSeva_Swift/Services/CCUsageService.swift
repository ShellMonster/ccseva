import Foundation
import Combine

// MARK: - Claude Code使用数据服务
class CCUsageService: ObservableObject {
    @Published var stats: UsageStats?
    @Published var isLoading = false
    @Published var error: Error?

    private var cache: (stats: UsageStats, timestamp: Date)?
    private let cacheDuration: TimeInterval = 3  // 3秒缓存

    // MARK: - 公开方法

    // 获取使用统计（带缓存）
    @MainActor
    func fetchUsageStats() async throws -> UsageStats {
        // 检查缓存
        if let cached = cache, Date().timeIntervalSince(cached.timestamp) < cacheDuration {
            return cached.stats
        }

        isLoading = true
        defer { isLoading = false }

        do {
            // 优先尝试使用 ccusage 命令
            let entries = try await loadFromCCUsageCommand()
            guard !entries.isEmpty else {
                throw NSError(domain: "CCUsageService", code: 1, userInfo: [
                    NSLocalizedDescriptionKey: "未找到任何使用数据"
                ])
            }

            // 生成会话块
            let sessionBlocks = JSONLParser.generateSessionBlocks(from: entries)

            // 计算统计信息
            let stats = try calculateStatistics(entries: entries, sessionBlocks: sessionBlocks)

            // 缓存结果
            self.cache = (stats, Date())
            self.stats = stats
            self.error = nil

            return stats
        } catch {
            self.error = error
            throw error
        }
    }

    // 通过 ccusage 命令获取数据
    private func loadFromCCUsageCommand() async throws -> [UsageEntry] {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/env")
        process.arguments = ["ccusage", "blocks", "--json"]

        let pipe = Pipe()
        let errorPipe = Pipe()
        process.standardOutput = pipe
        process.standardError = errorPipe

        try process.run()
        process.waitUntilExit()

        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        guard !data.isEmpty else {
            throw NSError(domain: "CCUsageService", code: 2, userInfo: [
                NSLocalizedDescriptionKey: "ccusage 命令没有返回数据"
            ])
        }

        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601

        // 尝试解析为会话块数组
        do {
            let blocks = try decoder.decode([[String: AnyCodable]].self, from: data)
            return parseBlocksToEntries(blocks)
        } catch {
            // 如果是其他格式，尝试作为日志行解析
            let content = String(data: data, encoding: .utf8) ?? ""
            let lines = content.components(separatedBy: "\n")

            var entries: [UsageEntry] = []
            for line in lines {
                let trimmed = line.trimmingCharacters(in: .whitespaces)
                guard !trimmed.isEmpty else { continue }

                if let lineData = trimmed.data(using: .utf8) {
                    do {
                        let entry = try decoder.decode(UsageEntry.self, from: lineData)
                        entries.append(entry)
                    } catch {
                        continue
                    }
                }
            }

            guard !entries.isEmpty else {
                throw NSError(domain: "CCUsageService", code: 3, userInfo: [
                    NSLocalizedDescriptionKey: "无法解析 ccusage 数据"
                ])
            }

            return entries
        }
    }

    // 将块数据转换为使用项
    private func parseBlocksToEntries(_ blocks: [[String: AnyCodable]]) -> [UsageEntry] {
        var entries: [UsageEntry] = []

        for block in blocks {
            guard let entriesData = block["entries"]?.value as? [[String: AnyCodable]] else { continue }

            for entryData in entriesData {
                guard let timestamp = entryData["timestamp"]?.value as? String,
                      let model = entryData["model"]?.value as? String else { continue }

                let inputTokens = entryData["input_tokens"]?.value as? Int ?? 0
                let outputTokens = entryData["output_tokens"]?.value as? Int ?? 0
                let cacheCreationTokens = entryData["cache_creation_tokens"]?.value as? Int ?? 0
                let cacheReadTokens = entryData["cache_read_tokens"]?.value as? Int ?? 0
                let costUSD = entryData["cost_usd"]?.value as? Double ?? 0

                let dateFormatter = ISO8601DateFormatter()
                guard let date = dateFormatter.date(from: timestamp) else { continue }

                let entry = UsageEntry(
                    timestamp: date,
                    model: model,
                    inputTokens: inputTokens,
                    outputTokens: outputTokens,
                    cacheCreationTokens: cacheCreationTokens,
                    cacheReadTokens: cacheReadTokens,
                    costUSD: costUSD
                )
                entries.append(entry)
            }
        }

        return entries
    }

    // MARK: - 私有计算方法

    private func calculateStatistics(entries: [UsageEntry], sessionBlocks: [SessionBlock]) throws -> UsageStats {
        // 计算总使用量
        let totalTokens = entries.reduce(0) { $0 + $1.totalTokens }
        let totalCost = entries.reduce(0) { $0 + $1.costUSD }

        // 计算每日数据
        let dailyUsage = calculateDailyUsage(entries: entries)

        // 计算模型分布
        let modelBreakdown = calculateModelBreakdown(entries: entries)

        // 计算计划和限额
        let (plan, tokenLimit) = detectPlan(totalTokens: totalTokens)

        // 计算百分比
        let percentageUsed = tokenLimit > 0 ? min(Double(totalTokens) / Double(tokenLimit) * 100, 100) : 0

        // 计算燃烧速率
        let burnRate = calculateBurnRate(entries: entries)

        // 计算剩余时间
        let remainingHours = calculateRemainingHours(
            tokenUsed: totalTokens,
            tokenLimit: tokenLimit,
            burnRate: burnRate
        )

        // 计算重置时间
        let resetTime = formatResetTime(remainingHours: remainingHours)

        return UsageStats(
            totalTokens: totalTokens,
            totalCost: totalCost,
            percentageUsed: percentageUsed,
            currentPlan: plan,
            tokenLimit: tokenLimit,
            burnRate: burnRate,
            remainingHours: remainingHours,
            dailyUsage: dailyUsage,
            modelBreakdown: modelBreakdown,
            sessionBlocks: sessionBlocks,
            resetTime: resetTime
        )
    }

    // 计算每日使用数据
    private func calculateDailyUsage(entries: [UsageEntry]) -> [DailyData] {
        let groupedByDay = Dictionary(grouping: entries) { entry -> String in
            let formatter = DateFormatter()
            formatter.dateFormat = "yyyy-MM-dd"
            return formatter.string(from: entry.timestamp)
        }

        let sortedKeys = groupedByDay.keys.sorted()

        return sortedKeys.compactMap { dateKey in
            guard let dayEntries = groupedByDay[dateKey] else { return nil }

            let dateFormatter = DateFormatter()
            dateFormatter.dateFormat = "yyyy-MM-dd"
            guard let date = dateFormatter.date(from: dateKey) else { return nil }

            let totalTokens = dayEntries.reduce(0) { $0 + $1.totalTokens }
            let totalCost = dayEntries.reduce(0) { $0 + $1.costUSD }
            let inputTokens = dayEntries.reduce(0) { $0 + $1.inputTokens }
            let outputTokens = dayEntries.reduce(0) { $0 + $1.outputTokens }
            let cacheReadTokens = dayEntries.reduce(0) { $0 + $1.cacheReadTokens }
            let cacheCreationTokens = dayEntries.reduce(0) { $0 + $1.cacheCreationTokens }

            return DailyData(
                date: date,
                totalTokens: totalTokens,
                totalCost: totalCost,
                inputTokens: inputTokens,
                outputTokens: outputTokens,
                cacheReadTokens: cacheReadTokens,
                cacheCreationTokens: cacheCreationTokens
            )
        }
    }

    // 计算模型分布
    private func calculateModelBreakdown(entries: [UsageEntry]) -> [ModelUsageDetail] {
        let groupedByModel = Dictionary(grouping: entries) { $0.model }

        return groupedByModel.map { model, modelEntries in
            let inputTokens = modelEntries.reduce(0) { $0 + $1.inputTokens }
            let outputTokens = modelEntries.reduce(0) { $0 + $1.outputTokens }
            let cacheReadTokens = modelEntries.reduce(0) { $0 + $1.cacheReadTokens }
            let cacheCreationTokens = modelEntries.reduce(0) { $0 + $1.cacheCreationTokens }
            let costUSD = modelEntries.reduce(0) { $0 + $1.costUSD }

            return ModelUsageDetail(
                modelName: model,
                inputTokens: inputTokens,
                outputTokens: outputTokens,
                cacheReadTokens: cacheReadTokens,
                cacheCreationTokens: cacheCreationTokens,
                costUSD: costUSD
            )
        }.sorted { $0.totalTokens > $1.totalTokens }
    }

    // 自动检测计划
    private func detectPlan(totalTokens: Int) -> (Plan, Int) {
        if totalTokens <= 7000 {
            return (.pro, 7000)
        } else if totalTokens <= 35000 {
            return (.max5, 35000)
        } else if totalTokens <= 140000 {
            return (.max20, 140000)
        } else {
            return (.custom, totalTokens)
        }
    }

    // 计算燃烧速率 (tokens/hour)
    private func calculateBurnRate(entries: [UsageEntry]) -> Double {
        guard !entries.isEmpty else { return 0 }

        let now = Date()
        let oneDayAgo = Calendar.current.date(byAdding: .day, value: -1, to: now) ?? Date()

        // 获取过去24小时的条目
        let recentEntries = entries.filter { $0.timestamp >= oneDayAgo && $0.timestamp <= now }

        guard !recentEntries.isEmpty else { return 0 }

        let totalTokens = recentEntries.reduce(0) { $0 + $1.totalTokens }
        let timeSpan = now.timeIntervalSince(recentEntries.first!.timestamp)
        let hours = max(timeSpan / 3600, 1)  // 至少1小时

        return Double(totalTokens) / hours
    }

    // 计算剩余小时数
    private func calculateRemainingHours(
        tokenUsed: Int,
        tokenLimit: Int,
        burnRate: Double
    ) -> Double? {
        guard burnRate > 0 else { return nil }

        let remainingTokens = max(0, tokenLimit - tokenUsed)
        return Double(remainingTokens) / burnRate
    }

    // 格式化重置时间
    private func formatResetTime(remainingHours: Double?) -> String? {
        guard let hours = remainingHours, hours > 0 else {
            return nil
        }

        let wholeHours = Int(hours)
        let minutes = Int((hours - Double(wholeHours)) * 60)

        if wholeHours > 0 {
            return String(format: "%d小时%d分钟", wholeHours, minutes)
        } else {
            return String(format: "%d分钟", minutes)
        }
    }
}
