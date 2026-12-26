import Foundation

/// 最小化行为设置：总开关与检查延迟（持久化到 UserDefaults）
enum MinimizeSettings {
    private static let enabledKey = "minimizeEnabled"
    private static let delayKey = "minimizeDelay"

    static let minDelay: Double = 0.1
    static let maxDelay: Double = 0.5
    static let defaultDelay: Double = 0.25

    /// 总开关：关闭后点击 Dock 不再最小化
    static var isEnabled: Bool {
        get {
            // 未写入过时默认开启
            if UserDefaults.standard.object(forKey: enabledKey) == nil { return true }
            return UserDefaults.standard.bool(forKey: enabledKey)
        }
        set { UserDefaults.standard.set(newValue, forKey: enabledKey) }
    }

    /// 检查延迟（秒），限制在 0.1–0.5 之间，默认 0.25
    static var delay: Double {
        get {
            let value = UserDefaults.standard.double(forKey: delayKey)
            guard value > 0 else { return defaultDelay }
            return min(max(value, minDelay), maxDelay)
        }
        set { UserDefaults.standard.set(min(max(newValue, minDelay), maxDelay), forKey: delayKey) }
    }

    static var delayText: String {
        String(format: "%.2f s", delay)
    }
}
