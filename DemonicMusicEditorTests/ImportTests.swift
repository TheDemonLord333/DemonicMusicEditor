//
//  ImportTests.swift
//  DemonicMusicEditorTests
//

import AVFoundation
import Foundation
import Testing
@testable import DemonicMusicEditor

@Suite("Import")
struct ImportTests {
    /// Formate, die auf iOS selbst geschrieben werden können.
    static let generatedExtensions = ["wav", "aiff", "m4a", "caf"]

    @Test(arguments: generatedExtensions)
    func importGeneratedFormat(_ ext: String) throws {
        let directory = try TestAudio.makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appendingPathComponent("ton.\(ext)")
        let settings: [String: Any]
        switch ext {
        case "aiff": settings = ExportFormat.aiff.fileSettings(sampleRate: 44_100, channels: 2)
        case "m4a": settings = ExportFormat.m4a.fileSettings(sampleRate: 44_100, channels: 2)
        default: settings = ExportFormat.wav.fileSettings(sampleRate: 44_100, channels: 2)
        }
        try TestAudio.writeSine(to: url, duration: 3, channels: 2, settings: settings)

        let document = try AudioImporter.importFile(from: url, importRoot: directory.appendingPathComponent("import"))
        #expect(document.fileName == "ton.\(ext)")
        #expect(document.formatName == AudioImporter.formatName(forExtension: ext))
        #expect(document.channelCount == 2)
        #expect(abs(document.duration - 3) < 0.1)
        #expect(document.url != url, "Import muss eine Sandbox-Kopie verwenden")
        #expect(FileManager.default.fileExists(atPath: document.url.path))

        let peaks = try WaveformGenerator.peaks(for: document.url, binCount: 100)
        #expect(peaks.count == 100)
        #expect(peaks.max() == 1)
    }

    @Test(arguments: ["mp3", "flac"])
    func importFixture(_ ext: String) throws {
        let fixture = try #require(TestAudio.fixtureURL("fixture_tone_440hz_2s", ext: ext),
                                   "Fixture .\(ext) fehlt im Test-Bundle")
        let directory = try TestAudio.makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }

        let document = try AudioImporter.importFile(from: fixture, importRoot: directory)
        #expect(document.formatName == ext.uppercased())
        #expect(abs(document.duration - 2) < 0.15)
        let (samples, rate) = try TestAudio.readChannel0(document.url)
        let frequency = TestAudio.dominantFrequency(samples: samples, sampleRate: rate)
        #expect(TestAudio.isWithin(frequency, 440, relative: 0.02))
    }

    @Test func corruptFileGivesUnderstandableError() throws {
        let directory = try TestAudio.makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appendingPathComponent("kaputt.mp3")
        var generator = SystemRandomNumberGenerator()
        let bytes = (0..<4096).map { _ in UInt8.random(in: 0...255, using: &generator) }
        try Data(bytes).write(to: url)

        #expect(throws: AudioEditorError.unreadable(fileName: "kaputt.mp3")) {
            _ = try AudioImporter.importFile(from: url, importRoot: directory.appendingPathComponent("import"))
        }
        // Keine Reste der fehlgeschlagenen Kopie.
        let leftovers = (try? FileManager.default.contentsOfDirectory(atPath: directory.appendingPathComponent("import").path)) ?? []
        #expect(leftovers.isEmpty)
        #expect(AudioEditorError.unreadable(fileName: "kaputt.mp3").errorDescription?.contains("beschädigt") == true)
    }

    @Test func unsupportedFileGivesUnderstandableError() throws {
        let directory = try TestAudio.makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appendingPathComponent("notiz.txt")
        try Data("Kein Audio".utf8).write(to: url)

        #expect(throws: AudioEditorError.unsupportedFormat(fileExtension: "txt")) {
            _ = try AudioImporter.importFile(from: url, importRoot: directory.appendingPathComponent("import"))
        }
    }

    @Test func truncatedWavIsRejectedOrReadable() throws {
        // Eine WAV-Datei, deren Daten fehlen, darf nicht abstürzen.
        let directory = try TestAudio.makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let full = try TestAudio.writeSine(to: directory.appendingPathComponent("voll.wav"), duration: 1)
        let data = try Data(contentsOf: full)
        let truncated = directory.appendingPathComponent("abgeschnitten.wav")
        try data.prefix(40).write(to: truncated)
        #expect(throws: AudioEditorError.self) {
            _ = try AudioImporter.importFile(from: truncated, importRoot: directory.appendingPathComponent("import"))
        }
    }
}
