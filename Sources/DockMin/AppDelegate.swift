import AppKit
import ApplicationServices

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private var statusItem: NSStatusItem!
    private var monitor = DockMonitor()
    private var settingsWindowController: SettingsWindowController?

    private var infoItem: NSMenuItem!
    private var settingsItem: NSMenuItem!
    private var autoStartItem: NSMenuItem!
    private var axItem: NSMenuItem!
    private var imItem: NSMenuItem!
    private var hideItem: NSMenuItem!
    private var quitItem: NSMenuItem!

    func applicationDidFinishLaunching(_ notification: Notification) {
        Log.write("DockMin 应用启动，开机自启状态 = \(autoStartStatusText)")
        AppAppearance.apply()
        setupStatusItem()
        requestAccessibilityIfNeeded()
        monitor.start()

        NotificationCenter.default.addObserver(
            self,
            selector: #selector(applyLanguage),
            name: L10n.didChangeNotification,
            object: nil
        )

        if CommandLine.arguments.contains("--settings") {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
                self?.openSettings()
            }
        }
    }

    private func setupStatusItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        if let button = statusItem.button {
            button.image = NSImage(
                systemSymbolName: "arrow.down.right.and.arrow.up.left",
                accessibilityDescription: "DockMin"
            )
            button.toolTip = "DockMin"
            button.setAccessibilityLabel("DockMin")
        }

        let menu = NSMenu()
        menu.delegate = self

        infoItem = NSMenuItem(title: "", action: nil, keyEquivalent: "")
        infoItem.isEnabled = false
        menu.addItem(infoItem)

        settingsItem = NSMenuItem(title: "", action: #selector(openSettings), keyEquivalent: ",")
        settingsItem.target = self
        menu.addItem(settingsItem)

        menu.addItem(.separator())

        autoStartItem = NSMenuItem(title: "", action: #selector(toggleAutoStart), keyEquivalent: "")
        autoStartItem.target = self
        menu.addItem(autoStartItem)

        menu.addItem(.separator())

        axItem = NSMenuItem(title: "", action: #selector(openAccessibilitySettings), keyEquivalent: "")
        axItem.target = self
        menu.addItem(axItem)

        imItem = NSMenuItem(title: "", action: #selector(openInputMonitoringSettings), keyEquivalent: "")
        imItem.target = self
        menu.addItem(imItem)

        hideItem = NSMenuItem(title: "", action: #selector(hideStatusItem), keyEquivalent: "")
        hideItem.target = self
        menu.addItem(hideItem)

        menu.addItem(.separator())

        quitItem = NSMenuItem(title: "", action: #selector(quit), keyEquivalent: "q")
        quitItem.target = self
        menu.addItem(quitItem)

        statusItem.menu = menu
        applyLanguage()
    }

    @objc private func applyLanguage() {
        infoItem.title = L10n.text("点前台应用的 Dock 图标即可最小化", "Click the Dock icon of the active app to minimize")
        settingsItem.title = L10n.text("设置…", "Settings…")
        axItem.title = L10n.text("辅助功能权限…", "Accessibility Permission…")
        imItem.title = L10n.text("输入监控权限…", "Input Monitoring Permission…")
        hideItem.title = L10n.text("隐藏菜单栏图标", "Hide Menu Bar Icon")
        quitItem.title = L10n.text("退出 DockMin", "Quit DockMin")
        updateAutoStartTitle()
        settingsWindowController?.refreshTitle()
    }

    private func updateAutoStartTitle() {
        let title = L10n.text("开机自启", "Launch at Login")
        autoStartItem.title = title
        autoStartItem.state = isAutoStartEnabled ? .on : .off
    }

    func menuWillOpen(_ menu: NSMenu) {
        updateAutoStartTitle()
    }

    /// 应用已在运行时再次双击 DockMin.app，会把菜单栏图标重新唤出
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !statusItem.isVisible {
            statusItem.isVisible = true
            Log.write("菜单栏图标已重新显示")
        }
        return true
    }

    // MARK: - 设置窗口

    @objc private func openSettings() {
        Log.write("打开设置窗口")
        if settingsWindowController == nil {
            settingsWindowController = SettingsWindowController(
                isIconVisible: { [weak self] in self?.statusItem.isVisible ?? true },
                setIconVisible: { [weak self] visible in
                    self?.statusItem.isVisible = visible
                    Log.write(visible ? "菜单栏图标已显示" : "菜单栏图标已隐藏")
                },
                onLanguageChange: { [weak self] in
                    self?.applyLanguage()
                }
            )
        }
        settingsWindowController?.present()
    }

    @objc private func hideStatusItem() {
        statusItem.isVisible = false
        Log.write("菜单栏图标已隐藏（再次打开 DockMin.app 可唤回）")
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
            showAlert(L10n.text("设置开机自启失败：", "Failed to set launch at login: ") + error.localizedDescription)
        }
        updateAutoStartTitle()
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
        alert.addButton(withTitle: L10n.text("好", "OK"))
        alert.runModal()
    }

    @objc private func quit() {
        NSApp.terminate(nil)
    }
}
