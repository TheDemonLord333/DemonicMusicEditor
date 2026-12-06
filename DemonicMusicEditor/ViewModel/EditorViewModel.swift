//
//  EditorViewModel.swift
//  DemonicMusicEditor
//
//  Verbindet UI, Wiedergabe (PreviewPlayer) und Export (OfflineExporter).
//  Schwere Arbeit (Import-Prüfung, Wellenform, Rendering) läuft in Hintergrund-Tasks.
//

import Foundation
import Observation

@MainActor
@Observable
final class EditorViewModel {
    enum ExportPhase: Equatable {
        case idle
        case running(progress: Double)
        case finished(URL)
    }

    // MARK: - Zustand für die UI

    private(set) var document: AudioDocument?
    private(set) var waveform: [Float] = []
    private(set) var isLoading = false
    private(set) var isComputingWaveform = false
    private(set) var isPlaying = false
    private(set) var currentTime: TimeInterval = 0
    private(set) var exportPhase: ExportPhase = .idle
    var errorMessage: String?

    var settings = EditSettings() {
        didSet { player.update(settings: settings) }
    }

    var variant: PlaybackVariant = .edited {
        didSet { player.setVariant(variant) }
    }

    var duration: TimeInterval { document?.duration ?? 0 }

    var progressFraction: Double {
        guard duration > 0 else { return 0 }
        return min(max(currentTime / duration, 0), 1)
    }

    /// Dauer der bearbeiteten Fassung (für Anzeige und Export).
    var editedDuration: TimeInterval { settings.outputDuration(forSourceDuration: duration) }

    var isExporting: Bool {
        if case .running = exportPhase { return true }
        return false
    }

    // MARK: - Abhängigkeiten

    private let player: PreviewPlayer
    @ObservationIgnored private var positionTask: Task<Void, Never>?
    @ObservationIgnored private var waveformTask: Task<Void, Never>?
    @ObservationIgnored private var exportTask: Task<Void, Never>?
    @ObservationIgnored private var currentExportID: UUID?

    init(player: PreviewPlayer = PreviewPlayer()) {
        self.player = player
        player.onPlaybackFinished = { [weak self] in self?.playbackStopped() }
        player.onPlaybackInterrupted = { [weak self] in self?.playbackStopped() }
    }

    // MARK: - Import

    func importAudio(from url: URL) {
        guard !isLoading else { return }
        isLoading = true
        Task {
            defer { isLoading = false }
            do {
                let newDocument = try await Task.detached(priority: .userInitiated) {
                    try AudioImporter.importFile(from: url)
                }.value
                try open(newDocument)
            } catch {
                errorMessage = AudioEditorError.message(for: error)
            }
        }
    }

    /// Öffnet ein bereits geprüftes Dokument (auch für Tests nutzbar).
    func open(_ newDocument: AudioDocument) throws {
        pause()
        do {
            try player.load(url: newDocument.url)
        } catch {
            AudioImporter.discard(newDocument)
            throw error
        }
        if let old = document, old.url != newDocument.url { AudioImporter.discard(old) }
        document = newDocument
        currentTime = 0
        loadWaveform(for: newDocument)
    }

    private func loadWaveform(for document: AudioDocument) {
        waveformTask?.cancel()
        waveform = []
        isComputingWaveform = true
        let url = document.url
        waveformTask = Task {
            let task = Task.detached(priority: .utility) {
                try WaveformGenerator.peaks(for: url, isCancelled: { Task.isCancelled })
            }
            let peaks = await withTaskCancellationHandler {
                try? await task.value
            } onCancel: {
                task.cancel()
            }
            guard !Task.isCancelled, self.document?.url == url else { return }
            waveform = peaks ?? []
            isComputingWaveform = false
            if peaks == nil {
                errorMessage = "Die Wellenform konnte nicht berechnet werden."
            }
        }
    }

    // MARK: - Wiedergabe

    func togglePlayback() {
        isPlaying ? pause() : play()
    }

    func play() {
        guard document != nil else { return }
        do {
            try player.play()
            isPlaying = true
            startPositionUpdates()
        } catch {
            errorMessage = AudioEditorError.message(for: error)
        }
    }

    func pause() {
        player.pause()
        playbackStopped()
    }

    /// Springen per Anteil 0…1 (Tippen auf die Wellenform).
    func seek(toFraction fraction: Double) {
        seek(to: min(max(fraction, 0), 1) * duration)
    }

    func seek(to time: TimeInterval) {
        guard document != nil else { return }
        player.seek(to: time)
        currentTime = player.currentTime
    }

    func resetSettings() {
        settings.reset()
    }

    private func playbackStopped() {
        isPlaying = player.isPlaying
        positionTask?.cancel()
        positionTask = nil
        currentTime = player.currentTime
    }

    private func startPositionUpdates() {
        positionTask?.cancel()
        positionTask = Task { [weak self] in
            while !Task.isCancelled {
                guard let self else { return }
                self.currentTime = self.player.currentTime
                if !self.player.isPlaying { self.isPlaying = false; return }
                try? await Task.sleep(for: .milliseconds(33))
            }
        }
    }

    // MARK: - Export

    func defaultExportName() -> String {
        guard let document else { return "Export" }
        return "\(document.baseName) (bearbeitet)"
    }

    func startExport(fileName: String, format: ExportFormat) {
        guard let document, !isExporting else { return }
        guard format.sanitizedFileName(fileName) != nil else {
            errorMessage = AudioEditorError.invalidFileName.errorDescription
            return
        }
        // Reglerwerte beim Start erfassen – spätere Änderungen beeinflussen diesen Export nicht.
        let request = ExportRequest(sourceURL: document.url, settings: settings,
                                    format: format, fileName: fileName)
        exportPhase = .running(progress: 0)
        let exportID = UUID()
        currentExportID = exportID

        exportTask = Task {
            let worker = Task.detached(priority: .userInitiated) { [weak self] in
                try OfflineExporter.export(request, progress: { value in
                    Task { @MainActor in self?.updateExportProgress(value, exportID: exportID) }
                }, isCancelled: { Task.isCancelled })
            }
            let result = await withTaskCancellationHandler {
                await worker.result
            } onCancel: {
                worker.cancel()
            }
            guard currentExportID == exportID else {
                // Ein veralteter (abgebrochener) Export: Ergebnis verwerfen.
                if case .success(let url) = result { OfflineExporter.discard(url) }
                return
            }
            currentExportID = nil
            switch result {
            case .success(let url):
                if Task.isCancelled {
                    OfflineExporter.discard(url)
                    exportPhase = .idle
                } else {
                    exportPhase = .finished(url)
                }
            case .failure(let error):
                exportPhase = .idle
                if let editorError = error as? AudioEditorError, editorError == .exportCancelled {
                    return
                }
                if error is CancellationError { return }
                errorMessage = AudioEditorError.message(for: error)
            }
        }
    }

    private func updateExportProgress(_ value: Double, exportID: UUID) {
        guard currentExportID == exportID, case .running = exportPhase else { return }
        exportPhase = .running(progress: value)
    }

    func cancelExport() {
        currentExportID = nil
        exportTask?.cancel()
        exportTask = nil
        exportPhase = .idle
    }

    /// Nach dem Teilen-Dialog: temporäre Exportdatei entfernen.
    func finishSharing() {
        if case .finished(let url) = exportPhase {
            OfflineExporter.discard(url)
        }
        exportPhase = .idle
    }
}
