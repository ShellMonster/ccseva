import Foundation

// MARK: - Debug logging utilities

private let debugLogPath = NSHomeDirectory() + "/.ccseva_debug.log"

/// Global debug logging function
func writeDebugLog(_ message: String) {
    let timestamp = ISO8601DateFormatter().string(from: Date())
    let logEntry = "[\(timestamp)] \(message)"

    if FileManager.default.fileExists(atPath: debugLogPath) {
        // 追加到现有文件
        if let data = "\(logEntry)\n".data(using: .utf8) {
            do {
                let fileHandle = try FileHandle(forWritingTo: URL(fileURLWithPath: debugLogPath))
                fileHandle.seekToEndOfFile()
                fileHandle.write(data)
                try fileHandle.close()
            } catch {
                // 忽略文件写入错误
            }
        }
    } else {
        // 创建新文件
        try? "\(logEntry)\n".write(to: URL(fileURLWithPath: debugLogPath), atomically: true, encoding: .utf8)
    }
}
