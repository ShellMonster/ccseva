import Foundation

// MARK: - 设置管理服务
class SettingsService {
    private static let preferencesKey = "com.ccseva.preferences"
    private static let defaults = UserDefaults.standard

    // MARK: - 公开静态方法

    // 加载设置
    static func loadPreferences() -> Preferences {
        if let data = defaults.data(forKey: preferencesKey) {
            let decoder = JSONDecoder()
            do {
                return try decoder.decode(Preferences.self, from: data)
            } catch {
                print("⚠️ 解析设置失败: \(error)，使用默认值")
                return Preferences()
            }
        }
        return Preferences()
    }

    // 保存设置
    static func savePreferences(_ preferences: Preferences) {
        let encoder = JSONEncoder()
        do {
            let data = try encoder.encode(preferences)
            defaults.set(data, forKey: preferencesKey)
            defaults.synchronize()
            print("✅ 设置已保存")
        } catch {
            print("❌ 保存设置失败: \(error)")
        }
    }

    // 获取特定设置值
    static func getPreference<T: Codable>(_ key: String) -> T? {
        if let data = defaults.data(forKey: key) {
            let decoder = JSONDecoder()
            return try? decoder.decode(T.self, from: data)
        }
        return nil
    }

    // 设置特定值
    static func setPreference<T: Codable>(_ key: String, value: T) {
        let encoder = JSONEncoder()
        do {
            let data = try encoder.encode(value)
            defaults.set(data, forKey: key)
            defaults.synchronize()
        } catch {
            print("❌ 设置单个值失败: \(error)")
        }
    }

    // 重置为默认值
    static func resetToDefaults() {
        if let appDomain = Bundle.main.bundleIdentifier {
            defaults.removePersistentDomain(forName: appDomain)
        }
    }

    // MARK: - 便利方法

    // 获取菜单栏显示模式
    static func getMenuBarDisplayMode() -> DisplayMode {
        let preferences = loadPreferences()
        return preferences.menuBarDisplayMode
    }

    // 设置菜单栏显示模式
    static func setMenuBarDisplayMode(_ mode: DisplayMode) {
        var preferences = loadPreferences()
        preferences.menuBarDisplayMode = mode
        savePreferences(preferences)
    }

    // 获取当前计划
    static func getCurrentPlan() -> Plan {
        let preferences = loadPreferences()
        return preferences.plan
    }

    // 设置计划
    static func setPlan(_ plan: Plan, customLimit: Int? = nil) {
        var preferences = loadPreferences()
        preferences.plan = plan
        if let limit = customLimit {
            preferences.customTokenLimit = limit
        }
        savePreferences(preferences)
    }

    // 获取通知设置
    static func getNotificationSettings() -> (enabled70: Bool, enabled90: Bool) {
        let preferences = loadPreferences()
        return (preferences.enabledNotifications70, preferences.enabledNotifications90)
    }

    // 设置通知启用状态
    static func setNotificationEnabled(percentage: Int, enabled: Bool) {
        var preferences = loadPreferences()
        if percentage == 70 {
            preferences.enabledNotifications70 = enabled
        } else if percentage == 90 {
            preferences.enabledNotifications90 = enabled
        }
        savePreferences(preferences)
    }

    // 获取语言设置
    static func getLanguage() -> String {
        let preferences = loadPreferences()
        return preferences.language
    }

    // 设置语言
    static func setLanguage(_ language: String) {
        var preferences = loadPreferences()
        preferences.language = language
        savePreferences(preferences)
    }

    // 获取时区
    static func getTimezone() -> String {
        let preferences = loadPreferences()
        return preferences.timezone
    }

    // MARK: - 配置保存到本地文件（可选，用于更复杂的持久化）

    // 获取ccseva配置目录
    static func getCCSevaConfigDirectory() -> URL {
        let fileManager = FileManager.default
        let homeDir = fileManager.homeDirectoryForCurrentUser
        let configDir = homeDir.appendingPathComponent(".ccseva")

        // 创建目录（如果不存在）
        try? fileManager.createDirectory(at: configDir, withIntermediateDirectories: true)

        return configDir
    }

    // 保存设置到JSON文件（备用方案）
    static func savePreferencesToFile(_ preferences: Preferences) throws {
        let configDir = getCCSevaConfigDirectory()
        let settingsFile = configDir.appendingPathComponent("settings.json")

        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let data = try encoder.encode(preferences)

        try data.write(to: settingsFile)
        print("✅ 设置已保存到文件: \(settingsFile.path)")
    }

    // 从文件加载设置（备用方案）
    static func loadPreferencesFromFile() -> Preferences? {
        let configDir = getCCSevaConfigDirectory()
        let settingsFile = configDir.appendingPathComponent("settings.json")

        guard FileManager.default.fileExists(atPath: settingsFile.path) else {
            return nil
        }

        do {
            let data = try Data(contentsOf: settingsFile)
            let decoder = JSONDecoder()
            return try decoder.decode(Preferences.self, from: data)
        } catch {
            print("⚠️ 从文件加载设置失败: \(error)")
            return nil
        }
    }
}
