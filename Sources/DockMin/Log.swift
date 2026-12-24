import Foundation

enum Log {
    private static let path = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent("Library/Logs/DockMin.log").path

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
