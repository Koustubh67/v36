import AVFoundation
import Accelerate

/// Extracts an RMS energy envelope (20 bins per second) from an audio file. This is CPU
/// work, so callers run it off the main actor.
enum WaveformAnalyzer {
    static let binsPerSecond: Double = 20

    static func analyze(url: URL) throws -> [Float] {
        let file = try AVAudioFile(forReading: url)
        let format = file.processingFormat
        let framesPerBin = max(1, Int(format.sampleRate / binsPerSecond))
        let chunkFrames = AVAudioFrameCount(framesPerBin * 100)
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: chunkFrames) else { return [] }

        var bins: [Float] = []
        bins.reserveCapacity(Int(file.length) / framesPerBin + 1)
        let channels = Int(format.channelCount)

        while file.framePosition < file.length {
            if Task.isCancelled { throw CancellationError() }
            try file.read(into: buffer, frameCount: chunkFrames)
            let frames = Int(buffer.frameLength)
            guard frames > 0, let data = buffer.floatChannelData else { break }

            var start = 0
            while start < frames {
                let count = min(framesPerBin, frames - start)
                var energy: Float = 0
                for channel in 0..<channels {
                    var rms: Float = 0
                    vDSP_rmsqv(data[channel].advanced(by: start), 1, &rms, vDSP_Length(count))
                    energy = max(energy, rms)
                }
                bins.append(energy)
                start += count
            }
        }

        guard let peak = bins.max(), peak > 0 else { return bins }
        // Normalise and gently compress so quiet intros are still visible.
        return bins.map { sqrt($0 / peak) }
    }
}
