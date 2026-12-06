//
//  AudioGraph.swift
//  DemonicMusicEditor
//
//  Gemeinsamer Signalweg für Vorschau und Export:
//  AVAudioPlayerNode → AVAudioUnitTimePitch → Main Mixer.
//  So verwenden Vorschau und Export garantiert dieselbe Tempo-/Tonhöhen-Konfiguration.
//

import AVFoundation

nonisolated struct AudioGraph {
    /// Überlappung des Phase-Vocoders (3…32). Höher = sauberer, aber rechenintensiver.
    static let timePitchOverlap: Float = 8

    let player = AVAudioPlayerNode()
    let timePitch = AVAudioUnitTimePitch()

    /// Hängt die Knoten in die Engine ein. `format` ist das Verarbeitungsformat der Quelldatei.
    init(engine: AVAudioEngine, format: AVAudioFormat) {
        timePitch.overlap = Self.timePitchOverlap
        engine.attach(player)
        engine.attach(timePitch)
        engine.connect(player, to: timePitch, format: format)
        engine.connect(timePitch, to: engine.mainMixerNode, format: format)
    }

    /// Überträgt die Einstellungen auf das Time-Pitch-Modul.
    func apply(_ settings: EditSettings) {
        timePitch.rate = settings.timePitchRate
        timePitch.pitch = settings.timePitchCents
    }

    func detach(from engine: AVAudioEngine) {
        engine.detach(player)
        engine.detach(timePitch)
    }
}
