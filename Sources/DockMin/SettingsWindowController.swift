import AppKit

final class SettingsWindowController: NSWindowController {
    private let settingsViewController: SettingsViewController

    init(
        isIconVisible: @escaping () -> Bool,
        setIconVisible: @escaping (Bool) -> Void,
        onLanguageChange: @escaping () -> Void
    ) {
        settingsViewController = SettingsViewController()
        settingsViewController.isIconVisible = isIconVisible
        settingsViewController.setIconVisible = setIconVisible
        settingsViewController.onLanguageChange = onLanguageChange

        let window = NSWindow(contentViewController: settingsViewController)
        window.styleMask = [.titled, .closable, .miniaturizable]
        window.title = L10n.text("DockMin 设置", "DockMin Settings")
        window.isReleasedWhenClosed = false
        window.center()
        super.init(window: window)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func present() {
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
        window?.orderFrontRegardless()
        Log.write("设置窗口已打开: visible=\(window?.isVisible ?? false) frame=\(String(describing: window?.frame))")
    }

    func refreshTitle() {
        window?.title = L10n.text("DockMin 设置", "DockMin Settings")
    }
}
