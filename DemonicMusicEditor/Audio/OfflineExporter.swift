//
//  OfflineExporter.swift
//  DemonicMusicEditor
//
//  Rendert die bearbeitete Datei mit einer separaten AVAudioEngine im Offline-Modus
//  (manual rendering) – mit demselben AudioGraph wie die Vorschau.
//
//  Ablauf:
//  1. Offline-Rendering blockweise in eine temporäre Float-CAF-Datei.
//  2. Verzögerung des Time-Pitch-Moduls am Anfang entfernen und exakt auf die
//     erwartete Länge (Quelllänge / Tempo-Faktor) zuschneiden – das Ende bleibt
//     vollständig erhalten, ohne unnötige Stille anzuhängen.
//  3. Blockweise in das Zielformat (WAV/AIFF/M4A) schreiben.
//  Bei Abbruch oder Fehler wird das gesamte Arbeitsverzeichnis gelöscht.
//

import AVFoundation

nonisolated struct ExportRequest: Sendable {
    let sourceURL: URL
    /// Beim Start des Exports erfasste Reglerwerte.
    let settings: EditSettings
    let format: ExportFormat
    /// Vom Benutzer gewählter Dateiname (wird bereinigt, Endung wird ergänzt).
    let fileName: String
}

nonisolated enum OfflineExporter {
    static let maximumFrameCount: AVAudioFrameCount = 4096
    /// Schwelle (≈ −80 dBFS), ab der ein Sample als Signal gilt.
    static let silenceThreshold: Float = 0.0001
    /// Wie lange nach dem rechnerischen Ende noch Nachklang des Time-Pitch-Moduls
    /// übernommen werden darf (Sekunden).
    static let maximumTailExtension: Double = 0.25

    static var exportsRoot: URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("Exports", isDirectory: true)
    }

    /// Erwartete Ausgabelänge in Frames der Ausgaberate.
    static func expectedOutputFrames(sourceFrames: Int64, sourceRate: Double,
                                     outputRate: Double, settings: EditSettings) -> Int64 {
        Int64((Double(sourceFrames) / settings.tempoFactor * outputRate / sourceRate).rounded())
    }

    /// Führt den Export blockierend aus. Nicht auf dem UI-Thread aufrufen.
    /// - Parameters:
    ///   - progress: 0…1, wird von einem Hintergrund-Thread aufgerufen.
    ///   - isCancelled: wird regelmäßig abgefragt; bei `true` wird abgebrochen und aufgeräumt.
    /// - Returns: URL der fertigen Datei in einem eigenen temporären Verzeichnis.
    static func export(_ request: ExportRequest,
                       outputRoot: URL = OfflineExporter.exportsRoot,
                       progress: (Double) -> Void = { _ in },
                       isCancelled: () -> Bool = { false }) throws -> URL {
        guard let finalName = request.format.sanitizedFileName(request.fileName) else {
            throw AudioEditorError.invalidFileName
        }
        let fileManager = FileManager.default
        let workDirectory = outputRoot.appendingPathComponent(UUID().uuidString, isDirectory: true)
        do {
            try fileManager.createDirectory(at: workDirectory, withIntermediateDirectories: true)
        } catch {
            throw AudioEditorError.exportFailed(reason: "Temporäres Verzeichnis konnte nicht angelegt werden.")
        }

        var succeeded = false
        defer {
            // Unvollständige Exporte vollständig entfernen.
            if !succeeded { try? fileManager.removeItem(at: workDirectory) }
        }

        let intermediateURL = workDirectory.appendingPathComponent("render-intermediate.caf")
        let finalURL = workDirectory.appendingPathComponent(finalName)

        let render = try renderOffline(request: request, to: intermediateURL,
                                       progress: { progress($0 * 0.85) }, isCancelled: isCancelled)
        if isCancelled() { throw AudioEditorError.exportCancelled }

        try writeFinal(from: intermediateURL, render: render, format: request.format, to: finalURL,
                       progress: { progress(0.85 + $0 * 0.15) }, isCancelled: isCancelled)
        try? fileManager.removeItem(at: intermediateURL)
        if isCancelled() { throw AudioEditorError.exportCancelled }

        succeeded = true
        progress(1)
        return finalURL
    }

    /// Entfernt eine exportierte Datei samt Arbeitsverzeichnis (z. B. nach dem Teilen).
    static func discard(_ exportedFile: URL) {
        try? FileManager.default.removeItem(at: exportedFile.deletingLastPathComponent())
    }

    static func cleanUpAll(outputRoot: URL = OfflineExporter.exportsRoot) {
        try? FileManager.default.removeItem(at: outputRoot)
    }

    // MARK: - Schritt 1: Offline-Rendering

    nonisolated struct RenderResult: Sendable {
        let renderedFrames: Int64
        let expectedFrames: Int64
        let sampleRate: Double
        /// Erstes Signal-Frame in der gerenderten Datei (oder nil bei Stille).
        let firstSignalFrame: Int64?
        let lastSignalFrame: Int64?
        /// Erwartete führende Stille (aus der Quelldatei, umgerechnet).
        let expectedLeadingSilence: Int64
        let maximumLeadTrim: Int64
    }

    private static func renderOffline(request: ExportRequest, to url: URL,
                                      progress: (Double) -> Void,
                                      isCancelled: () -> Bool) throws -> RenderResult {
        let source: AVAudioFile
        do {
            source = try AVAudioFile(forReading: request.sourceURL)
        } catch {
            throw AudioEditorError.unreadable(fileName: request.sourceURL.lastPathComponent)
        }
        let sourceFormat = source.processingFormat
        guard source.length > 0 else { throw AudioEditorError.emptyFile }
        guard sourceFormat.channelCount <= 2 else {
            throw AudioEditorError.tooManyChannels(Int(sourceFormat.channelCount))
        }

        let outputRate = request.format.outputSampleRate(forSourceRate: sourceFormat.sampleRate)
        guard let renderFormat = AVAudioFormat(standardFormatWithSampleRate: outputRate,
                                               channels: sourceFormat.channelCount) else {
            throw AudioEditorError.exportFailed(reason: "Ausgabeformat wird nicht unterstützt.")
        }

        let sourceLeadingSilence = try leadingSilenceFrames(of: source, isCancelled: isCancelled)
        let rate = request.settings.tempoFactor
        let expectedFrames = expectedOutputFrames(sourceFrames: source.length,
                                                  sourceRate: sourceFormat.sampleRate,
                                                  outputRate: outputRate,
                                                  settings: request.settings)
        let expectedLeadingSilence = Int64(Double(sourceLeadingSilence) / rate * outputRate / sourceFormat.sampleRate)

        // Eigene Engine – unabhängig von der Vorschau.
        let engine = AVAudioEngine()
        let graph = AudioGraph(engine: engine, format: sourceFormat)
        graph.apply(request.settings)
        do {
            try engine.enableManualRenderingMode(.offline, format: renderFormat,
                                                 maximumFrameCount: maximumFrameCount)
            try engine.start()
        } catch {
            throw AudioEditorError.exportFailed(reason: "Die Offline-Audio-Engine konnte nicht gestartet werden.")
        }
        defer {
            graph.player.stop()
            engine.stop()
        }

        source.framePosition = 0
        graph.player.scheduleFile(source, at: nil)
        graph.player.play()

        // Zusätzliche Frames, um Latenz und Nachklang des Time-Pitch-Moduls aufzufangen.
        let latency = max(0, graph.timePitch.latency) + max(0, engine.mainMixerNode.latency)
        let latencyFrames = Int64(latency * outputRate)
        let tailFrames = latencyFrames + Int64(outputRate * (0.5 + 0.25 / rate))
        let targetFrames = expectedFrames + tailFrames

        let intermediateSettings: [String: Any] = [
            AVFormatIDKey: kAudioFormatLinearPCM,
            AVSampleRateKey: outputRate,
            AVNumberOfChannelsKey: renderFormat.channelCount,
            AVLinearPCMBitDepthKey: 32,
            AVLinearPCMIsFloatKey: true,
            AVLinearPCMIsBigEndianKey: false,
            AVLinearPCMIsNonInterleaved: false,
        ]

        var firstSignal: Int64?
        var lastSignal: Int64?
        var rendered: Int64 = 0
        var lastReported = -1.0

        do {
            let intermediate = try AVAudioFile(forWriting: url, settings: intermediateSettings,
                                               commonFormat: .pcmFormatFloat32, interleaved: false)
            guard let buffer = AVAudioPCMBuffer(pcmFormat: engine.manualRenderingFormat,
                                                frameCapacity: engine.manualRenderingMaximumFrameCount) else {
                throw AudioEditorError.exportFailed(reason: "Puffer konnte nicht angelegt werden.")
            }
            var stalls = 0
            while rendered < targetFrames {
                if isCancelled() { throw AudioEditorError.exportCancelled }
                let count = AVAudioFrameCount(min(Int64(buffer.frameCapacity), targetFrames - rendered))
                let status = try engine.renderOffline(count, to: buffer)
                switch status {
                case .success:
                    stalls = 0
                    try intermediate.write(from: buffer)
                    if let range = signalRange(in: buffer) {
                        if firstSignal == nil { firstSignal = rendered + Int64(range.lowerBound) }
                        lastSignal = rendered + Int64(range.upperBound)
                    }
                    rendered += Int64(buffer.frameLength)
                    let fraction = Double(rendered) / Double(targetFrames)
                    if fraction - lastReported >= 0.01 {
                        lastReported = fraction
                        progress(fraction)
                    }
                case .insufficientDataFromInputNode, .cannotDoInCurrentContext:
                    stalls += 1
                    if stalls > 100 {
                        throw AudioEditorError.exportFailed(reason: "Die Audio-Engine liefert keine Daten.")
                    }
                case .error:
                    throw AudioEditorError.exportFailed(reason: "Fehler beim Offline-Rendering.")
                @unknown default:
                    throw AudioEditorError.exportFailed(reason: "Unbekannter Status beim Rendering.")
                }
            }
        } catch let error as AudioEditorError {
            throw error
        } catch {
            throw AudioEditorError.exportFailed(reason: error.localizedDescription)
        }

        return RenderResult(renderedFrames: rendered,
                            expectedFrames: expectedFrames,
                            sampleRate: outputRate,
                            firstSignalFrame: firstSignal,
                            lastSignalFrame: lastSignal,
                            expectedLeadingSilence: expectedLeadingSilence,
                            maximumLeadTrim: tailFrames)
    }

    // MARK: - Schritt 2+3: Zuschneiden und ins Zielformat schreiben

    /// Bestimmt den Ausschnitt der gerenderten Datei, der exportiert wird.
    static func trimRange(for render: RenderResult) -> (start: Int64, length: Int64) {
        var start: Int64 = 0
        if let first = render.firstSignalFrame {
            // Nur die zusätzliche Verzögerung entfernen, nicht die Stille der Quelle.
            start = min(max(0, first - render.expectedLeadingSilence), render.maximumLeadTrim)
        }
        let available = max(0, render.renderedFrames - start)
        var length = min(render.expectedFrames, available)
        if let last = render.lastSignalFrame {
            // Ende vollständig erhalten: Nachklang bis max. 0,25 s übernehmen.
            let extensionLimit = render.expectedFrames + Int64(maximumTailExtension * render.sampleRate)
            let signalEnd = last + 1 - start
            if signalEnd > length {
                length = min(signalEnd, extensionLimit, available)
            }
        }
        return (start, length)
    }

    private static func writeFinal(from intermediateURL: URL, render: RenderResult,
                                   format: ExportFormat, to finalURL: URL,
                                   progress: (Double) -> Void,
                                   isCancelled: () -> Bool) throws {
        let range = trimRange(for: render)
        do {
            let input = try AVAudioFile(forReading: intermediateURL)
            let processing = input.processingFormat
            let output = try AVAudioFile(forWriting: finalURL,
                                         settings: format.fileSettings(sampleRate: processing.sampleRate,
                                                                       channels: processing.channelCount),
                                         commonFormat: .pcmFormatFloat32,
                                         interleaved: false)
            let blockSize: AVAudioFrameCount = 32_768
            guard let buffer = AVAudioPCMBuffer(pcmFormat: processing, frameCapacity: blockSize) else {
                throw AudioEditorError.exportFailed(reason: "Puffer konnte nicht angelegt werden.")
            }
            input.framePosition = range.start
            var written: Int64 = 0
            while written < range.length {
                if isCancelled() { throw AudioEditorError.exportCancelled }
                let count = AVAudioFrameCount(min(Int64(blockSize), range.length - written))
                try input.read(into: buffer, frameCount: count)
                if buffer.frameLength == 0 { break }
                try output.write(from: buffer)
                written += Int64(buffer.frameLength)
                progress(Double(written) / Double(max(range.length, 1)))
            }
            // `output` wird am Ende dieses Gültigkeitsbereichs freigegeben und dabei
            // vollständig geschrieben (Header/AAC-Encoder werden abgeschlossen).
            _ = output
        } catch let error as AudioEditorError {
            throw error
        } catch {
            throw AudioEditorError.exportFailed(reason: error.localizedDescription)
        }
    }

    // MARK: - Hilfsfunktionen

    /// Anzahl stiller Frames am Anfang der Quelldatei (blockweise, max. 30 s geprüft).
    private static func leadingSilenceFrames(of file: AVAudioFile, isCancelled: () -> Bool) throws -> Int64 {
        let blockSize: AVAudioFrameCount = 32_768
        guard let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: blockSize) else {
            return 0
        }
        let limit = min(file.length, Int64(file.processingFormat.sampleRate * 30))
        file.framePosition = 0
        var position: Int64 = 0
        defer { file.framePosition = 0 }
        while position < limit {
            if isCancelled() { throw AudioEditorError.exportCancelled }
            do {
                try file.read(into: buffer, frameCount: blockSize)
            } catch {
                throw AudioEditorError.unreadable(fileName: file.url.lastPathComponent)
            }
            if buffer.frameLength == 0 { break }
            if let range = signalRange(in: buffer) {
                return position + Int64(range.lowerBound)
            }
            position += Int64(buffer.frameLength)
        }
        return position
    }

    /// Bereich (erstes…letztes Frame) mit Signal oberhalb der Schwelle, über alle Kanäle.
    static func signalRange(in buffer: AVAudioPCMBuffer) -> ClosedRange<Int>? {
        guard let data = buffer.floatChannelData else { return nil }
        let frames = Int(buffer.frameLength)
        let channels = Int(buffer.format.channelCount)
        var first: Int?
        var last: Int?
        for channel in 0..<channels {
            let samples = data[channel]
            if let f = (0..<frames).first(where: { abs(samples[$0]) > silenceThreshold }) {
                first = min(first ?? f, f)
            }
            if let l = (0..<frames).reversed().first(where: { abs(samples[$0]) > silenceThreshold }) {
                last = max(last ?? l, l)
            }
        }
        guard let first, let last else { return nil }
        return first...last
    }
}
