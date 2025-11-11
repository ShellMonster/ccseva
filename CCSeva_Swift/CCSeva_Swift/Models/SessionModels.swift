import Foundation

// MARK: - 会话块模型
struct SessionBlock: Codable, Identifiable {
    var id: String
    var startTime: Date
    var endTime: Date
    var isActive: Bool
    var isGap: Bool
    var entries: [UsageEntry]
    var tokenCounts: TokenCounts
    var costUSD: Double
    var models: [String]

    var tokenCount: Int {
        tokenCounts.input + tokenCounts.output + tokenCounts.cacheRead + tokenCounts.cacheCreation
    }

    var duration: TimeInterval {
        endTime.timeIntervalSince(startTime)
    }

    var durationFormatted: String {
        let interval = duration
        let hours = Int(interval) / 3600
        let minutes = (Int(interval) % 3600) / 60
        return String(format: "%dh %dm", hours, minutes)
    }

    enum CodingKeys: String, CodingKey {
        case id
        case startTime = "start_time"
        case endTime = "end_time"
        case isActive = "is_active"
        case isGap = "is_gap"
        case entries
        case tokenCounts = "token_counts"
        case costUSD = "cost_usd"
        case models
    }
}

// MARK: - 单条使用记录
struct UsageEntry: Codable, Identifiable {
    var id: String { UUID().uuidString }
    var timestamp: Date
    var model: String
    var inputTokens: Int
    var outputTokens: Int
    var cacheCreationTokens: Int
    var cacheReadTokens: Int
    var costUSD: Double

    var totalTokens: Int {
        inputTokens + outputTokens + cacheCreationTokens + cacheReadTokens
    }

    enum CodingKeys: String, CodingKey {
        case timestamp
        case model
        case inputTokens = "input_tokens"
        case outputTokens = "output_tokens"
        case cacheCreationTokens = "cache_creation_tokens"
        case cacheReadTokens = "cache_read_tokens"
        case costUSD = "cost_usd"
    }
}

// MARK: - Token计数结构
struct TokenCounts: Codable {
    var input: Int
    var output: Int
    var cacheRead: Int
    var cacheCreation: Int

    var total: Int {
        input + output + cacheRead + cacheCreation
    }

    enum CodingKeys: String, CodingKey {
        case input = "input_tokens"
        case output = "output_tokens"
        case cacheRead = "cache_read_tokens"
        case cacheCreation = "cache_creation_tokens"
    }

    init(input: Int = 0, output: Int = 0, cacheRead: Int = 0, cacheCreation: Int = 0) {
        self.input = input
        self.output = output
        self.cacheRead = cacheRead
        self.cacheCreation = cacheCreation
    }
}
