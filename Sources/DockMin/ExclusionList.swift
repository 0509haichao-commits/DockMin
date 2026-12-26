import Foundation

/// 排除名单：按 Bundle ID 记录「不参与最小化」的应用
enum ExclusionList {
    private static let key = "excludedBundleIDs"

    /// 名单变化通知（设置窗口、监听逻辑都可订阅）
    static let didChangeNotification = Notification.Name("DockMinExclusionListDidChange")

    /// 当前名单（保持添加顺序）
    static var bundleIDs: [String] {
        get { UserDefaults.standard.stringArray(forKey: key) ?? [] }
        set {
            UserDefaults.standard.set(newValue, forKey: key)
            NotificationCenter.default.post(name: didChangeNotification, object: nil)
        }
    }

    static func contains(_ bundleID: String?) -> Bool {
        guard let bundleID, !bundleID.isEmpty else { return false }
        return bundleIDs.contains(bundleID)
    }

    static func add(_ bundleID: String) {
        guard !bundleID.isEmpty, !bundleIDs.contains(bundleID) else { return }
        bundleIDs.append(bundleID)
        Log.write("排除名单新增：\(bundleID)")
    }

    static func remove(_ bundleID: String) {
        bundleIDs.removeAll { $0 == bundleID }
        Log.write("排除名单移除：\(bundleID)")
    }
}
