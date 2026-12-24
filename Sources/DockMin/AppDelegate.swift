import AppKit
import ApplicationServices

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private var statusItem: NSStatusItem!
    private var autoStartItem: NSMenuItem!
    private let monitor = DockMonitor()

    func applicationDidFinishLaunching(_ notification: Notification) {
        Log.write("DockMin 应用启动，开机自启状态 = \(autoStartStatusText)")
        setupStatusItem()
        requestAccessibilityIfNeeded()
        monitor.start()
    }

    private func setupStatusItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        if let button = statusItem.button {
            button.image = NSImage(
                systemSymbolName: "arrow.down.right.and.arrow.up.left",
                accessibilityDescription: "DockMin"
            )
        }

        let menu = NSMenu()
        menu.delegate = self

        let infoItem = NSMenuItem(
            title: "点前台应用的 Dock 图标即可最小化",
            action: nil,
            keyEquivalent: ""
        )
        infoItem.isEnabled = false
        menu.addItem(infoItem)

        menu.addItem(.separator())

        autoStartItem = NSMenuItem(title: "开机自启", action: #selector(toggleAutoStart), keyEquivalent: "")
        autoStartItem.target = self
        autoStartItem.state = isAutoStartEnabled ? .on : .off
        menu.addItem(autoStartItem)

        menu.addItem(.separator())

        let axItem = NSMenuItem(title: "辅助功能权限…", action: #selector(openAccessibilitySettings), keyEquivalent: "")
        axItem.target = self
        menu.addItem(axItem)

        let imItem = NSMenuItem(title: "输入监控权限…", action: #selector(openInputMonitoringSettings), keyEquivalent: "")
        imItem.target = self
        menu.addItem(imItem)

        menu.addItem(.separator())

        let quitItem = NSMenuItem(title: "退出 DockMin", action: #selector(quit), keyEquivalent: "q")
        quitItem.target = self
        menu.addItem(quitItem)

        statusItem.menu = menu
    }

    func menuWillOpen(_ menu: NSMenu) {
        autoStartItem.state = isAutoStartEnabled ? .on : .off
    }

    // MARK: - 开机自启

    private var autoStartStatusText: String {
        isAutoStartEnabled ? "已开启" : "未开启"
    }

    private var isAutoStartEnabled: Bool {
        LoginItemManager.isEnabled
    }

    @objc private func toggleAutoStart() {
        do {
            if LoginItemManager.isEnabled {
                try LoginItemManager.disable()
                Log.write("已关闭开机自启")
            } else {
                try LoginItemManager.enable()
                Log.write("已开启开机自启")
            }
        } catch {
            Log.write("设置开机自启失败: \(error.localizedDescription)")
            showAlert("设置开机自启失败：\(error.localizedDescription)")
        }

        autoStartItem.state = isAutoStartEnabled ? .on : .off
    }

    private func openLoginItemsSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.LoginItems-Settings.extension") {
            NSWorkspace.shared.open(url)
        }
    }

    // MARK: - 权限

    private func requestAccessibilityIfNeeded() {
        guard !AXIsProcessTrusted() else { return }
        let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
        AXIsProcessTrustedWithOptions(options)
    }

    @objc private func openAccessibilitySettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
    }

    @objc private func openInputMonitoringSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ListenEvent") {
            NSWorkspace.shared.open(url)
        }
    }

    private func showAlert(_ message: String) {
        let alert = NSAlert()
        alert.messageText = "DockMin"
        alert.informativeText = message
        alert.alertStyle = .warning
        alert.addButton(withTitle: "好")
        alert.runModal()
    }

    @objc private func quit() {
        NSApp.terminate(nil)
    }
}
