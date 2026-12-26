import AppKit
import ApplicationServices
import CoreGraphics

final class DockMonitor {
    private var eventTap: CFMachPort?
    private var runLoopSource: CFRunLoopSource?
    private var launchObserver: NSObjectProtocol?
    private var pendingTimer: Timer?
    private var trustTimer: Timer?

    private var downLocation: CGPoint = .zero
    private var downTime: Date?
    private var frontmostAtDown: NSRunningApplication?
    private var visibleWindowsAtDown: Set<CGWindowID> = []
    private var didLaunch = false
    private var receivedAnyEvent = false

    // 快速连点防抖：记录最近一次真正执行最小化的时间与应用
    private var lastMinimizeAt: Date?
    private var lastMinimizedBundleID: String?

    func start() {
        Log.write("事件监听启动，辅助功能授权 = \(AXIsProcessTrusted())")

        // 已授权则直接创建；未授权先轮询，授权成功后自动创建，无需重启应用
        if AXIsProcessTrusted() {
            createEventTap()
        } else {
            Log.write("尚未获得辅助功能权限：开始轮询授权状态，授权后自动生效")
            startTrustPolling()
        }

        let probe = Timer(timeInterval: 1.5, repeats: false) { _ in
            Log.write("Dock 图标数 = \(DockTiles.all().count)")
        }
        RunLoop.main.add(probe, forMode: .common)

        launchObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didLaunchApplicationNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.didLaunch = true
        }
    }

    deinit {
        if let observer = launchObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(observer)
        }
    }

    /// 轮询辅助功能授权状态，供未授权启动的场景使用
    private func startTrustPolling() {
        guard trustTimer == nil else { return }
        let timer = Timer(timeInterval: 1.0, repeats: true) { [weak self] _ in
            guard let self else { return }
            guard AXIsProcessTrusted() else { return }
            self.stopTrustPolling()
            Log.write("检测到辅助功能已授权，正在自动创建事件监听")
            self.createEventTap()
        }
        trustTimer = timer
        RunLoop.main.add(timer, forMode: .common)
    }

    private func stopTrustPolling() {
        trustTimer?.invalidate()
        trustTimer = nil
    }

    /// 创建事件监听；已创建时直接复用，避免重复创建
    private func createEventTap() {
        guard eventTap == nil else { return }

        let mask: CGEventMask =
            (CGEventMask(1) << CGEventType.leftMouseDown.rawValue)
            | (CGEventMask(1) << CGEventType.leftMouseUp.rawValue)
            | (CGEventMask(1) << CGEventType.mouseMoved.rawValue)

        // 用 .defaultTap（主动型，仅透传不修改）：它只需要「辅助功能」权限，
        // 而 .listenOnly 需要「输入监控」权限，否则收不到任何事件。
        guard let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .defaultTap,
            eventsOfInterest: mask,
            callback: { (_, type, event, refcon) -> Unmanaged<CGEvent>? in
                if let refcon = refcon {
                    let monitor = Unmanaged<DockMonitor>.fromOpaque(refcon).takeUnretainedValue()
                    monitor.handle(type: type, event: event)
                }
                return Unmanaged.passUnretained(event)
            },
            userInfo: UnsafeMutableRawPointer(Unmanaged.passUnretained(self).toOpaque())
        ) else {
            Log.write("创建事件监听失败：请在「系统设置 → 隐私与安全性 → 辅助功能」中勾选 DockMin（勾选后无需重启，会自动生效）")
            startTrustPolling()
            return
        }

        eventTap = tap
        runLoopSource = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0)
        CFRunLoopAddSource(CFRunLoopGetCurrent(), runLoopSource, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)
        Log.write("事件监听创建成功")
    }

    private func handle(type: CGEventType, event: CGEvent) {
        // 系统超时/用户输入导致监听被禁用时，立即重新启用
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            Log.write("监听被系统禁用(\(type.rawValue))，正在重新启用")
            if let tap = eventTap {
                CGEvent.tapEnable(tap: tap, enable: true)
            }
            return
        }

        if !receivedAnyEvent {
            receivedAnyEvent = true
            Log.write("已收到首个鼠标事件，监听生效")
        }

        // 总开关关闭：不参与任何点击判定
        guard MinimizeSettings.isEnabled else { return }

        if type == .mouseMoved { return }

        switch type {
        case .leftMouseDown:
            let location = event.location
            // 只有靠近屏幕边缘的点击才可能是 Dock，避免每次点击都做重活
            guard DockMonitor.isNearScreenEdge(location) else {
                downTime = nil
                return
            }
            downLocation = location
            downTime = Date()
            frontmostAtDown = NSWorkspace.shared.frontmostApplication
            visibleWindowsAtDown = frontmostAtDown.map {
                DockMonitor.visibleWindowIDs(pid: $0.processIdentifier)
            } ?? []
            didLaunch = false

        case .leftMouseUp:
            guard downTime != nil else { return }
            downTime = nil
            guard DockMonitor.isNearScreenEdge(event.location) else { return }
            scheduleMinimizeCheck()

        default:
            break
        }
    }

    private func scheduleMinimizeCheck() {
        pendingTimer?.invalidate()
        let timer = Timer(timeInterval: MinimizeSettings.delay, repeats: false) { [weak self] _ in
            self?.performMinimizeCheck()
        }
        pendingTimer = timer
        RunLoop.main.add(timer, forMode: .common)
    }

    private func performMinimizeCheck() {
        guard let before = frontmostAtDown else { return }

        // 点击期间前台应用已退出：直接跳过（避免访问已失效的进程）
        guard !before.isTerminated else {
            Log.write("检查：点击期间前台应用已退出，跳过")
            frontmostAtDown = nil
            return
        }

        // 排除名单：前台应用被用户排除时，直接跳过最小化
        if ExclusionList.contains(before.bundleIdentifier) {
            Log.write("检查：\(before.localizedName ?? "?") 在排除名单中，跳过")
            return
        }

        // 全屏应用不拦截：全屏下点击 Dock 属于系统交互，不参与最小化
        if DockMonitor.isFullScreen(before) {
            Log.write("检查：\(before.localizedName ?? "?") 处于全屏，跳过")
            return
        }

        // 快速连点防抖：短时间内刚最小化过同一应用，忽略这次点击，避免窗口闪烁
        if let lastAt = lastMinimizeAt,
           lastMinimizedBundleID == before.bundleIdentifier,
           Date().timeIntervalSince(lastAt) < 0.6 {
            Log.write("检查：\(before.localizedName ?? "?") 刚被最小化，忽略连点")
            return
        }

        // 点击期间有新应用启动（点了未运行的应用），交给系统处理
        if didLaunch {
            Log.write("检查：有点击期间启动的应用，跳过")
            return
        }

        // 精确判定：点击位置是否落在某个 Dock 图标上，以及是哪个应用的图标
        let tiles = DockTiles.all()
        guard !tiles.isEmpty else {
            Log.write("检查：未能读取 Dock 图标位置，跳过")
            return
        }

        guard let tile = tiles.first(where: { $0.rect.insetBy(dx: -2, dy: -2).contains(downLocation) }) else {
            Log.write("检查：点击位置不在任何应用图标上，跳过")
            return
        }

        guard let after = NSWorkspace.shared.frontmostApplication,
              !after.isTerminated,
              after.bundleIdentifier == before.bundleIdentifier else {
            Log.write("检查：前台应用变化，跳过 (点击图标=\(tile.title))")
            return
        }

        // 点的是不是当前前台应用自己的图标
        let names = [
            after.localizedName,
            after.bundleURL?.deletingPathExtension().lastPathComponent,
            after.executableURL?.lastPathComponent
        ].compactMap { $0 }
        guard names.contains(tile.title) else {
            Log.write("检查：点击的是 \(tile.title)，非当前前台应用(\(after.localizedName ?? "?")），跳过")
            return
        }

        // 点击时该应用已无可见窗口 → 本次点击是「还原」，交给系统还原，不再最小化
        if visibleWindowsAtDown.isEmpty {
            Log.write("检查：该应用点击时无可见窗口（还原操作），跳过")
            return
        }

        // 防御：若已出现新窗口（刚被还原），同样跳过
        let nowWindows = DockMonitor.visibleWindowIDs(pid: after.processIdentifier)
        if !nowWindows.subtracting(visibleWindowsAtDown).isEmpty {
            Log.write("检查：检测到窗口被还原，跳过")
            return
        }

        Log.write("检查：点击当前应用图标 → 最小化 \(after.localizedName ?? "?")")
        lastMinimizeAt = Date()
        lastMinimizedBundleID = after.bundleIdentifier
        Minimizer.minimizeWindows(of: after)
    }

    /// 前台应用是否处于全屏（任一窗口 AXFullScreen = true）
    static func isFullScreen(_ app: NSRunningApplication) -> Bool {
        let axApp = AXUIElementCreateApplication(app.processIdentifier)
        var rawWindows: CFTypeRef?
        guard AXUIElementCopyAttributeValue(axApp, kAXWindowsAttribute as CFString, &rawWindows) == .success,
              let windows = rawWindows as? [AXUIElement] else {
            return false
        }
        for window in windows {
            var rawFull: CFTypeRef?
            if AXUIElementCopyAttributeValue(window, "AXFullScreen" as CFString, &rawFull) == .success,
               let isFull = rawFull as? Bool, isFull {
                return true
            }
        }
        return false
    }

    /// Dock 进程当前在屏幕上的窗口矩形（Quartz 全局坐标）
    /// Dock 自动隐藏时，滑出后的 Dock 窗口同样会被列出，用于放宽点击命中范围
    static func dockWindowRects() -> [CGRect] {
        guard let dockApp = NSRunningApplication
            .runningApplications(withBundleIdentifier: "com.apple.dock").first,
              let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] else {
            return []
        }
        var rects: [CGRect] = []
        for window in list {
            guard let owner = (window[kCGWindowOwnerPID as String] as? NSNumber)?.int32Value,
                  owner == dockApp.processIdentifier,
                  let bounds = window[kCGWindowBounds as String] as? NSDictionary,
                  let rect = CGRect(dictionaryRepresentation: bounds) else { continue }
            rects.append(rect)
        }
        return rects
    }

    /// 点击是否可能落在 Dock 上：位于 Dock 窗口范围内，或靠近任一屏幕的底/左/右边缘
    /// （Dock 自动隐藏时，滑出后的窗口矩形能覆盖点击位置）
    static func isNearScreenEdge(_ point: CGPoint) -> Bool {
        if dockWindowRects().contains(where: { $0.insetBy(dx: -4, dy: -4).contains(point) }) {
            return true
        }

        let screens = NSScreen.screens
        guard !screens.isEmpty else { return false }
        let primaryHeight = screens.first(where: { $0.frame.origin == .zero })?.frame.height
            ?? screens[0].frame.maxY

        for screen in screens {
            let f = screen.frame
            let rect = CGRect(
                x: f.minX,
                y: primaryHeight - f.maxY,
                width: f.width,
                height: f.height
            )
            if rect.insetBy(dx: -4, dy: -4).contains(point) {
                let margin: CGFloat = 160
                if point.y >= rect.maxY - margin
                    || point.x <= rect.minX + margin
                    || point.x >= rect.maxX - margin {
                    return true
                }
            }
        }
        return false
    }

    /// 取指定进程当前在屏幕上可见的普通窗口 ID 集合（最小化的窗口不在其中）
    static func visibleWindowIDs(pid: pid_t) -> Set<CGWindowID> {
        guard let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] else {
            return []
        }
        var ids = Set<CGWindowID>()
        for window in list {
            guard let owner = (window[kCGWindowOwnerPID as String] as? NSNumber)?.int32Value,
                  owner == pid else { continue }
            let layer = (window[kCGWindowLayer as String] as? NSNumber)?.intValue ?? 0
            guard layer == 0 else { continue }
            if let number = (window[kCGWindowNumber as String] as? NSNumber)?.uint32Value {
                ids.insert(number)
            }
        }
        return ids
    }
}
