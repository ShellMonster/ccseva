import SwiftUI
import UserNotifications
import Combine

// MARK: - Terminal视图
struct TerminalView_Full: View {
    @EnvironmentObject var appState: AppState

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                if let stats = appState.stats {
                    VStack(alignment: .leading, spacing: 8) {
                        TerminalLineView(label: "plan", value: stats.currentPlan.displayName)
                        TerminalLineView(label: "total_tokens", value: "\(stats.totalTokens)")
                        TerminalLineView(label: "percentage_used", value: String(format: "%.1f%%", stats.percentageUsed))
                        TerminalLineView(label: "burn_rate", value: String(format: "%.2f tokens/hour", stats.burnRate))
                        TerminalLineView(label: "total_cost", value: String(format: "$%.2f", stats.totalCost))

                        if let remaining = stats.remainingHours {
                            TerminalLineView(label: "hours_remaining", value: String(format: "%.1f", remaining))
                        }

                        TerminalLineView(label: "token_limit", value: "\(stats.tokenLimit)")
                        TerminalLineView(label: "models_tracked", value: "\(stats.modelBreakdown.count)")
                        TerminalLineView(label: "days_tracked", value: "\(stats.dailyUsage.count)")

                        if let resetTime = stats.resetTime {
                            TerminalLineView(label: "reset_time", value: resetTime)
                        }
                    }
                    .padding(16)
                    .font(.system(.body, design: .monospaced))
                    .foregroundColor(.green)
                    .background(Color.black)

                    Spacer()
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(Color.black)
    }
}

struct TerminalLineView: View {
    let label: String
    let value: String

    var body: some View {
        HStack {
            Text("$ ")
                .foregroundColor(.green)
            +
            Text(label)
                .foregroundColor(.green)

            Spacer()

            Text(value)
                .foregroundColor(.cyan)
        }
        .padding(.vertical, 4)
    }
}

// MARK: - Live Monitoring视图
struct LiveMonitoringView_Full: View {
    @EnvironmentObject var appState: AppState
    @State private var updateCounter = 0

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                HStack {
                    Text("Real-time Monitoring")
                        .font(.headline)

                    Spacer()

                    HStack(spacing: 4) {
                        Circle()
                            .fill(Color.green)
                            .frame(width: 8, height: 8)

                        Text("Live")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                }

                if let stats = appState.stats {
                    VStack(alignment: .leading, spacing: 12) {
                        Text("Active Sessions")
                            .font(.subheadline)
                            .foregroundColor(.secondary)

                        ForEach(stats.sessionBlocks.filter { $0.isActive }.prefix(5), id: \.id) { block in
                            SessionBlockRowView(block: block)
                        }

                        if stats.sessionBlocks.filter({ $0.isActive }).isEmpty {
                            Text("No active sessions")
                                .font(.caption)
                                .foregroundColor(.secondary)
                                .padding(.vertical, 8)
                        }
                    }

                    VStack(alignment: .leading, spacing: 12) {
                        Text("Recent Sessions")
                            .font(.subheadline)
                            .foregroundColor(.secondary)

                        ForEach(stats.sessionBlocks.filter { !$0.isActive }.prefix(5), id: \.id) { block in
                            SessionBlockRowView(block: block, isActive: false)
                        }
                    }
                }

                Spacer()
            }
            .padding(16)
        }
        .onReceive(Timer.publish(every: 1, on: .main, in: .common).autoconnect()) { _ in
            updateCounter += 1
        }
    }
}

struct SessionBlockRowView: View {
    let block: SessionBlock
    let isActive: Bool

    init(block: SessionBlock, isActive: Bool = true) {
        self.block = block
        self.isActive = isActive
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                HStack(spacing: 6) {
                    Circle()
                        .fill(isActive ? Color.green : Color.gray)
                        .frame(width: 8, height: 8)

                    Text(block.startTime, style: .time)
                        .font(.system(.caption, design: .monospaced))

                    if isActive {
                        Text("active")
                            .font(.system(.caption2, design: .monospaced))
                            .foregroundColor(.green)
                    }
                }

                Spacer()

                Text("\(block.tokenCount) tk")
                    .font(.system(.caption, design: .monospaced))
                    .foregroundColor(.secondary)
            }

