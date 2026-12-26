import AppKit

/// 已安装应用条目
struct InstalledApp {
    let name: String
    let bundleID: String
}

/// 扫描常用应用目录，列出已安装的 .app（用于排除名单选择）
enum InstalledApps {
    private static var cache: [InstalledApp]?

    /// 系统目录 + 用户目录中的应用
    static func all() -> [InstalledApp] {
        if let cache { return cache }

        let home = FileManager.default.homeDirectoryForCurrentUser.path
        let directories = [
            "/Applications",
            "/Applications/Utilities",
            "/System/Applications",
            "/System/Applications/Utilities",
            "\(home)/Applications"
        ]

        var result: [InstalledApp] = []
        var seen = Set<String>()
        let fm = FileManager.default

        for directory in directories {
            guard let names = try? fm.contentsOfDirectory(atPath: directory) else { continue }
            for name in names where name.hasSuffix(".app") {
                let path = "\(directory)/\(name)"
                guard let bundle = Bundle(path: path),
                      let bundleID = bundle.bundleIdentifier,
                      !seen.contains(bundleID) else { continue }
                seen.insert(bundleID)
                let display = bundle.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String
                    ?? bundle.object(forInfoDictionaryKey: "CFBundleName") as? String
                    ?? String(name.dropLast(4))
                result.append(InstalledApp(name: display, bundleID: bundleID))
            }
        }

        result.sort { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        cache = result
        return result
    }

    /// 按 Bundle ID 反查显示名称，找不到时返回 Bundle ID 本身
    static func name(for bundleID: String) -> String {
        all().first { $0.bundleID == bundleID }?.name ?? bundleID
    }
}
