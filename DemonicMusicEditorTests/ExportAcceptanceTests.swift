//
//  ExportAcceptanceTests.swift
//  DemonicMusicEditorTests
//
//  Abnahme: 10-s-Testton (440 Hz, WAV) exportieren und Dauer/Grundfrequenz messen.
//  Toleranz: ±2 % für Dauer und Frequenz (siehe TestAudio).
//

import AVFoundation
import Foundation
import Testing
@testable import DemonicMusicEditor

struct AcceptanceCase: Sendable, CustomTestStringConvertible {
    let tempo: Double
    let semitones: Double
    let expectedDuration: Double
    let expectedFrequency: Double

    var testDescription: String {
        "\(Int(tempo)) % / \(Int(semitones)) HT → \(expectedDuration) s / \(Int(expectedFrequency)) Hz"
    }
}

@Suite("Export-Abnahme (WAV, 10 s, 440 Hz)")
struct ExportAcceptanceTests {
    static let cases: [AcceptanceCase] = [
        AcceptanceCase(tempo: 25, semitones: 0, expectedDuration: 40, expectedFrequency: 440),
        AcceptanceCase(tempo: 50, semitones: 0, expectedDuration: 20, expectedFrequency: 440),
        AcceptanceCase(tempo: 100, semitones: 0, expectedDuration: 10, expectedFrequency: 440),
        AcceptanceCase(tempo: 100, semitones: 12, expectedDuration: 10, expectedFrequency: 880),
        AcceptanceCase(tempo: 200, semitones: 12, expectedDuration: 5, expectedFrequency: 880),
        AcceptanceCase(tempo: 400, semitones: 0, expectedDuration: 2.5, expectedFrequency: 440),
    ]

    @Test(arguments: cases)
    func exportedWavHasExpectedDurationAndPitch(_ testCase: AcceptanceCase) throws {
        let directory = try TestAudio.makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let tone = try TestAudio.writeSine(to: directory.appendingPathComponent("testton_440hz_10s.wav"))
        let originalData = try Data(contentsOf: tone)

        let request = ExportRequest(sourceURL: tone,
                                    settings: EditSettings(tempoPercent: testCase.tempo, semitones: testCase.semitones),
                                    format: .wav,
                                    fileName: "abnahme")
        let output = try OfflineExporter.export(request, outputRoot: directory.appendingPathComponent("out"))

        #expect(output.pathExtension == "wav")
        let measurement = try TestAudio.measure(output)
        print(String(format: "[Abnahme] %@ → gemessen %.3f s / %.2f Hz (Stille vorne %.3f s, hinten %.3f s)",
                     testCase.testDescription, measurement.duration, measurement.frequency,
                     measurement.leadingSilence, measurement.trailingSilence))

        #expect(TestAudio.isWithin(measurement.duration, testCase.expectedDuration, relative: TestAudio.durationTolerance),
                "Dauer \(measurement.duration) s")
        #expect(TestAudio.isWithin(measurement.frequency, testCase.expectedFrequency, relative: TestAudio.frequencyTolerance),
                "Frequenz \(measurement.frequency) Hz")
        // Keine unnötige Stille am Anfang/Ende, Ende vollständig enthalten.
        #expect(measurement.leadingSilence < 0.1)
        #expect(measurement.trailingSilence < 0.1)
        // Quelldatei unverändert.
        #expect(try Data(contentsOf: tone) == originalData)
    }
}
