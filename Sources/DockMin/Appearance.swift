import AppKit

enum AppAppearance: String, CaseIterable, Identifiable {
    case system
    case light
    case dark

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .system: return L10n.text("跟随系统", "System")
        case .light: return L10n.text("浅色", "Light")
        case .dark: return L10n.text("深色", "Dark")
        }
    }

    var appearance: NSAppearance? {
        switch self {
        case .system: return nil
        case .light: return NSAppearance(named: .aqua)
        case .dark: return NSAppearance(named: .darkAqua)
        }
    }

    private static let storageKey = "appAppearance"

    static var current: AppAppearance {
        get {
            guard let raw = UserDefaults.standard.string(forKey: storageKey),
                  let value = AppAppearance(rawValue: raw) else {
                return .system
            }
            return value
        }
        set {
            UserDefaults.standard.set(newValue.rawValue, forKey: storageKey)
            apply()
        }
    }

    /// 把外观偏好应用到整个应用（菜单、窗口同时生效）
    static func apply() {
        NSApp.appearance = current.appearance
    }
}
