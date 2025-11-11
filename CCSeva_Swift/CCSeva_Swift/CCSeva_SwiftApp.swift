//
//  CCSeva_SwiftApp.swift
//  CCSeva_Swift
//
//  Created by 道长 on 2025/11/10.
//

import SwiftUI
import UserNotifications

@main
struct CCSeva_SwiftApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var appDelegate

    var body: some Scene {
        // 隐藏默认窗口，使用AppDelegate管理菜单栏和Popover
        Settings { EmptyView() }
    }
}

// MARK: - AppDelegate for macOS
class AppDelegate: NSObject, NSApplicationDelegate {
    var statusBarController: StatusBarController?
    var appState: AppState!

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSLog("=== applicationDidFinishLaunching called ===")
        writeDebugLog("=== applicationDidFinishLaunching called ===")
        // 初始化全局状态
        appState = AppState()

        // 创建菜单栏控制器
        statusBarController = StatusBarController(appState: appState)

        // 请求通知权限
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        // 关闭Popover窗口后应用继续运行
        return false
    }
}
