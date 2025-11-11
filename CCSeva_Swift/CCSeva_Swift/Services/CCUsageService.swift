import Foundation
import Combine

// MARK: - 类型定义

// 单个使用数据项（从JSONL解析）
struct RawUsageEntry: Codable {
	let timestamp: String  // ISO8601格式
	let message: MessageData
	let costUSD: Double?
	let sessionId: String?
	let version: String?
	let type: String?  // 消息类型 (user/assistant)

	enum CodingKeys: String, CodingKey {
		case timestamp
		case message
		case costUSD = "costUSD"
		case sessionId
		case version
		case type
	}

	struct MessageData: Codable {
		let usage: TokenUsage?
		let model: String?
		let id: String?

		enum CodingKeys: String, CodingKey {
			case usage
			case model
			case id
		}
	}

	struct TokenUsage: Codable {
		let input_tokens: Int?
		let output_tokens: Int?
		let cache_creation_input_tokens: Int?
		let cache_read_input_tokens: Int?
	}
}

// MARK: - Claude Code使用数据服务
class CCUsageService: ObservableObject {
	@Published var stats: UsageStats?
	@Published var isLoading = false
	@Published var error: Error?

	private var cache: (stats: UsageStats, timestamp: Date)?
	private let cacheDuration: TimeInterval = 3  // 3秒缓存
	private let sessionDurationHours = 5  // Claude计费周期为5小时

	// MARK: - 公开方法

