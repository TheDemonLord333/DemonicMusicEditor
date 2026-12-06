//
//  TestAudio.swift
//  DemonicMusicEditorTests
//
//  Hilfsfunktionen: Testton erzeugen, Dauer und Grundfrequenz messen.
//
//  Messverfahren Grundfrequenz: Autokorrelation (unnormiert) über ein Fenster von
//  0,5 s aus der Mitte der Datei, Suche im Bereich 50–2000 Hz, parabolische
//  Interpolation des Maximums. Für reine Sinustöne liegt die Genauigkeit deutlich unter 1 %.
//

import Accelerate
import AVFoundation
import Foundation
@testable import DemonicMusicEditor

final class BundleToken {}

enum TestAudio {
    /// Dokumentierte Toleranzen der Abnahme.
    static let durationTolerance = 0.02   // ±2 % relativ
    static let frequencyTolerance = 0.02  // ±2 % relativ (≈ ±9 Hz bei 440 Hz, ±18 Hz bei 880 Hz)

    static func makeTemporaryDirectory() throws -> URL {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("DMETests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    static func wavSettings(_ rate: Double, _ channels: AVAudioChannelCount) -> [String: Any] {
        ExportFormat.wav.fileSettings(sampleRate: rate, channels: channels)
    }

    /// Schreibt einen Sinuston (Standard: 10 s, 440 Hz, 44,1 kHz, Mono, WAV 16 Bit).
    @discardableResult
    static func writeSine(to url: URL,
                          frequency: Double = 440,
                          duration: Double = 10,
                          sampleRate: Double = 44_100,
                          channels: AVAudioChannelCount = 1,
                          amplitude: Float = 0.5,
                          settings: [String: Any]? = nil) throws -> URL {
        let fileSettings = settings ?? wavSettings(sampleRate, channels)
        let file = try AVAudioFile(forWriting: url, settings: fileSettings,
                                   commonFormat: .pcmFormatFloat32, interleaved: false)
        let format = file.processingFormat
        let total = Int((duration * sampleRate).rounded())
        let block = 8192
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(block)) else {
            throw AudioEditorError.playbackFailed
        }
        var written = 0
        let omega = 2 * Double.pi * frequency / sampleRate
        while written < total {
            let count = min(block, total - written)
            for channel in 0..<Int(format.channelCount) {
                let data = buffer.floatChannelData![channel]
                for i in 0..<count {
                    data[i] = amplitude * Float(sin(omega * Double(written + i)))
                }
            }
            buffer.frameLength = AVAudioFrameCount(count)
            try file.write(from: buffer)
            written += count
        }
        return url
    }

    static func readChannel0(_ url: URL) throws -> (samples: [Float], sampleRate: Double) {
        let file = try AVAudioFile(forReading: url)
        let format = file.processingFormat
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 65_536) else {
            throw AudioEditorError.playbackFailed
        }
        var samples: [Float] = []
        samples.reserveCapacity(Int(file.length))
        while true {
            try file.read(into: buffer, frameCount: 65_536)
            if buffer.frameLength == 0 { break }
            samples.append(contentsOf: UnsafeBufferPointer(start: buffer.floatChannelData![0],
                                                           count: Int(buffer.frameLength)))
            if file.framePosition >= file.length { break }
        }
        return (samples, format.sampleRate)
    }

    static func duration(of url: URL) throws -> Double {
        let file = try AVAudioFile(forReading: url)
        return Double(file.length) / file.processingFormat.sampleRate
    }

    struct Measurement {
        let duration: Double
        let frequency: Double
        let leadingSilence: Double
        let trailingSilence: Double
    }

    static func measure(_ url: URL) throws -> Measurement {
        let (samples, rate) = try readChannel0(url)
        return Measurement(duration: try duration(of: url),
                           frequency: dominantFrequency(samples: samples, sampleRate: rate),
                           leadingSilence: Double(silentFrames(samples, fromStart: true)) / rate,
                           trailingSilence: Double(silentFrames(samples, fromStart: false)) / rate)
    }

    static func silentFrames(_ samples: [Float], fromStart: Bool, threshold: Float = 0.001) -> Int {
        let indices: [Int] = fromStart ? Array(samples.indices) : Array(samples.indices.reversed())
        return indices.firstIndex(where: { abs(samples[$0]) > threshold }) ?? samples.count
    }

    /// Grundfrequenz per Autokorrelation (siehe Kopfkommentar).
    static func dominantFrequency(samples: [Float], sampleRate: Double) -> Double {
        let windowLength = min(samples.count / 2, Int(sampleRate * 0.5))
        guard windowLength > 256 else { return 0 }
        let start = (samples.count - windowLength) / 2
        let window = Array(samples[start..<(start + windowLength)])
        let minLag = max(2, Int(sampleRate / 2000))
        let maxLag = min(windowLength / 2, Int(sampleRate / 50))
        var acf = [Float](repeating: 0, count: maxLag + 2)
        window.withUnsafeBufferPointer { pointer in
            guard let base = pointer.baseAddress else { return }
            for lag in 0...(maxLag + 1) {
                var value: Float = 0
                vDSP_dotpr(base, 1, base + lag, 1, &value, vDSP_Length(windowLength - lag))
                acf[lag] = value
            }
        }
        var lag = minLag
        while lag < maxLag && acf[lag] > 0 { lag += 1 }
        var best = lag
        for candidate in lag...maxLag where acf[candidate] > acf[best] { best = candidate }
        let y0 = Double(acf[best - 1]), y1 = Double(acf[best]), y2 = Double(acf[best + 1])
        let denominator = y0 - 2 * y1 + y2
        let delta = denominator != 0 ? 0.5 * (y0 - y2) / denominator : 0
        return sampleRate / (Double(best) + delta)
    }

    static func fixtureURL(_ name: String, ext: String) -> URL? {
        let bundle = Bundle(for: BundleToken.self)
        return bundle.url(forResource: name, withExtension: ext)
            ?? bundle.url(forResource: name, withExtension: ext, subdirectory: "Fixtures")
    }

    static func isWithin(_ value: Double, _ expected: Double, relative: Double) -> Bool {
        abs(value - expected) <= abs(expected) * relative
    }
}
