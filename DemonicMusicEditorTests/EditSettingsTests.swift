//
//  EditSettingsTests.swift
//  DemonicMusicEditorTests
//

import Testing
@testable import DemonicMusicEditor

struct EditSettingsTests {
    @Test func defaults() {
        let settings = EditSettings()
        #expect(settings.tempoPercent == 100)
        #expect(settings.semitones == 0)
        #expect(settings.tempoFactor == 1)
        #expect(settings.isNeutral)
    }

    @Test func tempoFactorIsPercentDividedBy100() {
        #expect(EditSettings(tempoPercent: 25).timePitchRate == 0.25)
        #expect(EditSettings(tempoPercent: 50).timePitchRate == 0.5)
        #expect(EditSettings(tempoPercent: 200).timePitchRate == 2)
        #expect(EditSettings(tempoPercent: 400).timePitchRate == 4)
    }

    @Test func semitoneIs100Cents() {
        #expect(EditSettings(semitones: 12).timePitchCents == 1200)
        #expect(EditSettings(semitones: -12).timePitchCents == -1200)
        #expect(EditSettings(semitones: 1).timePitchCents == 100)
        #expect(abs(EditSettings(semitones: 12).frequencyRatio - 2) < 1e-9)
    }

    @Test func valuesAreClamped() {
        var settings = EditSettings(tempoPercent: 10, semitones: -30)
        #expect(settings.tempoPercent == 25)
        #expect(settings.semitones == -12)
        settings.tempoPercent = 1000
        settings.semitones = 99
        #expect(settings.tempoPercent == 400)
        #expect(settings.semitones == 12)
    }

    @Test(arguments: [(25.0, 40.0), (50, 20), (100, 10), (200, 5), (400, 2.5)])
    func outputDurationOfTenSeconds(tempo: Double, expected: Double) {
        #expect(EditSettings(tempoPercent: tempo).outputDuration(forSourceDuration: 10) == expected)
    }

    @Test func resetRestoresDefaults() {
        var settings = EditSettings(tempoPercent: 300, semitones: 5)
        settings.reset()
        #expect(settings == EditSettings())
    }

    @Test func pitchChangeDoesNotChangeDuration() {
        let a = EditSettings(tempoPercent: 150, semitones: 0)
        let b = EditSettings(tempoPercent: 150, semitones: 7)
        #expect(a.outputDuration(forSourceDuration: 60) == b.outputDuration(forSourceDuration: 60))
    }

    @Test func variantOriginalIsNeutralButKeepsSettings() {
        let settings = EditSettings(tempoPercent: 400, semitones: 12)
        #expect(PlaybackVariant.original.effectiveSettings(for: settings).isNeutral)
        #expect(PlaybackVariant.edited.effectiveSettings(for: settings) == settings)
    }

    @Test func labels() {
        #expect(TimeFormatting.tempoLabel(100) == "100 %")
        #expect(TimeFormatting.pitchLabel(0) == "0 Halbtöne")
        #expect(TimeFormatting.pitchLabel(1) == "+1 Halbton")
        #expect(TimeFormatting.pitchLabel(-12) == "−12 Halbtöne")
        #expect(TimeFormatting.string(from: 0) == "0:00")
        #expect(TimeFormatting.string(from: 65.4) == "1:05")
        #expect(TimeFormatting.string(from: 3725) == "1:02:05")
    }

    @Test func exportFileNames() {
        #expect(ExportFormat.wav.sanitizedFileName("Mein Song") == "Mein Song.wav")
        #expect(ExportFormat.m4a.sanitizedFileName("Mein Song.mp3") == "Mein Song.m4a")
        #expect(ExportFormat.aiff.sanitizedFileName("a/b:c") == "a-b-c.aiff")
        #expect(ExportFormat.wav.sanitizedFileName("   ") == nil)
        #expect(ExportFormat.wav.sanitizedFileName("Track.wav") == "Track.wav")
        #expect(ExportFormat.m4a.outputSampleRate(forSourceRate: 96_000) == 48_000)
        #expect(ExportFormat.wav.outputSampleRate(forSourceRate: 96_000) == 96_000)
    }

    @Test func waveformTapMapping() {
        #expect(WaveformGenerator.fraction(forX: 50, width: 200) == 0.25)
        #expect(WaveformGenerator.fraction(forX: -10, width: 200) == 0)
        #expect(WaveformGenerator.fraction(forX: 500, width: 200) == 1)
        #expect(WaveformGenerator.resample([0, 1, 0.5, 0.25], to: 2) == [1, 0.5])
    }
}
