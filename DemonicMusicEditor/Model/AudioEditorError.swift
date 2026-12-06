//
//  AudioEditorError.swift
//  DemonicMusicEditor
//

import Foundation

/// Alle Fehler der App mit deutschen, verständlichen Meldungen.
nonisolated enum AudioEditorError: LocalizedError, Equatable, Sendable {
    case accessDenied
    case copyFailed
    case unsupportedFormat(fileExtension: String)
    case unreadable(fileName: String)
    case emptyFile
    case tooManyChannels(Int)
    case playbackFailed
    case noFileLoaded
    case invalidFileName
    case exportFailed(reason: String)
    case exportCancelled

    var errorDescription: String? {
        switch self {
        case .accessDenied:
            "Auf die ausgewählte Datei kann nicht zugegriffen werden. Bitte prüfe die Berechtigungen oder lade die Datei zuerst aus iCloud Drive herunter."
        case .copyFailed:
            "Die Datei konnte nicht in die App übernommen werden. Ist sie vollständig heruntergeladen und genug Speicherplatz frei?"
        case .unsupportedFormat(let ext):
            if ext.isEmpty {
                "Dieses Dateiformat wird nicht unterstützt. Unterstützt werden MP3, M4A/AAC, WAV, AIFF und – sofern dekodierbar – FLAC."
            } else {
                "Das Format „.\(ext)“ wird nicht unterstützt. Unterstützt werden MP3, M4A/AAC, WAV, AIFF und – sofern dekodierbar – FLAC."
            }
        case .unreadable(let name):
            "„\(name)“ lässt sich nicht dekodieren. Die Datei ist möglicherweise beschädigt oder verwendet einen nicht unterstützten Codec."
        case .emptyFile:
            "Die Datei enthält keine Audiodaten."
        case .tooManyChannels(let count):
            "Die Datei hat \(count) Kanäle. Unterstützt werden Mono- und Stereo-Dateien."
        case .playbackFailed:
            "Die Wiedergabe konnte nicht gestartet werden."
        case .noFileLoaded:
            "Es ist keine Audiodatei geöffnet."
        case .invalidFileName:
            "Bitte gib einen gültigen Dateinamen ein."
        case .exportFailed(let reason):
            "Der Export ist fehlgeschlagen: \(reason)"
        case .exportCancelled:
            "Der Export wurde abgebrochen."
        }
    }

    /// Wandelt beliebige Fehler in eine deutsche Meldung um.
    static func message(for error: Error) -> String {
        if let error = error as? AudioEditorError {
            return error.errorDescription ?? "Unbekannter Fehler."
        }
        if error is CancellationError {
            return AudioEditorError.exportCancelled.errorDescription ?? ""
        }
        return "Unerwarteter Fehler: \(error.localizedDescription)"
    }
}
