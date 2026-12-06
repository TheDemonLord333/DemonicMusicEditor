//
//  AudioDocument.swift
//  DemonicMusicEditor
//

import Foundation

/// Eine importierte, geprüfte Audiodatei (Kopie in der App-Sandbox).
nonisolated struct AudioDocument: Equatable, Sendable {
    /// Lokale Kopie im temporären Sandbox-Verzeichnis.
    let url: URL
    /// Ursprünglicher Dateiname inkl. Endung.
    let fileName: String
    let duration: TimeInterval
    let sampleRate: Double
    let channelCount: Int
    let frameCount: Int64
    /// Kurzbezeichnung des Formats, z. B. „MP3“.
    let formatName: String

    var baseName: String {
        (fileName as NSString).deletingPathExtension
    }
}
