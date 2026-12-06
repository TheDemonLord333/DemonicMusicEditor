//
//  TimeFormatting.swift
//  DemonicMusicEditor
//

import Foundation

nonisolated enum TimeFormatting {
    /// Formatiert Sekunden als „m:ss“ bzw. „h:mm:ss“.
    static func string(from seconds: TimeInterval) -> String {
        guard seconds.isFinite, seconds > 0 else { return "0:00" }
        let total = Int(seconds.rounded(.down))
        let h = total / 3600
        let m = (total % 3600) / 60
        let s = total % 60
        if h > 0 {
            return String(format: "%d:%02d:%02d", h, m, s)
        }
        return String(format: "%d:%02d", m, s)
    }

    static func tempoLabel(_ percent: Double) -> String {
        "\(Int(percent.rounded())) %"
    }

    static func pitchLabel(_ semitones: Double) -> String {
        let value = Int(semitones.rounded())
        let unit = abs(value) == 1 ? "Halbton" : "Halbtöne"
        if value > 0 { return "+\(value) \(unit)" }
        if value < 0 { return "−\(abs(value)) \(unit)" }
        return "0 \(unit)"
    }
}