            HStack(spacing: 12) {
                Text(block.durationFormatted)
                    .font(.system(.caption, design: .monospaced))
                    .foregroundColor(.secondary)

                Text(String(format: "$%.3f", block.costUSD))
                    .font(.system(.caption, design: .monospaced))
                    .foregroundColor(.secondary)

                Spacer()

                if !block.models.isEmpty {
                    Text("\(block.models.count) models")
                        .font(.system(.caption2, design: .monospaced))
                        .foregroundColor(.secondary)
                }
            }
        }
        .padding(10)
        .background(Color(.controlBackgroundColor))
        .cornerRadius(8)
    }
}

// MARK: - Settings面板
struct SettingsPanel_Full: View {
    @EnvironmentObject var appState: AppState
    @State private var tempLanguage: String = ""

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                // 计划设置
                VStack(alignment: .leading, spacing: 12) {
                    Text("Claude Plan")
                        .font(.headline)

                    Picker("Plan", selection: Binding(
                        get: { appState.preferences.plan },
                        set: { appState.setPlan($0) }
                    )) {
                        ForEach(Plan.allCases, id: \.self) { plan in
                            Text(plan.displayName).tag(plan)
                        }
                    }
                    .pickerStyle(.segmented)

                    if appState.preferences.plan == .custom {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Custom Token Limit")
                                .font(.caption)
                                .foregroundColor(.secondary)

                            Stepper(
                                value: Binding(
                                    get: { appState.preferences.customTokenLimit },
                                    set: { appState.preferences.customTokenLimit = $0; appState.savePreferences() }
                                ),
                                in: 1000...1000000,
                                step: 1000
                            ) {
                                HStack {
                                    Text("Daily Limit")
                                    Spacer()
                                    Text("\(appState.preferences.customTokenLimit)")
                                        .font(.system(.body, design: .monospaced))
                                        .foregroundColor(.blue)
                                }
                            }
                        }
                    }
                }
                .padding(12)
                .background(Color(.controlBackgroundColor))
                .cornerRadius(8)

                // 通知设置
                VStack(alignment: .leading, spacing: 12) {
                    Text("Notifications")
                        .font(.headline)

                    Toggle(isOn: Binding(
                        get: { appState.preferences.enabledNotifications70 },
                        set: { appState.setNotificationEnabled(percentage: 70, enabled: $0) }
                    )) {
                        Text("Notify at 70% usage")
                            .font(.body)
                    }

                    Toggle(isOn: Binding(
                        get: { appState.preferences.enabledNotifications90 },
                        set: { appState.setNotificationEnabled(percentage: 90, enabled: $0) }
                    )) {
                        Text("Notify at 90% usage")
                            .font(.body)
                    }
                }
                .padding(12)
                .background(Color(.controlBackgroundColor))
                .cornerRadius(8)

                // 菜单栏显示模式
                VStack(alignment: .leading, spacing: 12) {
                    Text("Menu Bar Display")
                        .font(.headline)

                    Picker("Display Mode", selection: Binding(
                        get: { appState.preferences.menuBarDisplayMode },
                        set: { appState.setMenuBarDisplayMode($0) }
                    )) {
                        ForEach(DisplayMode.allCases, id: \.self) { mode in
                            Text(mode.displayName).tag(mode)
                        }
                    }
                    .pickerStyle(.segmented)
                }
                .padding(12)
                .background(Color(.controlBackgroundColor))
                .cornerRadius(8)

                // 系统设置
                VStack(alignment: .leading, spacing: 12) {
                    Text("System")
                        .font(.headline)

                    HStack {
                        Text("Timezone")
                            .font(.body)
                        Spacer()
                        Text(appState.preferences.timezone)
                            .font(.system(.caption, design: .monospaced))
                            .foregroundColor(.secondary)
                    }

                    if let stats = appState.stats, let resetTime = stats.resetTime {
                        HStack {
                            Text("Reset In")
                                .font(.body)
                            Spacer()
                            Text(resetTime)
                                .font(.system(.caption, design: .monospaced))
                                .foregroundColor(.secondary)
                        }
                    }
                }
                .padding(12)
                .background(Color(.controlBackgroundColor))
                .cornerRadius(8)

                Spacer()
            }
            .padding(16)
        }
    }
}
