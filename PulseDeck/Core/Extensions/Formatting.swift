import Foundation

extension TimeInterval {
    /// `3:07` style clock text. Invalid or negative values render as `0:00`.
    var clockText: String {
        guard isFinite, self > 0 else { return "0:00" }
        let total = Int(self.rounded(.down))
        return String(format: "%d:%02d", total / 60, total % 60)
    }
}

extension Optional where Wrapped == Double {
    /// `126.0` for a known BPM, `—` when the catalog has none.
    var bpmText: String {
        guard let value = self, value > 0 else { return "—" }
        return String(format: "%.1f", value)
    }
}

extension Double {
    /// Signed percent with one decimal, e.g. `+2.4%`.
    var signedPercentText: String {
        String(format: "%@%.1f%%", self >= 0 ? "+" : "−", abs(self))
    }
}

extension Int64 {
    var byteCountText: String {
        ByteCountFormatter.string(fromByteCount: self, countStyle: .file)
    }
}

extension Error {
    /// A safe, human-readable message. Raw system errors are never shown, since their
    /// descriptions can include URLs, signed tokens or internal paths.
    var userMessage: String {
        if let local = self as? LocalizedError, let description = local.errorDescription {
            return description
        }
        return "Something went wrong. Please try again."
    }
}
