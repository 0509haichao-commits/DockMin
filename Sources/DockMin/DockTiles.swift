import AppKit
import ApplicationServices

struct DockTile {
    let rect: CGRect
    let title: String
}

/// 通过辅助功能接口读取 Dock 上每个应用图标的真实屏幕位置（Quartz 全局坐标）
enum DockTiles {
    static func all() -> [DockTile] {
        guard let dockApp = NSRunningApplication
            .runningApplications(withBundleIdentifier: "com.apple.dock").first else {
            return []
        }

        let dockElement = AXUIElementCreateApplication(dockApp.processIdentifier)
        var titles: [DockTile] = []
        walk(dockElement, depth: 0, into: &titles)
        return titles
    }

    private static func walk(_ element: AXUIElement, depth: Int, into result: inout [DockTile]) {
        guard depth <= 3 else { return }

        var rawSubrole: CFTypeRef?
        if AXUIElementCopyAttributeValue(element, kAXSubroleAttribute as CFString, &rawSubrole) == .success,
           let subrole = rawSubrole as? String,
           subrole == "AXApplicationDockItem" {
            if let rect = frame(of: element) {
                var rawTitle: CFTypeRef?
                AXUIElementCopyAttributeValue(element, kAXTitleAttribute as CFString, &rawTitle)
                result.append(DockTile(rect: rect, title: (rawTitle as? String) ?? ""))
            }
            return
        }

        var rawChildren: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, kAXChildrenAttribute as CFString, &rawChildren) == .success,
              let children = rawChildren as? [AXUIElement] else {
            return
        }
        for child in children {
            walk(child, depth: depth + 1, into: &result)
        }
    }

    private static func frame(of element: AXUIElement) -> CGRect? {
        var rawPosition: CFTypeRef?
        var rawSize: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, kAXPositionAttribute as CFString, &rawPosition) == .success,
              AXUIElementCopyAttributeValue(element, kAXSizeAttribute as CFString, &rawSize) == .success,
              let positionValue = rawPosition, CFGetTypeID(positionValue) == AXValueGetTypeID(),
              let sizeValue = rawSize, CFGetTypeID(sizeValue) == AXValueGetTypeID() else {
            return nil
        }

        var point = CGPoint.zero
        var size = CGSize.zero
        guard AXValueGetValue(positionValue as! AXValue, .cgPoint, &point),
              AXValueGetValue(sizeValue as! AXValue, .cgSize, &size) else {
            return nil
        }
        return CGRect(origin: point, size: size)
    }
}
