import Foundation

enum AppLanguage: String, CaseIterable, Identifiable {
    case chinese = "zh"
    case english = "en"

    var id: String { rawValue }
    var displayName: String { self == .chinese ? "中文" : "English" }
}

enum L10n {
    private static let key = "appLanguage"
    static let didChangeNotification = Notification.Name("DockMinLanguageDidChange")

    static var language: AppLanguage {
        get {
            if let raw = UserDefaults.standard.string(forKey: key),
               let lang = AppLanguage(rawValue: raw) {
                return lang
            }
            let preferred = Locale.preferredLanguages.first ?? "en"
            return preferred.hasPrefix("zh") ? .chinese : .english
        }
        set {
            UserDefaults.standard.set(newValue.rawValue, forKey: key)
            NotificationCenter.default.post(name: didChangeNotification, object: nil)
        }
    }

    /// 按当前语言返回对应文案
    static func text(_ chinese: String, _ english: String) -> String {
        language == .chinese ? chinese : english
    }
}
