import OSLog

/// Central loggers. Use `privacy: .private` (the default for interpolated values) for
/// anything that could identify a user or contain a signed URL, so release logs redact it.
enum AppLog {
    private static let subsystem = Bundle.main.bundleIdentifier ?? "com.dangduyduong.fortegra"

    static let app = Logger(subsystem: subsystem, category: "App")
    static let network = Logger(subsystem: subsystem, category: "Network")
    static let audio = Logger(subsystem: subsystem, category: "Audio")
    static let firebase = Logger(subsystem: subsystem, category: "Firebase")
}
