import Foundation

enum Log {
    private static let path = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent("Library/Logs/DockMin.log").path

    /// 日志文件路径（供诊断导出使用）
    static var filePath: String { path }

    /// 读取日志内容，过长时只保留末尾部分
    static func read(maxCharacters: Int = 200_000) -> String {
        guard let content = try? String(contentsOfFile: path, encoding: .utf8) else {
            return "（暂无日志）"
        }
        guard content.count > maxCharacters else { return content }
        return "（日志过长，仅保留末尾部分）\n" + String(content.suffix(maxCharacters))
    }

    static func write(_ message: String) {
        let line = "[\(Date())] \(message)\n"
        if let handle = FileHandle(forWritingAtPath: path) {
            handle.seekToEndOfFile()
            handle.write(Data(line.utf8))
            handle.closeFile()
        } else {
            try? Data(line.utf8).write(to: URL(fileURLWithPath: path))
        }
    }
}