	// 获取使用统计（带缓存）
	@MainActor
	func fetchUsageStats() async throws -> UsageStats {
		writeDebugLog("=== fetchUsageStats() called ===")
		// 检查缓存
		if let cached = cache, Date().timeIntervalSince(cached.timestamp) < cacheDuration {
			writeDebugLog("Returning cached data")
			return cached.stats
		}

		isLoading = true
		defer { isLoading = false }

		do {
			// 加载会话块数据（使用直接JSONL解析）
			writeDebugLog("Starting loadSessionBlockData()...")
			let sessionBlocks = try await loadSessionBlockData()
			guard !sessionBlocks.isEmpty else {
				throw NSError(domain: "CCUsageService", code: 1, userInfo: [
					NSLocalizedDescriptionKey: "未找到任何使用数据"
				])
			}

			// 从会话块提取所有条目
			let allEntries = sessionBlocks.flatMap { $0.entries }

			// 计算统计信息
			let stats = try calculateStatistics(entries: allEntries, sessionBlocks: sessionBlocks)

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

	// MARK: - 核心数据加载逻辑

	// 获取所有Claude数据目录
	private func getClaudePaths() -> [String] {
		var paths: [String] = []
		let fileManager = FileManager.default

		// 检查环境变量CLAUDE_CONFIG_DIR
		if let envPath = ProcessInfo.processInfo.environment["CLAUDE_CONFIG_DIR"] {
			writeDebugLog("CLAUDE_CONFIG_DIR: \(envPath)")
			let envPaths = envPath.split(separator: ",").map { String($0).trimmingCharacters(in: .whitespaces) }
			for envPath in envPaths {
				let projectsPath = "\(envPath)/projects"
				if fileManager.fileExists(atPath: projectsPath) {
					writeDebugLog("✓ Found projects path: \(projectsPath)")
					paths.append(envPath)
				}
			}
			if !paths.isEmpty {
				return paths
			}
		} else {
			writeDebugLog("CLAUDE_CONFIG_DIR not set")
		}

		// 使用默认路径
		let homeDir = fileManager.homeDirectoryForCurrentUser.path
		writeDebugLog("Home directory: \(homeDir)")
		let defaultPaths = [
			"\(homeDir)/.config/claude",  // 新默认路径
			"\(homeDir)/.claude"           // 旧默认路径
		]

		for path in defaultPaths {
			let projectsPath = "\(path)/projects"
			writeDebugLog("Checking: \(projectsPath)")
			if fileManager.fileExists(atPath: projectsPath) {
				writeDebugLog("✓ Found projects path: \(projectsPath)")
				paths.append(path)
			} else {
				writeDebugLog("✗ Not found: \(projectsPath)")
			}
		}

		writeDebugLog("Final Claude paths: \(paths)")
		return paths
	}

	// 查找所有usage JSONL文件（递归）
	private func findUsageFiles() throws -> [URL] {
		let fileManager = FileManager.default
		var files: [URL] = []

		// 递归函数来遍历目录树
		func findJSONLFilesRecursively(in directory: URL, depth: Int = 0) -> [URL] {
			var foundFiles: [URL] = []
			let indent = String(repeating: "  ", count: depth)
			writeDebugLog("\(indent)Scanning: \(directory.path)")

			do {
				let contents = try fileManager.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)
				writeDebugLog("\(indent)Found \(contents.count) items")

				for item in contents {
					if item.pathExtension == "jsonl" {
						// 找到JSONL文件
						writeDebugLog("\(indent)✓ Found JSONL: \(item.lastPathComponent)")
						foundFiles.append(item)
					} else if item.hasDirectoryPath {
						// 递归查找子目录
						foundFiles.append(contentsOf: findJSONLFilesRecursively(in: item, depth: depth + 1))
					}
				}
			} catch {
				writeDebugLog("\(indent)✗ Error accessing directory: \(error)")
				// 忽略无法访问的目录
			}
			return foundFiles
		}

		let claudePaths = getClaudePaths()
		writeDebugLog("Processing \(claudePaths.count) Claude paths")

		for claudePath in claudePaths {
			let projectsDir = "\(claudePath)/projects"
			let projectsURL = URL(fileURLWithPath: projectsDir)
			writeDebugLog("Checking projects directory: \(projectsDir)")

			// 检查projects目录是否存在
			var isDirectory: ObjCBool = false
			if fileManager.fileExists(atPath: projectsURL.path, isDirectory: &isDirectory), isDirectory.boolValue {
				writeDebugLog("✓ Projects directory exists")
				let foundFiles = findJSONLFilesRecursively(in: projectsURL)
				writeDebugLog("Found \(foundFiles.count) JSONL files in this path")
				files.append(contentsOf: foundFiles)
			} else {
				writeDebugLog("✗ Projects directory does not exist or is not a directory")
			}
		}

		writeDebugLog("Total JSONL files found: \(files.count)")
		return files
	}

	// 加载会话块数据（核心逻辑 - 完全复制ccusage实现）
	private func loadSessionBlockData() async throws -> [SessionBlock] {
		writeDebugLog("Starting loadSessionBlockData()")
		let usageFiles = try findUsageFiles()
		writeDebugLog("Found \(usageFiles.count) JSONL files")

		guard !usageFiles.isEmpty else {
			writeDebugLog("✗ No JSONL files found!")
			throw NSError(domain: "CCUsageService", code: 1, userInfo: [
				NSLocalizedDescriptionKey: "未找到使用数据文件。请确保Claude Code已配置。"
			])
		}

		// 收集所有使用条目
		var allEntries: [LoadedUsageEntry] = []
		let dateFormatter = ISO8601DateFormatter()
		var totalLines = 0
		var validEntries = 0

		for fileURL in usageFiles {
			writeDebugLog("Processing file: \(fileURL.lastPathComponent)")
			do {
				let content = try String(contentsOf: fileURL, encoding: .utf8)
				let lines = content.components(separatedBy: .newlines)
				writeDebugLog("  Total lines: \(lines.count)")

				var fileEntries = 0
				for line in lines {
					totalLines += 1
					let trimmed = line.trimmingCharacters(in: .whitespaces)
					guard !trimmed.isEmpty else { continue }

					guard let data = trimmed.data(using: .utf8) else { continue }

					do {
						let decoder = JSONDecoder()
						decoder.dateDecodingStrategy = .iso8601
						let rawEntry = try decoder.decode(RawUsageEntry.self, from: data)

						// 解析时间戳
						guard let timestamp = dateFormatter.date(from: rawEntry.timestamp) else {
							writeDebugLog("    ✗ Failed to parse timestamp")
							continue
						}

						// 跳过没有usage数据的条目（比如user消息）
						guard let usage = rawEntry.message.usage else {
							writeDebugLog("    ⊘ Skipping entry without usage (type: \(rawEntry.type ?? "unknown"))")
							continue
						}

						// 跳过没有模型信息的条目
						guard let model = rawEntry.message.model else {
							writeDebugLog("    ✗ Skipping entry without model")
							continue
						}

						// 提取令牌数据
						let inputTokens = usage.input_tokens ?? 0
						let outputTokens = usage.output_tokens ?? 0
						let cacheCreationTokens = usage.cache_creation_input_tokens ?? 0
						let cacheReadTokens = usage.cache_read_input_tokens ?? 0

						let entry = LoadedUsageEntry(
							timestamp: timestamp,
							inputTokens: inputTokens,
							outputTokens: outputTokens,
							cacheCreationInputTokens: cacheCreationTokens,
							cacheReadInputTokens: cacheReadTokens,
							costUSD: rawEntry.costUSD ?? 0,
							model: model
						)

						allEntries.append(entry)
						fileEntries += 1
						validEntries += 1
					} catch {
						writeDebugLog("    ⊘ Failed to parse JSON: \(error.localizedDescription)")
						// 跳过无效行或无法解析的条目
						continue
					}
				}
				writeDebugLog("  Valid entries from this file: \(fileEntries)")
			} catch {
				writeDebugLog("✗ Failed to read file: \(error.localizedDescription)")
				// 跳过无法读取的文件
				continue
			}
		}

		writeDebugLog("Summary - Total lines: \(totalLines), Valid entries: \(validEntries)")
		guard !allEntries.isEmpty else {
			writeDebugLog("✗ No valid entries found in any file!")
			throw NSError(domain: "CCUsageService", code: 2, userInfo: [
				NSLocalizedDescriptionKey: "无法从JSONL文件中解析任何数据"
			])
		}

		writeDebugLog("✓ Successfully loaded \(allEntries.count) entries, creating session blocks")
		// 识别会话块
		return identifySessionBlocks(allEntries)
	}

	// 识别会话块（5小时计费周期）
	private func identifySessionBlocks(_ entries: [LoadedUsageEntry]) -> [SessionBlock] {
		guard !entries.isEmpty else { return [] }

		let sessionDurationMs = sessionDurationHours * 60 * 60 * 1000
		var blocks: [SessionBlock] = []
		let sortedEntries = entries.sorted { $0.timestamp < $1.timestamp }

		var currentBlockStart: Date? = nil
		var currentBlockEntries: [LoadedUsageEntry] = []
		let now = Date()

		for entry in sortedEntries {
			if currentBlockStart == nil {
				// 开始新块
				currentBlockStart = floorToHour(entry.timestamp)
				currentBlockEntries = [entry]
			} else {
				let blockStart = currentBlockStart!
				let timeSinceBlockStart = entry.timestamp.timeIntervalSince(blockStart) * 1000
				let lastEntry = currentBlockEntries.last!
				let timeSinceLastEntry = entry.timestamp.timeIntervalSince(lastEntry.timestamp) * 1000

				if timeSinceBlockStart > Double(sessionDurationMs) || timeSinceLastEntry > Double(sessionDurationMs) {
					// 关闭当前块
					let block = createBlock(blockStart, currentBlockEntries, now)
					blocks.append(block)

					// 开始新块
					currentBlockStart = floorToHour(entry.timestamp)
					currentBlockEntries = [entry]
				} else {
					// 添加到当前块
					currentBlockEntries.append(entry)
				}
			}
		}

		// 关闭最后的块
		if let blockStart = currentBlockStart, !currentBlockEntries.isEmpty {
			let block = createBlock(blockStart, currentBlockEntries, now)
			blocks.append(block)
		}

		return blocks
	}

	// 创建会话块
	private func createBlock(_ startTime: Date, _ entries: [LoadedUsageEntry], _ now: Date) -> SessionBlock {
		let endTime = Date(timeIntervalSince1970: startTime.timeIntervalSince1970 + Double(sessionDurationHours * 3600))
		let lastEntry = entries.last!
		let isActive = (now.timeIntervalSince(lastEntry.timestamp) < Double(sessionDurationHours * 3600)) && now < endTime

		// 聚合令牌数据
		var totalInputTokens = 0
		var totalOutputTokens = 0
		var totalCacheCreationTokens = 0
		var totalCacheReadTokens = 0
		var totalCost: Double = 0
		var models: Set<String> = []

		for entry in entries {
			totalInputTokens += entry.inputTokens
			totalOutputTokens += entry.outputTokens
			totalCacheCreationTokens += entry.cacheCreationInputTokens
			totalCacheReadTokens += entry.cacheReadInputTokens
			totalCost += entry.costUSD
			models.insert(entry.model)
		}

		let formatter = ISO8601DateFormatter()
		return SessionBlock(
			id: formatter.string(from: startTime),
			startTime: startTime,
			endTime: endTime,
			isActive: isActive,
			isGap: false,
			entries: entries.map { entry in
				UsageEntry(
					timestamp: entry.timestamp,
					model: entry.model,
					inputTokens: entry.inputTokens,
					outputTokens: entry.outputTokens,
					cacheCreationTokens: entry.cacheCreationInputTokens,
					cacheReadTokens: entry.cacheReadInputTokens,
					costUSD: entry.costUSD
				)
			},
			tokenCounts: TokenCounts(
				input: totalInputTokens,
				output: totalOutputTokens,
				cacheRead: totalCacheReadTokens,
				cacheCreation: totalCacheCreationTokens
			),
			costUSD: totalCost,
			models: Array(models)
		)
	}

	// 将时间戳向下取整到小时
	private func floorToHour(_ date: Date) -> Date {
		let calendar = Calendar.current
		let components = calendar.dateComponents([.year, .month, .day, .hour], from: date)
		return calendar.date(from: components) ?? date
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

// MARK: - 辅助类型

// 从JSONL解析的使用条目
struct LoadedUsageEntry {
	let timestamp: Date
	let inputTokens: Int
	let outputTokens: Int
	let cacheCreationInputTokens: Int
	let cacheReadInputTokens: Int
	let costUSD: Double
	let model: String
}
