import AppKit
import ApplicationServices

final class SettingsViewController: NSViewController {
    var isIconVisible: () -> Bool = { true }
    var setIconVisible: (Bool) -> Void = { _ in }
    var onLanguageChange: () -> Void = {}

    private let launchSwitch = NSSwitch()
    private let iconSwitch = NSSwitch()
    private let accessibilityLabel = NSTextField(labelWithString: "")
    private let accessibilityButton = NSButton(title: "", target: nil, action: nil)
    private let appearanceControl = NSSegmentedControl(
        labels: AppAppearance.allCases.map { $0.displayName },
        trackingMode: .selectOne,
        target: nil,
        action: nil
    )
    private let languageControl = NSSegmentedControl(
        labels: AppLanguage.allCases.map { $0.displayName },
        trackingMode: .selectOne,
        target: nil,
        action: nil
    )
    private let errorLabel = NSTextField(labelWithString: "")
    private let subtitleLabel = NSTextField(labelWithString: "")
    private let versionLabel = NSTextField(labelWithString: "")
    private var localizedLabels: [(label: NSTextField, chinese: String, english: String)] = []

    private var versionText: String {
        let short = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0"
        let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "1"
        return "\(short) (\(build))"
    }

    override func loadView() {
        let root = NSView(frame: NSRect(x: 0, y: 0, width: 470, height: 420))

        let iconView = NSImageView(image: NSApp.applicationIconImage)
        iconView.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            iconView.widthAnchor.constraint(equalToConstant: 44),
            iconView.heightAnchor.constraint(equalToConstant: 44)
        ])

        let nameLabel = NSTextField(labelWithString: "DockMin")
        nameLabel.font = .systemFont(ofSize: 16, weight: .semibold)
        subtitleLabel.font = .systemFont(ofSize: 11)
        subtitleLabel.textColor = .secondaryLabelColor

        let headerText = NSStackView(views: [nameLabel, subtitleLabel])
        headerText.orientation = .vertical
        headerText.alignment = .leading
        headerText.spacing = 2

        let header = NSStackView(views: [iconView, headerText])
        header.orientation = .horizontal
        header.alignment = .centerY
        header.spacing = 12

        launchSwitch.target = self
        launchSwitch.action = #selector(launchSwitchChanged)
        iconSwitch.target = self
        iconSwitch.action = #selector(iconSwitchChanged)

        accessibilityLabel.font = .systemFont(ofSize: 12)
        accessibilityButton.bezelStyle = .rounded
        accessibilityButton.controlSize = .small
        accessibilityButton.target = self
        accessibilityButton.action = #selector(openAccessibilitySettings)
        let accessibilityRow = NSStackView(views: [accessibilityLabel, accessibilityButton])
        accessibilityRow.orientation = .horizontal
        accessibilityRow.spacing = 8
        accessibilityRow.alignment = .centerY

        appearanceControl.target = self
        appearanceControl.action = #selector(appearanceChanged)
        appearanceControl.segmentStyle = .rounded

        languageControl.target = self
        languageControl.action = #selector(languageChanged)
        languageControl.segmentStyle = .rounded

        let grid = NSGridView(views: [
            [makeTitleLabel("开机自启", "Launch at Login"), launchSwitch],
            [makeTitleLabel("辅助功能权限", "Accessibility"), accessibilityRow],
            [makeTitleLabel("菜单栏图标", "Menu Bar Icon"), iconSwitch],
            [makeTitleLabel("外观", "Appearance"), appearanceControl],
            [makeTitleLabel("语言", "Language"), languageControl]
        ])
        grid.rowSpacing = 12
        grid.columnSpacing = 12
        grid.column(at: 0).xPlacement = .trailing
        grid.column(at: 1).xPlacement = .trailing
        grid.rowAlignment = .firstBaseline

        errorLabel.font = .systemFont(ofSize: 11)
        errorLabel.textColor = .systemRed
        errorLabel.isHidden = true

        versionLabel.font = .systemFont(ofSize: 11)
        versionLabel.textColor = .secondaryLabelColor
        let footer = NSStackView(views: [versionLabel])
        footer.orientation = .horizontal

        let stack = NSStackView(views: [
            header,
            makeSeparator(),
            grid,
            errorLabel,
            makeSeparator(),
            footer
        ])
        stack.orientation = .vertical
        stack.alignment = .width
        stack.spacing = 14
        stack.translatesAutoresizingMaskIntoConstraints = false
        root.addSubview(stack)

        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 20),
            stack.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -20),
            stack.topAnchor.constraint(equalTo: root.topAnchor, constant: 20),
            stack.bottomAnchor.constraint(lessThanOrEqualTo: root.bottomAnchor, constant: -20)
        ])

        view = root
        applyLanguage()
    }

    override func viewWillAppear() {
        super.viewWillAppear()
        refresh()
    }

    private func makeTitleLabel(_ chinese: String, _ english: String) -> NSTextField {
        let label = NSTextField(labelWithString: L10n.text(chinese, english))
        label.font = .systemFont(ofSize: 13)
        localizedLabels.append((label, chinese, english))
        return label
    }

    private func makeSeparator() -> NSBox {
        let box = NSBox()
        box.boxType = .separator
        box.translatesAutoresizingMaskIntoConstraints = false
        return box
    }

    private func refresh() {
        launchSwitch.state = LoginItemManager.isEnabled ? .on : .off
        iconSwitch.state = isIconVisible() ? .on : .off

        let granted = AXIsProcessTrusted()
        accessibilityLabel.stringValue = granted
            ? L10n.text("已授权", "Granted")
            : L10n.text("未授权", "Not granted")
        accessibilityLabel.textColor = granted ? .systemGreen : .systemOrange

        if let index = AppLanguage.allCases.firstIndex(of: L10n.language) {
            languageControl.selectedSegment = index
        }
        if let index = AppAppearance.allCases.firstIndex(of: AppAppearance.current) {
            appearanceControl.selectedSegment = index
        }
    }

    private func applyLanguage() {
        subtitleLabel.stringValue = L10n.text(
            "点击前台应用的 Dock 图标即可最小化窗口",
            "Click the Dock icon of the active app to minimize it"
        )
        for item in localizedLabels {
            item.label.stringValue = L10n.text(item.chinese, item.english)
        }
        accessibilityButton.title = L10n.text("打开设置", "Open")
        versionLabel.stringValue = L10n.text("版本 ", "Version ") + versionText

        // 外观分段控件的标题随语言变化
        appearanceControl.segmentCount = AppAppearance.allCases.count
        for (index, item) in AppAppearance.allCases.enumerated() {
            appearanceControl.setLabel(item.displayName, forSegment: index)
        }
        if let index = AppAppearance.allCases.firstIndex(of: AppAppearance.current) {
            appearanceControl.selectedSegment = index
        }

        refresh()
    }

    // MARK: - 交互

    @objc private func launchSwitchChanged() {
        let enable = launchSwitch.state == .on
        do {
            if enable {
                try LoginItemManager.enable()
            } else {
                try LoginItemManager.disable()
            }
            errorLabel.isHidden = true
            Log.write(enable ? "已开启开机自启" : "已关闭开机自启")
        } catch {
            errorLabel.stringValue = L10n.text("设置失败：", "Failed: ") + error.localizedDescription
            errorLabel.isHidden = false
            launchSwitch.state = LoginItemManager.isEnabled ? .on : .off
        }
    }

    @objc private func iconSwitchChanged() {
        setIconVisible(iconSwitch.state == .on)
    }

    @objc private func appearanceChanged() {
        let index = appearanceControl.selectedSegment
        guard index >= 0, index < AppAppearance.allCases.count else { return }
        AppAppearance.current = AppAppearance.allCases[index]
        Log.write("外观已切换为 \(AppAppearance.current.rawValue)")
    }

    @objc private func languageChanged() {
        let index = languageControl.selectedSegment
        guard index >= 0, index < AppLanguage.allCases.count else { return }
        L10n.language = AppLanguage.allCases[index]
        applyLanguage()
        onLanguageChange()
    }

    @objc private func openAccessibilitySettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
    }
}
