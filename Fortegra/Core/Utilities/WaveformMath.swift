import Foundation

enum WaveformMath {
    /// Downsamples (max per bucket) or stretches `values` to exactly `count` bars.
    static func resample(_ values: [Float], to count: Int) -> [Float] {
        guard count > 0 else { return [] }
        guard !values.isEmpty else { return Array(repeating: 0, count: count) }
        if values.count == count { return values }
        var output = [Float](repeating: 0, count: count)
        let ratio = Double(values.count) / Double(count)
        for index in 0..<count {
            let start = Int(Double(index) * ratio)
            let end = max(start + 1, min(values.count, Int(Double(index + 1) * ratio)))
            var peak: Float = 0
            for value in values[min(start, values.count - 1)..<end] where value > peak {
                peak = value
            }
            output[index] = peak
        }
        return output
    }

    /// Slice of a peaks array covering `length` seconds starting at `start` seconds.
    static func window(_ peaks: [Float], start: Double, length: Double, binsPerSecond: Double) -> [Float] {
        guard !peaks.isEmpty, length > 0 else { return [] }
        let first = max(0, min(peaks.count - 1, Int(start * binsPerSecond)))
        let last = max(first + 1, min(peaks.count, first + Int(length * binsPerSecond)))
        return Array(peaks[first..<last])
    }

    /// Deterministic, music-like placeholder peaks for onboarding illustrations and previews.
    static func demoPeaks(count: Int, seed: UInt64) -> [Float] {
        var state = seed &+ 0x9E37_79B9_7F4A_7C15
        func next() -> Double {
            state ^= state << 13
            state ^= state >> 7
            state ^= state << 17
            return Double(state % 10_000) / 10_000
        }
        return (0..<count).map { index in
            let phrase = 0.55 + 0.45 * sin(Double(index) / Double(max(count, 1)) * .pi * 3)
            let beat = index % 4 == 0 ? 1.0 : 0.72
            return Float(min(1, max(0.08, phrase * beat * (0.65 + 0.35 * next()))))
        }
    }
}
