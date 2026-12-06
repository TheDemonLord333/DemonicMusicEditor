//
//  PreviewPlayer.swift
//  DemonicMusicEditor
//
//  Echtzeit-Vorschau mit AVAudioEngine, AVAudioPlayerNode und AVAudioUnitTimePitch.
//  Die Position wird immer in Frames der Quelldatei geführt. Dadurch bleibt beim
//  A/B-Wechsel dieselbe Stelle der Quelle hörbar – unabhängig vom Tempo.
//

import AVFoundation

@MainActor
final class PreviewPlayer {
    enum RenderMode {
        /// Normale Wiedergabe über die Audio-Hardware.
        case realtime
        /// Offline-Rendering für Tests (deterministisch, ohne Hardware).
        case offlineTesting
    }

    let renderMode: RenderMode
    private let engine = AVAudioEngine()
    private var graph: AudioGraph?
    private var file: AVAudioFile?

    private(set) var isPlaying = false
    private(set) var settings = EditSettings()
    private(set) var variant: PlaybackVariant = .edited

    /// Quell-Frame, ab dem das aktuell geplante Segment beginnt.
    private var segmentStartFrame: AVAudioFramePosition = 0
    /// Position im pausierten Zustand bzw. letzte bekannte Position.
    private var pausedFrame: AVAudioFramePosition = 0
    private var lastKnownFrame: AVAudioFramePosition = 0
    /// Schützt vor veralteten Completion-Callbacks nach stop()/seek().
    private var scheduleGeneration = 0
    private var observers: [NSObjectProtocol] = []

    /// Wird aufgerufen, wenn das Ende der Datei erreicht wurde.
    var onPlaybackFinished: (() -> Void)?
    /// Wird aufgerufen, wenn die Wiedergabe von außen unterbrochen wurde (Anruf, Kopfhörer …).
    var onPlaybackInterrupted: (() -> Void)?

    init(renderMode: RenderMode = .realtime) {
        self.renderMode = renderMode
        if renderMode == .realtime {
            configureSession()
            observeSystemEvents()
        }
    }

    // MARK: - Laden

    var isLoaded: Bool { file != nil }
    var sampleRate: Double { file?.processingFormat.sampleRate ?? 44_100 }
    var lengthInFrames: AVAudioFramePosition { file?.length ?? 0 }
    var duration: TimeInterval { Double(lengthInFrames) / sampleRate }

    func load(url: URL) throws {
        stopPlayback()
        let newFile: AVAudioFile
        do {
            newFile = try AVAudioFile(forReading: url)
        } catch {
            throw AudioEditorError.unreadable(fileName: url.lastPathComponent)
        }

        engine.stop()
        if let graph { graph.detach(from: engine) }
        graph = nil
        file = nil
        engine.reset()

        let format = newFile.processingFormat
        let newGraph = AudioGraph(engine: engine, format: format)
        if renderMode == .offlineTesting, !engine.isInManualRenderingMode {
            guard let renderFormat = AVAudioFormat(standardFormatWithSampleRate: format.sampleRate,
                                                   channels: format.channelCount) else {
                throw AudioEditorError.playbackFailed
            }
            try engine.enableManualRenderingMode(.offline, format: renderFormat, maximumFrameCount: 4096)
        }

        graph = newGraph
        file = newFile
        pausedFrame = 0
        lastKnownFrame = 0
        segmentStartFrame = 0
        applyEffectiveSettings()
        engine.prepare()
    }

    func unload() {
        stopPlayback()
        engine.stop()
        if let graph { graph.detach(from: engine) }
        graph = nil
        file = nil
        pausedFrame = 0
        lastKnownFrame = 0
    }

    // MARK: - Einstellungen

    /// Neue Reglerwerte – während der Wiedergabe sofort hörbar.
    func update(settings: EditSettings) {
        self.settings = settings
        applyEffectiveSettings()
    }

    /// A/B-Umschalter. Die Quellposition bleibt erhalten, da die Abspielposition
    /// in Quell-Frames gemessen wird; nur das Time-Pitch-Modul ändert sich.
    func setVariant(_ variant: PlaybackVariant) {
        self.variant = variant
        applyEffectiveSettings()
    }

    /// Tatsächlich am AVAudioUnitTimePitch eingestellte Rate (für Tests/Anzeige).
    var effectiveRate: Float { graph?.timePitch.rate ?? 1 }
    /// Tatsächlich am AVAudioUnitTimePitch eingestellte Tonhöhe in Cent.
    var effectivePitchCents: Float { graph?.timePitch.pitch ?? 0 }

    private func applyEffectiveSettings() {
        graph?.apply(variant.effectiveSettings(for: settings))
    }

    // MARK: - Transport

    func play() throws {
        guard let file, let graph else { throw AudioEditorError.noFileLoaded }
        guard !isPlaying else { return }
        if pausedFrame >= file.length { pausedFrame = 0 }
        do {
            if renderMode == .realtime {
                try AVAudioSession.sharedInstance().setActive(true)
            }
            if !engine.isRunning { try engine.start() }
        } catch {
            throw AudioEditorError.playbackFailed
        }
        schedule(from: pausedFrame)
        graph.player.play()
        isPlaying = true
    }

    func pause() {
        guard isPlaying else { return }
        let frame = currentFrame
        stopPlayback()
        pausedFrame = frame
        lastKnownFrame = frame
    }

