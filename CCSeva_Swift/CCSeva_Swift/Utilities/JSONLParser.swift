import Foundation

// MARK: - JSONL文件解析工具
class JSONLParser {
    // 解析JSONL格式的使用文件
    static func parseUsageFile(at path: URL) throws -> [UsageEntry] {
        let content = try String(contentsOf: path, encoding: .utf8)
        let lines = content.components(separatedBy: "\n")

        var entries: [UsageEntry] = []
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601

        for line in lines {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            guard !trimmed.isEmpty else { continue }

            if let data = trimmed.data(using: .utf8) {
                do {
                    let entry = try decoder.decode(UsageEntry.self, from: data)
                    entries.append(entry)
                } catch {
                    // 跳过无效行并继续
                    print("⚠️ 无法解析JSONL行: \(error)")
                    continue
                }
            }
        }

        return entries
    }

    // 从所有usage文件聚合数据
    static func loadAllUsageData() throws -> [UsageEntry] {
        let fileManager = FileManager.default
        let homeDir = fileManager.homeDirectoryForCurrentUser
        let claudeDir = homeDir.appendingPathComponent(".claude")

        // 确保目录存在
        guard fileManager.fileExists(atPath: claudeDir.path) else {
            throw NSError(domain: "JSONLParser", code: 1, userInfo: [
                NSLocalizedDescriptionKey: "~/.claude目录不存在"
            ])
        }

        var allEntries: [UsageEntry] = []

        // 查找所有usage_*.jsonl文件
        let contents = try fileManager.contentsOfDirectory(atPath: claudeDir.path)
        let usageFiles = contents.filter { $0.hasPrefix("usage_") && $0.hasSuffix(".jsonl") }
            .map { claudeDir.appendingPathComponent($0) }

        // 解析每个文件
        for fileURL in usageFiles {
            do {
                let entries = try parseUsageFile(at: fileURL)
                allEntries.append(contentsOf: entries)
            } catch {
                print("⚠️ 解析文件失败 \(fileURL.lastPathComponent): \(error)")
                continue
            }
        }

        // 按时间戳排序
        allEntries.sort { $0.timestamp < $1.timestamp }

        return allEntries
    }

    // 生成会话块
    static func generateSessionBlocks(from entries: [UsageEntry], sessionDurationHours: Int = 5, gapThresholdMinutes: Int = 10) -> [SessionBlock] {
        guard !entries.isEmpty else { return [] }

        var blocks: [SessionBlock] = []
        var currentBlock: (startTime: Date, entries: [UsageEntry]) = (entries[0].timestamp, [entries[0]])

        let gapThreshold = TimeInterval(gapThresholdMinutes * 60)
        let sessionDuration = TimeInterval(sessionDurationHours * 3600)

        for i in 1..<entries.count {
            let previousEntry = entries[i - 1]
            let currentEntry = entries[i]
            let timeDiff = currentEntry.timestamp.timeIntervalSince(previousEntry.timestamp)

            // 检查是否应该开始新块
            let isNewSession = timeDiff > gapThreshold
            let blockDuration = currentEntry.timestamp.timeIntervalSince(currentBlock.startTime)
            let isSessionFull = blockDuration > sessionDuration

            if isNewSession || isSessionFull {
                // 保存当前块
                let block = createSessionBlock(
                    startTime: currentBlock.startTime,
                    entries: currentBlock.entries,
                    endTime: entries[i - 1].timestamp,
                    isGap: isNewSession
                )
                blocks.append(block)

                // 开始新块
                currentBlock = (currentEntry.timestamp, [currentEntry])
            } else {
                // 继续当前块
                currentBlock.entries.append(currentEntry)
            }
        }

        // 保存最后的块
        let lastBlock = createSessionBlock(
            startTime: currentBlock.startTime,
            entries: currentBlock.entries,
            endTime: entries.last!.timestamp,
            isGap: false
        )
        blocks.append(lastBlock)

        return blocks
    }

    // 创建单个会话块
    private static func createSessionBlock(
        startTime: Date,
        entries: [UsageEntry],
        endTime: Date,
        isGap: Bool
    ) -> SessionBlock {
        var tokenCounts = TokenCounts()
        var totalCost: Double = 0
        var modelSet: Set<String> = []

        for entry in entries {
            tokenCounts.input += entry.inputTokens
            tokenCounts.output += entry.outputTokens
            tokenCounts.cacheCreation += entry.cacheCreationTokens
            tokenCounts.cacheRead += entry.cacheReadTokens
            totalCost += entry.costUSD
            modelSet.insert(entry.model)
        }

        let isActive = Date().timeIntervalSince(endTime) < 3600  // 最近1小时内为活跃

        return SessionBlock(
            id: UUID().uuidString,
            startTime: startTime,
            endTime: endTime,
            isActive: isActive,
            isGap: isGap,
            entries: entries,
            tokenCounts: tokenCounts,
            costUSD: totalCost,
            models: Array(modelSet)
        )
    }
}
