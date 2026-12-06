//
//  AudioImporter.swift
//  DemonicMusicEditor
//
//  Übernimmt eine Datei aus dem Dateiauswahldialog (lokal oder iCloud Drive)
//  in die App-Sandbox und prüft, ob sie sich dekodieren lässt.
//

import AVFoundation
import UniformTypeIdentifiers

nonisolated enum AudioImporter {
    /// Kernformate plus FLAC und CAF (sofern der Decoder sie öffnen kann).
    static let supportedExtensions: Set<String> = [
        "mp3", "m4a", "aac", "mp4", "wav", "wave", "aif", "aiff", "aifc", "flac", "caf",
    ]

    /// Typen für den iOS-Dateiauswahldialog.
    static let allowedContentTypes: [UTType] = {
        var types: [UTType] = [.mp3, .mpeg4Audio, .wav, .aiff, .audio]
        if let aac = UTType("public.aac-audio") { types.append(aac) }
        if let flac = UTType("org.xiph.flac") { types.append(flac) }
        if let flacByExt = UTType(filenameExtension: "flac") { types.append(flacByExt) }
        return types
    }()

    static var importRoot: URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("Import", isDirectory: true)
    }

    /// Kopiert die Datei (Security-Scoped URL) in ein eigenes Sandbox-Verzeichnis
    /// und prüft sie. Läuft blockierend – nicht auf dem UI-Thread aufrufen.
    static func importFile(from sourceURL: URL, importRoot: URL = AudioImporter.importRoot) throws -> AudioDocument {
        let fileManager = FileManager.default
        let accessing = sourceURL.startAccessingSecurityScopedResource()
        defer { if accessing { sourceURL.stopAccessingSecurityScopedResource() } }

        let fileName = sourceURL.lastPathComponent
        let directory = importRoot.appendingPathComponent(UUID().uuidString, isDirectory: true)
        let destination = directory.appendingPathComponent(fileName)

        do {
            try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
        } catch {
            throw AudioEditorError.copyFailed
        }

        var coordinatorError: NSError?
        var copyError: Error?
        // NSFileCoordinator sorgt dafür, dass iCloud-Dateien vor dem Kopieren geladen werden.
        NSFileCoordinator().coordinate(readingItemAt: sourceURL, options: [.withoutChanges], error: &coordinatorError) { readableURL in
            do {
                try fileManager.copyItem(at: readableURL, to: destination)
            } catch {
                copyError = error
            }
        }
        if coordinatorError != nil || copyError != nil {
            try? fileManager.removeItem(at: directory)
            let nsError: NSError? = copyError.map { $0 as NSError } ?? coordinatorError
            if nsError?.domain == NSCocoaErrorDomain,
               [NSFileReadNoPermissionError, NSFileReadNoSuchFileError].contains(nsError?.code ?? 0) {
                throw AudioEditorError.accessDenied
            }
            throw AudioEditorError.copyFailed
        }

        do {
            return try validate(fileAt: destination, displayName: fileName)
        } catch {
            try? fileManager.removeItem(at: directory)
            throw error
        }
    }

    /// Prüft, ob sich die Datei mit AVAudioFile öffnen und dekodieren lässt.
    static func validate(fileAt url: URL, displayName: String) throws -> AudioDocument {
        let ext = url.pathExtension.lowercased()
        let file: AVAudioFile
        do {
            file = try AVAudioFile(forReading: url)
        } catch {
            if supportedExtensions.contains(ext) {
                throw AudioEditorError.unreadable(fileName: displayName)
            }
            throw AudioEditorError.unsupportedFormat(fileExtension: ext)
        }

        let format = file.processingFormat
        guard format.sampleRate > 0, format.channelCount > 0 else {
            throw AudioEditorError.unreadable(fileName: displayName)
        }
        guard file.length > 0 else { throw AudioEditorError.emptyFile }
        guard format.channelCount <= 2 else {
            throw AudioEditorError.tooManyChannels(Int(format.channelCount))
        }

        // Stichproben am Anfang und in der Mitte müssen dekodierbar sein.
        try probe(file, atFrame: 0, displayName: displayName)
        try probe(file, atFrame: file.length / 2, displayName: displayName)

        return AudioDocument(
            url: url,
            fileName: displayName,
            duration: Double(file.length) / format.sampleRate,
            sampleRate: format.sampleRate,
            channelCount: Int(format.channelCount),
            frameCount: file.length,
            formatName: formatName(forExtension: ext)
        )
    }

    private static func probe(_ file: AVAudioFile, atFrame frame: AVAudioFramePosition, displayName: String) throws {
        let capacity: AVAudioFrameCount = 4096
        guard let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: capacity) else {
            throw AudioEditorError.unreadable(fileName: displayName)
        }
        do {
            file.framePosition = frame
            let remaining = AVAudioFrameCount(clamping: max(0, file.length - frame))
            try file.read(into: buffer, frameCount: min(capacity, remaining))
        } catch {
            throw AudioEditorError.unreadable(fileName: displayName)
        }
        guard buffer.frameLength > 0 else {
            throw AudioEditorError.unreadable(fileName: displayName)
        }
    }

    static func formatName(forExtension ext: String) -> String {
        switch ext {
        case "mp3": "MP3"
        case "m4a", "mp4": "M4A"
        case "aac": "AAC"
        case "wav", "wave": "WAV"
        case "aif", "aiff", "aifc": "AIFF"
        case "flac": "FLAC"
        case "caf": "CAF"
        default: ext.uppercased()
        }
    }

    /// Entfernt die Sandbox-Kopie eines Dokuments.
    static func discard(_ document: AudioDocument) {
        try? FileManager.default.removeItem(at: document.url.deletingLastPathComponent())
    }

    /// Entfernt alle Import-Kopien (z. B. beim App-Start).
    static func cleanUpAll(importRoot: URL = AudioImporter.importRoot) {
        try? FileManager.default.removeItem(at: importRoot)
    }
}
