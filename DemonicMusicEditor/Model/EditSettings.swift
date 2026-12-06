//
//  EditSettings.swift
//  DemonicMusicEditor
//
//  Tempo- und Tonhöhen-Einstellungen. Reine Werte ohne Abhängigkeiten,
//  damit Vorschau und Export exakt dieselbe Konfiguration verwenden.
//

import Foundation

nonisolated struct EditSettings: Equatable, Sendable {
    /// Erlaubter Tempo-Bereich in Prozent (25 % = 0,25×, 400 % = 4,0×).
    static let tempoRange: ClosedRange<Double> = 25...400
    /// Erlaubter Tonhöhen-Bereich in Halbtönen.
    static let pitchRange: ClosedRange<Double> = -12...12
    static let defaultTempoPercent: Double = 100
    static let defaultSemitones: Double = 0
    /// Ein Halbton entspricht 100 Cent.
    static let centsPerSemitone: Double = 100

    private var storedTempo: Double = EditSettings.defaultTempoPercent
    private var storedSemitones: Double = EditSettings.defaultSemitones

    init(tempoPercent: Double = EditSettings.defaultTempoPercent,
         semitones: Double = EditSettings.defaultSemitones) {
        self.tempoPercent = tempoPercent
        self.semitones = semitones
    }

    /// Tempo in Prozent, auf den erlaubten Bereich begrenzt.
    var tempoPercent: Double {
        get { storedTempo }
        set { storedTempo = Self.clamp(newValue, to: Self.tempoRange) }
    }

    /// Tonhöhe in Halbtönen, auf den erlaubten Bereich begrenzt.
    var semitones: Double {
        get { storedSemitones }
        set { storedSemitones = Self.clamp(newValue, to: Self.pitchRange) }
    }

    /// Tempo-Faktor = Prozentwert / 100 (0,25 … 4,0).
    var tempoFactor: Double { tempoPercent / 100 }

    /// Wert für `AVAudioUnitTimePitch.rate`.
    var timePitchRate: Float { Float(tempoFactor) }

    /// Wert für `AVAudioUnitTimePitch.pitch` (Cent).
    var timePitchCents: Float { Float(semitones * Self.centsPerSemitone) }

    /// Frequenzverhältnis der Tonhöhenänderung (2^(Halbtöne/12)).
    var frequencyRatio: Double { pow(2, semitones / 12) }

    var isNeutral: Bool { tempoPercent == Self.defaultTempoPercent && semitones == Self.defaultSemitones }

    /// Wiedergabedauer nach der Tempoänderung.
    func outputDuration(forSourceDuration duration: TimeInterval) -> TimeInterval {
        duration / tempoFactor
    }

    mutating func reset() {
        self = EditSettings()
    }

    private static func clamp(_ value: Double, to range: ClosedRange<Double>) -> Double {
        guard value.isFinite else { return range.lowerBound }
        return min(max(value, range.lowerBound), range.upperBound)
    }
}

/// A/B-Umschalter für die Vorschau.
nonisolated enum PlaybackVariant: String, CaseIterable, Identifiable, Sendable {
    case original
    case edited

    var id: String { rawValue }

    var title: String {
        switch self {
        case .original: "Original"
        case .edited: "Bearbeitet"
        }
    }

    /// Effektive Einstellungen für die Vorschau in dieser Variante.
    func effectiveSettings(for settings: EditSettings) -> EditSettings {
        switch self {
        case .original: EditSettings()
        case .edited: settings
        }
    }
}
