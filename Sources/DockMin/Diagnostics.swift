import AppKit
import ApplicationServices

/// 诊断信息导出（供用户反馈问题使用）与更新信息占位
enum Diagnostics {
    static var versionText: String {
        let short = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0"
        let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "1"
        return "\(short) (\(build))"
    }

    /// 把日志与运行环境信息导出到桌面，返回生成的文件路径
    static func exportToDesktop() throws -> URL {
        let desktop = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Desktop", isDirectory: true)

        let formatter = DateFormatter()
        formatter.dateFormat = "yyyyMMdd-HHmmss"
        let stamp = formatter.string(from: Date())
        let destination = desktop.appendingPathComponent("DockMin-诊断-\(stamp).txt")

        var report = ""
        report += "DockMin 诊断报告\n"
        report += "生成时间：\(Date())\n\n"

        report += "== 环境 ==\n"
        report += "macOS：\(ProcessInfo.processInfo.operatingSystemVersionString)\n"
        report += "机型：\(hardwareModel())\n"
        report += "App 版本：\(versionText)\n"
        report += "辅助功能权限：\(AXIsProcessTrusted() ? "已授权" : "未授权")\n"
        report += "总开关：\(MinimizeSettings.isEnabled ? "已启用" : "已停用")\n"
        report += "最小化延迟：\(MinimizeSettings.delayText)\n"
        let excluded = ExclusionList.bundleIDs
        report += "排除名单：\(excluded.isEmpty ? "（空）" : excluded.joined(separator: ", "))\n"
        report += "日志文件：\(Log.filePath)\n\n"

        report += "== 日志内容 ==\n"
        report += Log.read()

        try report.write(to: destination, atomically: true, encoding: .utf8)
        return destination
    }

    /// 读取机型标识（如 Mac14,2）
    private static func hardwareModel() -> String {
        var size = 0
        guard sysctlbyname("hw.model", nil, &size, nil, 0) == 0, size > 0 else { return "未知" }
        var buffer = [CChar](repeating: 0, count: size)
        guard sysctlbyname("hw.model", &buffer, &size, nil, 0) == 0 else { return "未知" }
        return String(cString: buffer)
    }
}
