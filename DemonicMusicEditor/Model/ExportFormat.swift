//
//  ExportFormat.swift
//  DemonicMusicEditor
//

import AVFoundation
import UniformTypeIdentifiers

/// Exportformate. MP3 wird bewusst nicht angeboten, da iOS keinen MP3-Encoder
/// mitbringt und kein getesteter Encoder integriert ist.
nonisolated enum ExportFormat: String, CaseIterable, Identifiable, Sendable {
    case wav
    case m4a
    case aiff

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .wav: "WAV (PCM)"
        case .m4a: "M4A (AAC)"
        case .aiff: "AIFF (PCM)"
        }
    }

    var fileExtension: String {
        switch self {
        case .wav: "wav"
        case .m4a: "m4a"
        case .aiff: "aiff"
        }
    }

    var contentType: UTType {
        switch self {
        case .wav: .wav
        case .m4a: .mpeg4Audio
        case .aiff: .aiff
        }
    }

    /// AAC unterstützt maximal 48 kHz; PCM behält die Quellrate.
    func outputSampleRate(forSourceRate rate: Double) -> Double {
        switch self {
        case .m4a: min(rate, 48_000)
        case .wav, .aiff: rate
        }
    }

    /// Dateieinstellungen für `AVAudioFile(forWriting:settings:...)`.
    func fileSettings(sampleRate: Double, channels: AVAudioChannelCount) -> [String: Any] {
        switch self {
        case .wav:
            return [
                AVFormatIDKey: kAudioFormatLinearPCM,
                AVSampleRateKey: sampleRate,
                AVNumberOfChannelsKey: channels,
                AVLinearPCMBitDepthKey: 16,
                AVLinearPCMIsFloatKey: false,
                AVLinearPCMIsBigEndianKey: false,
                AVLinearPCMIsNonInterleaved: false,
            ]
        case .aiff:
            return [
                AVFormatIDKey: kAudioFormatLinearPCM,
                AVSampleRateKey: sampleRate,
                AVNumberOfChannelsKey: channels,
                AVLinearPCMBitDepthKey: 16,
                AVLinearPCMIsFloatKey: false,
                AVLinearPCMIsBigEndianKey: true,
                AVLinearPCMIsNonInterleaved: false,
            ]
        case .m4a:
            return [
                AVFormatIDKey: kAudioFormatMPEG4AAC,
                AVSampleRateKey: sampleRate,
                AVNumberOfChannelsKey: channels,
                AVEncoderAudioQualityKey: AVAudioQuality.high.rawValue,
            ]
        }
    }

    /// Bereinigt einen vom Benutzer eingegebenen Dateinamen und hängt die
    /// korrekte Endung an. Gibt `nil` zurück, wenn kein gültiger Name übrig bleibt.
    func sanitizedFileName(_ input: String) -> String? {
        var name = input.trimmingCharacters(in: .whitespacesAndNewlines)
        // Bereits vorhandene Audio-Endungen entfernen, damit keine doppelte Endung entsteht.
        let knownExtensions = Set(ExportFormat.allCases.map(\.fileExtension) + ["aif", "wave", "mp3", "aac", "flac", "caf"])
        let ext = (name as NSString).pathExtension.lowercased()
        if knownExtensions.contains(ext) {
            name = (name as NSString).deletingPathExtension
        }
        let forbidden = CharacterSet(charactersIn: "/\\:?%*|\"<>\0").union(.controlCharacters).union(.newlines)
        name = name.components(separatedBy: forbidden).joined(separator: "-")
        name = name.trimmingCharacters(in: CharacterSet(charactersIn: " ."))
        if name.count > 120 { name = String(name.prefix(120)) }
        guard !name.isEmpty else { return nil }
        return "\(name).\(fileExtension)"
    }
}