    /// Springt zu einer Position (Sekunden in der Quelldatei).
    func seek(to time: TimeInterval) {
        guard file != nil else { return }
        let target = AVAudioFramePosition((time * sampleRate).rounded())
        seek(toFrame: target)
    }

    func seek(toFrame frame: AVAudioFramePosition) {
        guard let file, let graph else { return }
        let clamped = min(max(0, frame), file.length)
        let wasPlaying = isPlaying
        if wasPlaying { stopPlayback() }
        pausedFrame = clamped
        lastKnownFrame = clamped
        if wasPlaying, clamped < file.length {
            schedule(from: clamped)
            graph.player.play()
            isPlaying = true
        }
    }

    /// Aktuelle Position in Frames der Quelldatei.
    var currentFrame: AVAudioFramePosition {
        guard isPlaying, let graph, let file else { return pausedFrame }
        guard let nodeTime = graph.player.lastRenderTime,
              let playerTime = graph.player.playerTime(forNodeTime: nodeTime) else {
            return lastKnownFrame
        }
        // Der Player-Knoten liefert Frames im Takt, in dem das Time-Pitch-Modul sie
        // anfordert. playerTime.sampleTime zählt also Quell-Frames – unabhängig vom Tempo.
        let frame = segmentStartFrame + max(0, playerTime.sampleTime)
        let clamped = min(max(segmentStartFrame, frame), file.length)
        lastKnownFrame = clamped
        return clamped
    }

    /// Aktuelle Position in Sekunden der Quelldatei.
    var currentTime: TimeInterval { Double(currentFrame) / sampleRate }

    // MARK: - Intern

    private func schedule(from frame: AVAudioFramePosition) {
        guard let file, let graph else { return }
        scheduleGeneration += 1
        let generation = scheduleGeneration
        segmentStartFrame = frame
        let remaining = AVAudioFrameCount(clamping: file.length - frame)
        guard remaining > 0 else { return }
        graph.player.scheduleSegment(
            file,
            startingFrame: frame,
            frameCount: remaining,
            at: nil,
            completionCallbackType: .dataPlayedBack,
            completionHandler: Self.completionHandler { [weak self] in
                self?.segmentFinished(generation: generation)
            }
        )
    }

    private func stopPlayback() {
        scheduleGeneration += 1 // macht ausstehende Callbacks ungültig
        graph?.player.stop()
        isPlaying = false
    }

    private func segmentFinished(generation: Int) {
        guard generation == scheduleGeneration, isPlaying else { return }
        stopPlayback()
        pausedFrame = lengthInFrames
        lastKnownFrame = lengthInFrames
        onPlaybackFinished?()
    }

    /// Erzeugt den Callback außerhalb des MainActor-Kontexts, da AVFoundation
    /// ihn auf einem Audio-Thread aufruft; die Arbeit wird auf den MainActor verlagert.
    nonisolated private static func completionHandler(
        _ action: @escaping @MainActor @Sendable () -> Void
    ) -> AVAudioPlayerNodeCompletionHandler {
        return { _ in
            Task { @MainActor in action() }
        }
    }

    private func configureSession() {
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, mode: .default)
    }

    private func observeSystemEvents() {
        let center = NotificationCenter.default
        observers.append(center.addObserver(forName: AVAudioSession.interruptionNotification,
                                            object: nil, queue: .main) { [weak self] note in
            let typeValue = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt
            guard typeValue == AVAudioSession.InterruptionType.began.rawValue else { return }
            MainActor.assumeIsolated { self?.handleExternalStop() }
        })
        observers.append(center.addObserver(forName: AVAudioSession.routeChangeNotification,
                                            object: nil, queue: .main) { [weak self] note in
            let reasonValue = note.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt
            guard reasonValue == AVAudioSession.RouteChangeReason.oldDeviceUnavailable.rawValue else { return }
            MainActor.assumeIsolated { self?.handleExternalStop() }
        })
        observers.append(center.addObserver(forName: .AVAudioEngineConfigurationChange,
                                            object: engine, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.handleExternalStop() }
        })
    }

    private func handleExternalStop() {
        guard isPlaying else { return }
        let frame = lastKnownFrame
        stopPlayback()
        pausedFrame = frame
        onPlaybackInterrupted?()
    }

    // MARK: - Test-Unterstützung

    /// Rendert im Offline-Testmodus `seconds` Sekunden Ausgabe und liefert Kanal 0.
    func renderForTesting(seconds: Double) throws -> [Float] {
        precondition(renderMode == .offlineTesting, "Nur im Offline-Testmodus verfügbar")
        if !engine.isRunning { try engine.start() }
        let format = engine.manualRenderingFormat
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format,
                                            frameCapacity: engine.manualRenderingMaximumFrameCount) else {
            throw AudioEditorError.playbackFailed
        }
        var output: [Float] = []
        var remaining = AVAudioFrameCount(seconds * format.sampleRate)
        output.reserveCapacity(Int(remaining))
        while remaining > 0 {
            let status = try engine.renderOffline(min(remaining, buffer.frameCapacity), to: buffer)
            guard status == .success, buffer.frameLength > 0, let data = buffer.floatChannelData else {
                throw AudioEditorError.playbackFailed
            }
            output.append(contentsOf: UnsafeBufferPointer(start: data[0], count: Int(buffer.frameLength)))
            remaining -= buffer.frameLength
        }
        return output
    }
}
