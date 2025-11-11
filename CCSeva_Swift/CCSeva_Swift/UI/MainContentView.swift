import SwiftUI

// MARK: - 主容器视图
struct MainContentView: View {
    @EnvironmentObject var appState: AppState
    @State private var isRefreshing = false

    var body: some View {
        ZStack {
            // 背景
            Color(.controlBackgroundColor).ignoresSafeArea()

            VStack(spacing: 0) {
                // 标题栏和Tab导航
                VStack(spacing: 12) {
                    HStack {
                        Text("CCSeva")
                            .font(.system(.headline, design: .monospaced))
                        Spacer()
                        Button(action: {
                            Task {
                                isRefreshing = true
                                await appState.forceRefresh()
                                isRefreshing = false
                            }
                        }) {
                            Image(systemName: "arrow.clockwise")
                                .font(.system(size: 12))
                                .opacity(isRefreshing ? 0.5 : 1.0)
                        }
                        .buttonStyle(.plain)
                        .disabled(isRefreshing || appState.isLoading)
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)

                    // Tab导航
                    NavigationTabsView()
                        .environmentObject(appState)
                }
                .background(Color(.controlBackgroundColor))
                .borderTop()

                Divider()

                // 内容区域
                Group {
                    if appState.isLoading && appState.stats == nil {
                        LoadingScreenView()
                    } else if let error = appState.currentError {
                        ErrorStateView(error: error, retryAction: {
                            Task {
                                await appState.forceRefresh()
                            }
                        })
                    } else {
                        currentView
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
    }

    @ViewBuilder
    private var currentView: some View {
        switch appState.currentView {
        case .dashboard:
            DashboardView_Full()
                .environmentObject(appState)
        case .analytics:
            AnalyticsView_Full()
                .environmentObject(appState)
        case .terminal:
            TerminalView_Full()
                .environmentObject(appState)
        case .liveMonitoring:
            LiveMonitoringView_Full()
                .environmentObject(appState)
        case .settings:
            SettingsPanel_Full()
                .environmentObject(appState)
        }
    }
}

// MARK: - Tab导航视图
struct NavigationTabsView: View {
    @EnvironmentObject var appState: AppState

    var body: some View {
        HStack(spacing: 0) {
            ForEach([ViewType.dashboard, .analytics, .terminal, .liveMonitoring, .settings], id: \.self) { view in
                Button(action: {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        appState.currentView = view
                    }
                }) {
                    Text(view.displayName)
                        .font(.system(.caption, design: .rounded))
                        .foregroundColor(appState.currentView == view ? .blue : .secondary)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                }
                .buttonStyle(.plain)
                .background(
                    appState.currentView == view
                        ? Color.blue.opacity(0.1)
                        : Color.clear
                )
                if view != .settings {
                    Divider()
                }
            }
        }
        .padding(.horizontal, 16)
    }
}

// MARK: - 加载屏幕
struct LoadingScreenView: View {
    @State private var isAnimating = false

    var body: some View {
        VStack(spacing: 16) {
            ProgressView()
                .scaleEffect(1.5)

            Text("Loading Usage Data...")
                .font(.system(.body, design: .monospaced))
                .foregroundColor(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(.controlBackgroundColor))
    }
}

// MARK: - 错误状态视图
struct ErrorStateView: View {
    let error: String
    let retryAction: () -> Void

    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 32))
                .foregroundColor(.orange)

            Text("Failed to Load Data")
                .font(.headline)

            Text(error)
                .font(.caption)
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)

            Button(action: retryAction) {
                Text("Retry")
                    .font(.system(.caption, design: .rounded))
                    .padding(.horizontal, 16)
                    .padding(.vertical, 8)
                    .background(Color.blue)
                    .foregroundColor(.white)
                    .cornerRadius(6)
            }
            .buttonStyle(.plain)
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(.controlBackgroundColor))
    }
}

// MARK: - 占位符视图（待实现）
struct AnalyticsView_Full: View {
    @EnvironmentObject var appState: AppState

    var body: some View {
        VStack {
            Text("Analytics - Coming Soon")
                .font(.headline)
            Spacer()
        }
        .padding(16)
    }
}

struct TerminalView_Full: View {
    @EnvironmentObject var appState: AppState

    var body: some View {
        VStack {
            Text("Terminal - Coming Soon")
                .font(.headline)
            Spacer()
        }
        .padding(16)
    }
}

struct LiveMonitoringView_Full: View {
    @EnvironmentObject var appState: AppState

    var body: some View {
        VStack {
            Text("Live Monitoring - Coming Soon")
                .font(.headline)
            Spacer()
        }
        .padding(16)
    }
}

struct SettingsPanel_Full: View {
    @EnvironmentObject var appState: AppState

    var body: some View {
        VStack {
            Text("Settings - Coming Soon")
                .font(.headline)
            Spacer()
        }
        .padding(16)
    }
}

// MARK: - 视图扩展
extension View {
    func borderTop() -> some View {
        self
            .overlay(
                VStack {
                    Divider()
                    Spacer()
                },
                alignment: .top
            )
    }
}

#Preview {
    MainContentView()
        .environmentObject(AppState())
}
