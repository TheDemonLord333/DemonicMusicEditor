//
//  WaveformGenerator.swift
//  DemonicMusicEditor
//
//  Berechnet die Wellenform blockweise (auch für lange Dateien) außerhalb des UI-Threads.
//

import Accelerate
import AVFoundation

nonisolated enum WaveformGenerator {
    static let defaultBinCount = 512
    static let blockSize: AVAudioFrameCount = 65_536

    /// Liefert normierte Spitzenwerte (0…1) für `binCount` gleich große Abschnitte.
    static func peaks(for url: URL,
                      binCount: Int = WaveformGenerator.defaultBinCount,
                      isCancelled: () -> Bool = { false }) throws -> [Float] {
        let file = try AVAudioFile(forReading: url)
        let total = file.length
        guard total > 0, binCount > 0 else { return [] }
        guard let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: blockSize) else {
            return []
        }

        var peaks = [Float](repeating: 0, count: binCount)
        let framesPerBin = Double(total) / Double(binCount)
        var position: Int64 = 0

        while position < total {
            if isCancelled() { throw CancellationError() }
            try file.read(into: buffer, frameCount: blockSize)
            let frames = Int(buffer.frameLength)
            guard frames > 0, let channels = buffer.floatChannelData else { break }
            let channelCount = Int(buffer.format.channelCount)

            var index = 0
            while index < frames {
                let globalFrame = position + Int64(index)
                let bin = min(binCount - 1, Int(Double(globalFrame) / framesPerBin))
                let binEnd: Int64 = bin == binCount - 1
                    ? Int64.max
                    : Int64((Double(bin + 1) * framesPerBin).rounded(.up))
                let count = max(1, Int(min(Int64(frames - index), binEnd - globalFrame)))
                for channel in 0..<channelCount {
                    var maximum: Float = 0
                    vDSP_maxmgv(channels[channel] + index, 1, &maximum, vDSP_Length(count))
                    if maximum > peaks[bin] { peaks[bin] = maximum }
                }
                index += count
            }
            position += Int64(frames)
        }

        let maxPeak = peaks.max() ?? 0
        if maxPeak > 0 {
            peaks = vDSP.multiply(1 / maxPeak, peaks)
        }
        return peaks
    }

    /// Fasst Spitzenwerte auf `count` Balken zusammen (für die Darstellung).
    static func resample(_ peaks: [Float], to count: Int) -> [Float] {
        guard count > 0, !peaks.isEmpty else { return [] }
        if peaks.count == count { return peaks }
        return (0..<count).map { i in
            let start = Int(Double(i) * Double(peaks.count) / Double(count))
            let end = max(start + 1, Int(Double(i + 1) * Double(peaks.count) / Double(count)))
            return peaks[min(start, peaks.count - 1)..<min(end, peaks.count)].max() ?? 0
        }
    }

    /// Umrechnung eines Tippens auf die Wellenform in einen Anteil 0…1.
    static func fraction(forX x: Double, width: Double) -> Double {
        guard width > 0, x.isFinite else { return 0 }
        return min(max(x / width, 0), 1)
    }
}
