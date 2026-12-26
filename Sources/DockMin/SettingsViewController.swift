import AppKit
import ApplicationServices

final class SettingsViewController: NSViewController {
    var isIconVisible: () -> Bool = { true }
    var setIconVisible: (Bool) -> Void = { _ in }
    var onLanguageChange: () -> Void = {}

    private let launchSwitch = NSSwitch()
    private let iconSwitch = NSSwitch()
    private let enableSwitch = NSSwitch()
    private let delaySlider = NSSlider()
    private let delayValueLabel = NSTextField(labelWithString: "")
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

    // 排除名单
    private let exclusionTitleLabel = NSTextField(labelWithString: "")
    private let exclusionTable = NSTableView()
    private let exclusionScroll = NSScrollView()
    private let addAppButton = NSPopUpButton(frame: .zero, pullsDown: true)
    private let removeAppButton = NSButton(title: "", target: nil, action: nil)
    private var excludedIDs: [String] = []
    private var trustRefreshTimer: Timer?
    private let diagnosticsButton = NSButton(title: "", target: nil, action: nil)
    private let updateButton = NSButton(title: "", target: nil, action: nil)

    private var versionText: String {
        let short = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0"
        let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "1"
        return "\(short) (\(build))"
    }

    override func loadView() {
        let root = NSView(frame: NSRect(x: 0, y: 0, width: 470, height: 640))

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

        // 总开关
        enableSwitch.target = self
        enableSwitch.action = #selector(enableSwitchChanged)
        enableSwitch.toolTip = L10n.text(
            "关闭后点击 Dock 图标不再最小化",
            "When off, clicking a Dock icon won't minimize"
        )

        // 最小化检查延迟滑杆
        delaySlider.minValue = MinimizeSettings.minDelay
        delaySlider.maxValue = MinimizeSettings.maxDelay
        delaySlider.isContinuous = true
        delaySlider.target = self
        delaySlider.action = #selector(delayChanged)
        delaySlider.translatesAutoresizingMaskIntoConstraints = false
        delaySlider.widthAnchor.constraint(equalToConstant: 150).isActive = true

        delayValueLabel.font = .monospacedDigitSystemFont(ofSize: 12, weight: .regular)
        delayValueLabel.textColor = .secondaryLabelColor
        delayValueLabel.alignment = .right

        let delayRow = NSStackView(views: [delaySlider, delayValueLabel])
        delayRow.orientation = .horizontal
        delayRow.spacing = 8
        delayRow.alignment = .centerY

        let grid = NSGridView(views: [
            [makeTitleLabel("DockMin 已启用", "DockMin Enabled"), enableSwitch],
            [makeTitleLabel("最小化延迟", "Minimize Delay"), delayRow],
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

        // MARK: 排除名单
        exclusionTitleLabel.font = .systemFont(ofSize: 12, weight: .semibold)

        let column = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("app"))
        column.width = 380
        exclusionTable.addTableColumn(column)
        exclusionTable.headerView = nil
        exclusionTable.rowHeight = 20
        exclusionTable.allowsMultipleSelection = false
        exclusionTable.usesAlternatingRowBackgroundColors = true
        exclusionTable.dataSource = self
        exclusionTable.delegate = self

        exclusionScroll.documentView = exclusionTable
        exclusionScroll.hasVerticalScroller = true
        exclusionScroll.borderType = .bezelBorder
        exclusionScroll.translatesAutoresizingMaskIntoConstraints = false
        exclusionScroll.heightAnchor.constraint(equalToConstant: 96).isActive = true

        addAppButton.bezelStyle = .rounded
        addAppButton.controlSize = .small
        addAppButton.target = self
        addAppButton.menu = NSMenu()

        removeAppButton.title = L10n.text("移除选中", "Remove Selected")
        removeAppButton.bezelStyle = .rounded
        removeAppButton.controlSize = .small
        removeAppButton.target = self
        removeAppButton.action = #selector(removeExcludedApp)
        removeAppButton.isEnabled = false

        let exclusionButtons = NSStackView(views: [addAppButton, removeAppButton])
        exclusionButtons.orientation = .horizontal
        exclusionButtons.spacing = 8
        exclusionButtons.alignment = .centerY

        // MARK: 诊断
        diagnosticsButton.bezelStyle = .rounded
        diagnosticsButton.controlSize = .small
        diagnosticsButton.target = self
        diagnosticsButton.action = #selector(exportDiagnostics)

        updateButton.bezelStyle = .rounded
        updateButton.controlSize = .small
        updateButton.target = self
        updateButton.action = #selector(checkForUpdates)

        let diagnosticsRow = NSStackView(views: [diagnosticsButton, updateButton])
        diagnosticsRow.orientation = .horizontal
        diagnosticsRow.spacing = 8
        diagnosticsRow.alignment = .centerY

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
            makeSeparator(),
            exclusionTitleLabel,
            exclusionScroll,
            exclusionButtons,
            diagnosticsRow,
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

    override func viewDidAppear() {
        super.viewDidAppear()
        // 窗口可见期间轮询权限状态，授权后立即刷新显示（无需重启应用）
        trustRefreshTimer?.invalidate()
        let timer = Timer(timeInterval: 1.0, repeats: true) { [weak self] _ in
            self?.refreshAccessibilityStatus()
        }
        trustRefreshTimer = timer
        RunLoop.main.add(timer, forMode: .common)
    }

    override func viewDidDisappear() {
        super.viewDidDisappear()
        trustRefreshTimer?.invalidate()
        trustRefreshTimer = nil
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
        enableSwitch.state = MinimizeSettings.isEnabled ? .on : .off
        delaySlider.doubleValue = MinimizeSettings.delay
        delayValueLabel.stringValue = MinimizeSettings.delayText

        refreshAccessibilityStatus()
        if let index = AppLanguage.allCases.firstIndex(of: L10n.language) {
            languageControl.selectedSegment = index
        }
        if let index = AppAppearance.allCases.firstIndex(of: AppAppearance.current) {
            appearanceControl.selectedSegment = index
        }

        refreshExclusionList()
    }

    // MARK: - 排除名单

    /// 刷新辅助功能授权状态显示
    private func refreshAccessibilityStatus() {
        let granted = AXIsProcessTrusted()
        accessibilityLabel.stringValue = granted
            ? L10n.text("已授权", "Granted")
            : L10n.text("未授权", "Not granted")
        accessibilityLabel.textColor = granted ? .systemGreen : .systemOrange
    }

    private func refreshExclusionList() {
        excludedIDs = ExclusionList.bundleIDs
        exclusionTable.reloadData()
        removeAppButton.isEnabled = exclusionTable.selectedRow >= 0
        rebuildAddMenu()
    }

    /// 「添加应用」下拉菜单：列出尚未排除的已安装应用
    private func rebuildAddMenu() {
        let menu = NSMenu()

        let titleItem = NSMenuItem(title: L10n.text("添加应用…", "Add App…"), action: nil, keyEquivalent: "")
        menu.addItem(titleItem)

        let candidates = InstalledApps.all().filter { !excludedIDs.contains($0.bundleID) }
        if candidates.isEmpty {
            let empty = NSMenuItem(title: L10n.text("没有可添加的应用", "No apps to add"), action: nil, keyEquivalent: "")
            empty.isEnabled = false
            menu.addItem(empty)
        } else {
            for app in candidates {
                let item = NSMenuItem(title: app.name, action: #selector(addExcludedApp(_:)), keyEquivalent: "")
                item.target = self
                item.representedObject = app.bundleID
                menu.addItem(item)
            }
        }

        addAppButton.menu = menu
    }

    @objc private func addExcludedApp(_ sender: NSMenuItem) {
        guard let bundleID = sender.representedObject as? String else { return }
        ExclusionList.add(bundleID)
        refreshExclusionList()
    }

    @objc private func removeExcludedApp() {
        let row = exclusionTable.selectedRow
        guard row >= 0, row < excludedIDs.count else { return }
        ExclusionList.remove(excludedIDs[row])
        refreshExclusionList()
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
        exclusionTitleLabel.stringValue = L10n.text(
            "排除名单（以下应用点击图标不最小化）",
            "Excluded Apps (clicking their icon won't minimize)"
        )
        removeAppButton.title = L10n.text("移除选中", "Remove Selected")
        diagnosticsButton.title = L10n.text("导出诊断日志", "Export Diagnostics")
        updateButton.title = L10n.text("检查更新", "Check for Updates")
        rebuildAddMenu()
        exclusionTable.reloadData()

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

    @objc private func enableSwitchChanged() {
        MinimizeSettings.isEnabled = enableSwitch.state == .on
        Log.write(MinimizeSettings.isEnabled ? "总开关已启用" : "总开关已停用（不再最小化）")
    }

    @objc private func delayChanged() {
        MinimizeSettings.delay = delaySlider.doubleValue
        delayValueLabel.stringValue = MinimizeSettings.delayText
        Log.write("最小化延迟已设为 \(MinimizeSettings.delayText)")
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

    // MARK: - 诊断

    @objc private func exportDiagnostics() {
        do {
            let url = try Diagnostics.exportToDesktop()
            Log.write("已导出诊断日志：\(url.path)")
            showInfo(L10n.text("诊断日志已导出到桌面：", "Diagnostics exported to Desktop: ") + url.lastPathComponent)
        } catch {
            Log.write("导出诊断日志失败：\(error.localizedDescription)")
            showInfo(L10n.text("导出失败：", "Export failed: ") + error.localizedDescription)
        }
    }

    @objc private func checkForUpdates() {
        // 占位：暂不联网，仅显示当前版本
        let message = L10n.text("当前版本 ", "Current version ") + Diagnostics.versionText
            + L10n.text("\n检查更新功能暂未启用（不联网）。", "\nUpdate check is not available yet (offline).")
        showInfo(message)
    }

    private func showInfo(_ message: String) {
        let alert = NSAlert()
        alert.messageText = "DockMin"
        alert.informativeText = message
        alert.addButton(withTitle: L10n.text("好", "OK"))
        alert.runModal()
    }
}

// MARK: - 排除名单表格

extension SettingsViewController: NSTableViewDataSource, NSTableViewDelegate {
    func numberOfRows(in tableView: NSTableView) -> Int {
        excludedIDs.count
    }

    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        guard row < excludedIDs.count else { return nil }
        let identifier = NSUserInterfaceItemIdentifier("cell")

        var cell = tableView.makeView(withIdentifier: identifier, owner: self) as? NSTableCellView
        if cell == nil {
            let container = NSTableCellView()
            container.identifier = identifier

            let text = NSTextField(labelWithString: "")
            text.font = .systemFont(ofSize: 12)
            text.lineBreakMode = .byTruncatingTail
            text.translatesAutoresizingMaskIntoConstraints = false
            container.addSubview(text)
            container.textField = text

            NSLayoutConstraint.activate([
                text.leadingAnchor.constraint(equalTo: container.leadingAnchor, constant: 4),
                text.trailingAnchor.constraint(equalTo: container.trailingAnchor, constant: -4),
                text.centerYAnchor.constraint(equalTo: container.centerYAnchor)
            ])
            cell = container
        }

        let bundleID = excludedIDs[row]
        let name = InstalledApps.name(for: bundleID)
        let text = name == bundleID ? bundleID : "\(name)  (\(bundleID))"
        cell?.textField?.stringValue = text
        cell?.toolTip = bundleID
        return cell
    }

    func tableViewSelectionDidChange(_ notification: Notification) {
        removeAppButton.isEnabled = exclusionTable.selectedRow >= 0
    }
}

