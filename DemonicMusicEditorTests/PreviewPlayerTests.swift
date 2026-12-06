//
//  PreviewPlayerTests.swift
//  DemonicMusicEditorTests
//
//  Prüft die Vorschau-Engine deterministisch im Offline-Rendermodus:
//  dieselbe AVAudioEngine/AVAudioPlayerNode/AVAudioUnitTimePitch-Kette wie in der App,
//  nur ohne Audio-Hardware.
//

import AVFoundation
import Foundation
import Testing
@testable import DemonicMusicEditor

@MainActor
@Suite("Vorschau")
struct PreviewPlayerTests {
    private func makeLoadedPlayer(duration: Double = 10) throws -> (PreviewPlayer, URL) {
        let directory = try TestAudio.makeTemporaryDirectory()
        let tone = try TestAudio.writeSine(to: directory.appendingPathComponent("ton.wav"), duration: duration)
        let player = PreviewPlayer(renderMode: .offlineTesting)
        try player.load(url: tone)
        return (player, directory)
    }

    @Test func tempo400IsApplied() throws {
        let (player, directory) = try makeLoadedPlayer()
        defer { try? FileManager.default.removeItem(at: directory) }
        player.update(settings: EditSettings(tempoPercent: 400))
        #expect(player.effectiveRate == 4)

        try player.play()
        let output = try player.renderForTesting(seconds: 1)
        // 1 s Ausgabe bei 400 % entspricht ≈ 4 s der Quelle.
        #expect(abs(player.currentTime - 4) < 0.25, "Position \(player.currentTime)")
        // Tonhöhe bleibt erhalten.
        let frequency = TestAudio.dominantFrequency(samples: Array(output.dropFirst(8820)), sampleRate: 44_100)
        #expect(TestAudio.isWithin(frequency, 440, relative: 0.02), "Frequenz \(frequency)")
    }

    @Test func tempo25IsApplied() throws {
        let (player, directory) = try makeLoadedPlayer()
        defer { try? FileManager.default.removeItem(at: directory) }
        player.update(settings: EditSettings(tempoPercent: 25))
        #expect(player.effectiveRate == 0.25)

        try player.play()
        let output = try player.renderForTesting(seconds: 2)
        // 2 s Ausgabe bei 25 % entsprechen ≈ 0,5 s der Quelle.
        #expect(abs(player.currentTime - 0.5) < 0.15, "Position \(player.currentTime)")
        let frequency = TestAudio.dominantFrequency(samples: Array(output.dropFirst(22_050)), sampleRate: 44_100)
        #expect(TestAudio.isWithin(frequency, 440, relative: 0.02), "Frequenz \(frequency)")
    }

    @Test func pitchChangeIsAudibleDuringPlayback() throws {
        let (player, directory) = try makeLoadedPlayer()
        defer { try? FileManager.default.removeItem(at: directory) }
        try player.play()
        _ = try player.renderForTesting(seconds: 0.5)
        // Regler während der Wiedergabe ändern.
        player.update(settings: EditSettings(semitones: 12))
        #expect(player.effectivePitchCents == 1200)
        let output = try player.renderForTesting(seconds: 1)
        let frequency = TestAudio.dominantFrequency(samples: Array(output.dropFirst(11_025)), sampleRate: 44_100)
        #expect(TestAudio.isWithin(frequency, 880, relative: 0.02), "Frequenz \(frequency)")
    }

    @Test func seekingWhilePausedAndPlaying() throws {
        let (player, directory) = try makeLoadedPlayer()
        defer { try? FileManager.default.removeItem(at: directory) }
        player.seek(to: 6)
        #expect(abs(player.currentTime - 6) < 0.001)
        try player.play()
        _ = try player.renderForTesting(seconds: 0.5)
        #expect(abs(player.currentTime - 6.5) < 0.15, "Position \(player.currentTime)")

        player.seek(to: 2)
        #expect(player.isPlaying)
        _ = try player.renderForTesting(seconds: 0.5)
        #expect(abs(player.currentTime - 2.5) < 0.15, "Position \(player.currentTime)")
    }

    @Test func abSwitchKeepsSourcePositionWithChangedTempo() throws {
        let (player, directory) = try makeLoadedPlayer()
        defer { try? FileManager.default.removeItem(at: directory) }
        let settings = EditSettings(tempoPercent: 400, semitones: 5)
        player.update(settings: settings)
        try player.play()
        _ = try player.renderForTesting(seconds: 1)
        let beforeSwitch = player.currentTime
        #expect(abs(beforeSwitch - 4) < 0.25)

        player.setVariant(.original)
        // Gleiche Quellstelle direkt nach dem Umschalten.
        #expect(abs(player.currentTime - beforeSwitch) < 0.05)
        #expect(player.effectiveRate == 1)
        #expect(player.effectivePitchCents == 0)
        #expect(player.settings == settings, "Reglerwerte bleiben erhalten")

        _ = try player.renderForTesting(seconds: 1)
        #expect(abs(player.currentTime - (beforeSwitch + 1)) < 0.15, "Position \(player.currentTime)")

        let beforeSecondSwitch = player.currentTime
        player.setVariant(.edited)
        #expect(player.effectiveRate == 4)
        _ = try player.renderForTesting(seconds: 0.5)
        #expect(abs(player.currentTime - (beforeSecondSwitch + 2)) < 0.25, "Position \(player.currentTime)")
    }

    @Test func viewModelWaveformSeekAndABSwitch() throws {
        let directory = try TestAudio.makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let tone = try TestAudio.writeSine(to: directory.appendingPathComponent("ton.wav"))
        let document = try AudioImporter.validate(fileAt: tone, displayName: "ton.wav")

        let player = PreviewPlayer(renderMode: .offlineTesting)
        let model = EditorViewModel(player: player)
        try model.open(document)
        #expect(model.document?.duration == 10)

        // Tippen bei 25 % der Wellenformbreite → 2,5 s.
        model.seek(toFraction: WaveformGenerator.fraction(forX: 50, width: 200))
        #expect(abs(model.currentTime - 2.5) < 0.001)

        model.settings.tempoPercent = 50
        model.play()
        _ = try player.renderForTesting(seconds: 1)
        #expect(abs(player.currentTime - 3) < 0.15)

        let position = player.currentTime
        model.variant = .original
        #expect(abs(player.currentTime - position) < 0.05)
        #expect(model.settings.tempoPercent == 50)
        model.pause()
        #expect(!model.isPlaying)
        #expect(abs(model.currentTime - position) < 0.05)
    }
}
