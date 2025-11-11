import AppKit
import SwiftUI
import Combine

// MARK: - 菜单栏控制器
class StatusBarController: ObservableObject {
    private var statusItem: NSStatusItem?
    private var popover: NSPopover?
    private let appState: AppState
    private var cancellables = Set<AnyCancellable>()
    private var alternateDisplayActive = false
    private var showPercentage = true

    init(appState: AppState) {
        self.appState = appState
        setupStatusBar()
        setupPopover()
        setupMenuBarUpdates()
        setupContextMenu()
    }

    // MARK: - 私有初始化方法

    // 设置菜单栏项
    private func setupStatusBar() {
        let statusBar = NSStatusBar.system
        statusItem = statusBar.statusItem(withLength: NSStatusItem.variableLength)

        if let button = statusItem?.button {
            button.title = "Loading..."
            button.action = #selector(togglePopover)
            button.target = self
            button.font = NSFont.monospacedSystemFont(ofSize: 11, weight: .regular)
        }
    }

    // 设置Popover窗口
    private func setupPopover() {
        popover = NSPopover()
        popover?.contentSize = NSSize(width: 600, height: 700)
        popover?.behavior = .transient
        popover?.contentViewController = NSHostingController(
            rootView: MainContentView()
                .environmentObject(appState)
        )
    }

    // 设置菜单栏更新监听
    private func setupMenuBarUpdates() {
        appState.$stats
            .receive(on: DispatchQueue.main)
            .sink { [weak self] stats in
                self?.updateMenuBarDisplay(stats)
            }
            .store(in: &cancellables)

        appState.$preferences
            .map { $0.menuBarDisplayMode }
            .removeDuplicates()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] mode in
                if mode == .alternate {
                    self?.startAlternateDisplay()
                } else {
                    self?.stopAlternateDisplay()
                }
            }
            .store(in: &cancellables)
    }

    // 设置右键菜单
    private func setupContextMenu() {
        if let button = statusItem?.button {
            let menu = NSMenu()

            let refreshItem = NSMenuItem(title: "Refresh Now", action: #selector(refreshData), keyEquivalent: "R")
            refreshItem.target = self
            menu.addItem(refreshItem)

            menu.addItem(NSMenuItem.separator())

            let settingsItem = NSMenuItem(title: "Settings", action: #selector(openSettings), keyEquivalent: ",")
            settingsItem.target = self
            menu.addItem(settingsItem)

            menu.addItem(NSMenuItem.separator())

            let quitItem = NSMenuItem(title: "Quit CCSeva", action: #selector(quitApp), keyEquivalent: "Q")
            quitItem.target = self
            menu.addItem(quitItem)

            button.menu = menu
        }
    }

    // MARK: - 公开方法

    // 切换Popover显示/隐藏
    @objc func togglePopover() {
        guard let button = statusItem?.button, let popover = popover else { return }

        if popover.isShown {
            popover.performClose(nil)
            appState.isPopoverShown = false
        } else {
            popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
            appState.isPopoverShown = true
        }
    }

    // MARK: - 菜单栏显示更新

    // 更新菜单栏显示文本
    private func updateMenuBarDisplay(_ stats: UsageStats?) {
        guard let stats = stats else {
            updateButtonTitle("--")
            return
        }

        let displayText = formatMenuBarText(stats)
        updateButtonTitle(displayText)
    }

    // 格式化菜单栏文本
    private func formatMenuBarText(_ stats: UsageStats) -> String {
        switch appState.preferences.menuBarDisplayMode {
        case .percentage:
            return String(format: "%d%%", Int(stats.percentageUsed))
        case .cost:
            return String(format: "$%.2f", stats.totalCost)
        case .alternate:
            // 交替显示由定时器处理
            return showPercentage
                ? String(format: "%d%%", Int(stats.percentageUsed))
                : String(format: "$%.2f", stats.totalCost)
        }
    }

    // 启动交替显示
    private func startAlternateDisplay() {
        stopAlternateDisplay()
        alternateDisplayActive = true
        showPercentage = true

        DispatchQueue.main.asyncAfter(deadline: .now() + 3) { [weak self] in
            self?.toggleAlternateDisplay()
        }
    }

    // 停止交替显示
    private func stopAlternateDisplay() {
        alternateDisplayActive = false
    }

    // 切换交替显示内容
    private func toggleAlternateDisplay() {
        guard alternateDisplayActive else { return }

        showPercentage.toggle()

        if let stats = appState.stats {
            let displayText = formatMenuBarText(stats)
            updateButtonTitle(displayText)
        }

        DispatchQueue.main.asyncAfter(deadline: .now() + 3) { [weak self] in
            self?.toggleAlternateDisplay()
        }
    }

    // 更新按钮标题
    private func updateButtonTitle(_ title: String) {
        DispatchQueue.main.async { [weak self] in
            self?.statusItem?.button?.title = title
        }
    }

    // MARK: - 菜单项操作

    @objc func refreshData() {
        Task {
            await appState.forceRefresh()
        }
    }

    @objc func openSettings() {
        appState.currentView = .settings
        togglePopover()
    }

    @objc func quitApp() {
        NSApplication.shared.terminate(nil)
    }

    // MARK: - 清理

    deinit {
        stopAlternateDisplay()
    }
}
