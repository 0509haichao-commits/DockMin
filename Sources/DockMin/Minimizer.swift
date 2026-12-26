import AppKit
import ApplicationServices

enum Minimizer {
    /// 把指定应用所有可见窗口最小化。
    static func minimizeWindows(of app: NSRunningApplication) {
        // 应用已退出：直接返回，避免访问失效进程
        guard !app.isTerminated else {
            Log.write("  应用已退出，跳过最小化")
            return
        }

        let axApp = AXUIElementCreateApplication(app.processIdentifier)

        var windows: [AXUIElement] = []

        var rawWindows: CFTypeRef?
        if AXUIElementCopyAttributeValue(axApp, kAXWindowsAttribute as CFString, &rawWindows) == .success,
           let list = rawWindows as? [AXUIElement] {
            windows = list
        } else {
            Log.write("  获取窗口列表失败或为空，改用焦点窗口")
        }

        // 应用在处理过程中可能退出，重新确认一次
        guard !app.isTerminated else {
            Log.write("  应用已退出，跳过最小化")
            return
        }

        // 兜底：窗口列表拿不到时，用焦点窗口
        if windows.isEmpty {
            var rawFocused: CFTypeRef?
            if AXUIElementCopyAttributeValue(axApp, kAXFocusedWindowAttribute as CFString, &rawFocused) == .success,
               let focused = rawFocused {
                windows = [focused as! AXUIElement]
            }
        }

        Log.write("  窗口数量 = \(windows.count)")
        var minimized = 0

        for window in windows {
            var rawMinimized: CFTypeRef?
            if AXUIElementCopyAttributeValue(window, kAXMinimizedAttribute as CFString, &rawMinimized) == .success,
               let isMinimized = rawMinimized as? Bool, isMinimized {
                continue
            }

            // 有 subrole 且不是标准窗口的（对话框等）跳过；读不到 subrole 时照常处理
            var rawSubrole: CFTypeRef?
            if AXUIElementCopyAttributeValue(window, kAXSubroleAttribute as CFString, &rawSubrole) == .success,
               let subrole = rawSubrole as? String,
               subrole != kAXStandardWindowSubrole as String {
                Log.write("  跳过非标准窗口 subrole=\(subrole)")
                continue
            }

            let err = AXUIElementSetAttributeValue(window, kAXMinimizedAttribute as CFString, kCFBooleanTrue)
            if err == .success {
                minimized += 1
            } else {
                Log.write("  最小化失败: AXError=\(err.rawValue)")
            }
        }
        Log.write("  已最小化窗口数 = \(minimized)")
    }
}
