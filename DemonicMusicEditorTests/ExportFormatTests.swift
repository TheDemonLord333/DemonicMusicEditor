//
//  ExportFormatTests.swift
//  DemonicMusicEditorTests
//
//  WAV-, M4A- und AIFF-Exporte lassen sich wieder öffnen; abgebrochene Exporte
//  hinterlassen keine Dateien.
//

import AVFoundation
import Foundation
import Testing
@testable import DemonicMusicEditor

@Suite("Exportformate und Abbruch")
struct ExportFormatTests {
    @Test(arguments: ExportFormat.allCases)
    func exportCanBeReopened(_ format: ExportFormat) throws {
        let directory = try TestAudio.makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let tone = try TestAudio.writeSine(to: directory.appendingPathComponent("ton.wav"), channels: 2)
        let settings = EditSettings(tempoPercent: 150, semitones: 3)

        let output = try OfflineExporter.export(
            ExportRequest(sourceURL: tone, settings: settings, format: format, fileName: "Mein Export"),
            outputRoot: directory.appendingPathComponent("out"))

        #expect(output.lastPathComponent == "Mein Export.\(format.fileExtension)")
        // Wieder öffnen – mit AVAudioFile und mit dem App-Import.
        let reopened = try AVAudioFile(forReading: output)
        #expect(reopened.processingFormat.channelCount == 2)
        let document = try AudioImporter.validate(fileAt: output, displayName: output.lastPathComponent)

        let measurement = try TestAudio.measure(output)
        let expectedDuration = 10 / 1.5
        let expectedFrequency = 440 * pow(2, 3.0 / 12)
        print(String(format: "[Format %@] %.3f s / %.2f Hz", format.displayName, measurement.duration, measurement.frequency))
        // AAC: zusätzliche Toleranz für Encoder-Priming (±3 %).
        let tolerance = format == .m4a ? 0.03 : TestAudio.durationTolerance
        #expect(TestAudio.isWithin(document.duration, expectedDuration, relative: tolerance))
        #expect(TestAudio.isWithin(measurement.frequency, expectedFrequency, relative: TestAudio.frequencyTolerance))
    }

    @Test(arguments: [0.3, 0.9])
    func cancelledExportLeavesNoFile(cancelAt threshold: Double) throws {
        let directory = try TestAudio.makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let tone = try TestAudio.writeSine(to: directory.appendingPathComponent("ton.wav"))
        let outputRoot = directory.appendingPathComponent("out")

        var lastProgress = 0.0
        var thrownError: Error?
        do {
            _ = try OfflineExporter.export(
                ExportRequest(sourceURL: tone, settings: EditSettings(tempoPercent: 25), format: .m4a, fileName: "abbruch"),
                outputRoot: outputRoot,
                progress: { lastProgress = $0 },
                isCancelled: { lastProgress >= threshold })
        } catch {
            thrownError = error
        }
        #expect(thrownError as? AudioEditorError == .exportCancelled)
        #expect(lastProgress >= threshold)
        let leftovers = (try? FileManager.default.contentsOfDirectory(atPath: outputRoot.path)) ?? []
        #expect(leftovers.isEmpty, "Übrig gebliebene Dateien: \(leftovers)")
    }

    @Test func exportWithTaskCancellationLeavesNoFile() async throws {
        let directory = try TestAudio.makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let tone = try TestAudio.writeSine(to: directory.appendingPathComponent("ton.wav"), duration: 30)
        let outputRoot = directory.appendingPathComponent("out")

        let task = Task.detached {
            try OfflineExporter.export(
                ExportRequest(sourceURL: tone, settings: EditSettings(tempoPercent: 25), format: .wav, fileName: "abbruch"),
                outputRoot: outputRoot,
                isCancelled: { Task.isCancelled })
        }
        try await Task.sleep(for: .milliseconds(50))
        task.cancel()
        let result = await task.result
        if case .success(let url) = result {
            // Export war schneller als der Abbruch – dann muss die Datei vollständig sein.
            #expect(try TestAudio.duration(of: url) > 100)
        } else {
            let leftovers = (try? FileManager.default.contentsOfDirectory(atPath: outputRoot.path)) ?? []
            #expect(leftovers.isEmpty, "Übrig gebliebene Dateien: \(leftovers)")
        }
    }

    @Test func invalidFileNameIsRejected() throws {
        let directory = try TestAudio.makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let tone = try TestAudio.writeSine(to: directory.appendingPathComponent("ton.wav"), duration: 1)
        #expect(throws: AudioEditorError.invalidFileName) {
            _ = try OfflineExporter.export(
                ExportRequest(sourceURL: tone, settings: EditSettings(), format: .wav, fileName: "  "),
                outputRoot: directory.appendingPathComponent("out"))
        }
    }
}
