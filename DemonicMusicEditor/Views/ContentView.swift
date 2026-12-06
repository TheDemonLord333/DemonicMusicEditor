//
//  ContentView.swift
//  DemonicMusicEditor
//
//  Hauptbildschirm (von oben nach unten):
//  Datei · Wellenform · Wiedergabe + A/B · Regler · Exportieren
//

import SwiftUI

struct ContentView: View {
    @State private var model = EditorViewModel()
    @State private var showImporter = false
    @State private var showExport = false

    var body: some View {
        ZStack {
            Theme.background.ignoresSafeArea()

            ScrollView {
                VStack(spacing: 18) {
                    FileHeaderView(model: model) { showImporter = true }
                    WaveformSection(model: model)
                    TransportView(model: model)
                    AdjustmentsView(model: model)
                    exportButton
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
            }
            .scrollIndicators(.hidden)

            if model.isLoading {
                loadingOverlay
            }
        }
        .preferredColorScheme(.dark)
        .tint(Theme.violet)
        .fileImporter(isPresented: $showImporter,
                      allowedContentTypes: AudioImporter.allowedContentTypes,
                      allowsMultipleSelection: false) { result in
            switch result {
            case .success(let urls):
                if let url = urls.first { model.importAudio(from: url) }
            case .failure(let error):
                model.errorMessage = "Die Datei konnte nicht ausgewählt werden: \(error.localizedDescription)"
            }
        }
        .sheet(isPresented: $showExport) {
            ExportSheet(model: model)
        }
        .alert("Fehler", isPresented: errorBinding) {
            Button("OK", role: .cancel) { model.errorMessage = nil }
        } message: {
            Text(model.errorMessage ?? "")
        }
    }

    private var exportButton: some View {
        Button {
            model.pause()
            showExport = true
        } label: {
            Label("Exportieren", systemImage: "square.and.arrow.up")
                .font(.title3.weight(.bold))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 16)
                .foregroundStyle(.white)
                .background(Theme.exportGradient, in: Capsule())
                .shadow(color: Theme.violet.opacity(0.6), radius: 14)
        }
        .buttonStyle(.plain)
        .disabled(model.document == nil)
        .opacity(model.document == nil ? 0.4 : 1)
        .accessibilityIdentifier("exportButton")
        .padding(.top, 4)
    }

    private var loadingOverlay: some View {
        ZStack {
            Color.black.opacity(0.55).ignoresSafeArea()
            VStack(spacing: 12) {
                ProgressView().controlSize(.large).tint(Theme.neonGreen)
                Text("Datei wird geprüft …").foregroundStyle(Theme.textPrimary)
            }
            .padding(24)
            .background(Theme.backgroundBottom, in: RoundedRectangle(cornerRadius: 16))
        }
    }

    private var errorBinding: Binding<Bool> {
        Binding(get: { model.errorMessage != nil },
                set: { if !$0 { model.errorMessage = nil } })
    }
}

// MARK: - Datei

struct FileHeaderView: View {
    let model: EditorViewModel
    let openAction: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Demonic Music Editor")
                .font(.caption.weight(.semibold))
                .textCase(.uppercase)
                .foregroundStyle(Theme.violet)
            HStack(alignment: .center, spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(model.document?.fileName ?? "Keine Datei geöffnet")
                        .font(.headline)
                        .foregroundStyle(Theme.textPrimary)
                        .lineLimit(2)
                        .accessibilityIdentifier("fileNameLabel")
                    if let document = model.document {
                        Text("\(document.formatName) · \(TimeFormatting.string(from: document.duration)) · \(Int(document.sampleRate)) Hz")
                            .font(.subheadline)
                            .foregroundStyle(Theme.textSecondary)
                    } else {
                        Text("MP3, M4A/AAC, WAV, AIFF oder FLAC")
                            .font(.subheadline)
                            .foregroundStyle(Theme.textSecondary)
                    }
                }
                Spacer(minLength: 8)
                Button(action: openAction) {
                    Label("Datei öffnen", systemImage: "folder")
                        .font(.subheadline.weight(.semibold))
                        .padding(.horizontal, 14)
                        .padding(.vertical, 10)
                        .foregroundStyle(.white)
                        .background(Theme.violet.opacity(0.85), in: Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("openFileButton")
            }
        }
        .card()
    }
}

// MARK: - Wellenform

struct WaveformSection: View {
    let model: EditorViewModel

    var body: some View {
        VStack(spacing: 8) {
            ZStack {
                if model.document == nil {
                    Text("Öffne eine Audiodatei, um die Wellenform zu sehen.")
                        .font(.subheadline)
                        .foregroundStyle(Theme.textSecondary)
                        .multilineTextAlignment(.center)
                } else if model.waveform.isEmpty && !model.isComputingWaveform {
                    Text("Wellenform nicht verfügbar – Wiedergabe und Export funktionieren trotzdem.")
                        .font(.subheadline)
                        .foregroundStyle(Theme.textSecondary)
                        .multilineTextAlignment(.center)
                } else if model.waveform.isEmpty {
                    ProgressView("Wellenform wird berechnet …")
                        .tint(Theme.neonGreen)
                        .foregroundStyle(Theme.textSecondary)
                } else {
                    WaveformView(peaks: model.waveform, progress: model.progressFraction) { fraction in
                        model.seek(toFraction: fraction)
                    }
                    .accessibilityElement()
                    .accessibilityLabel("Wellenform")
                    .accessibilityValue("\(TimeFormatting.string(from: model.currentTime)) von \(TimeFormatting.string(from: model.duration))")
                    .accessibilityAdjustableAction { direction in
                        let step: TimeInterval = 5
                        switch direction {
                        case .increment: model.seek(to: model.currentTime + step)
                        case .decrement: model.seek(to: model.currentTime - step)
                        @unknown default: break
                        }
                    }
                    .accessibilityIdentifier("waveform")
                }
            }
            .frame(height: 130)

            HStack {
                Text(TimeFormatting.string(from: model.currentTime))
                    .accessibilityIdentifier("currentTimeLabel")
                Spacer()
                if model.document != nil, model.settings.tempoPercent != 100 {
                    Text("Bearbeitet: \(TimeFormatting.string(from: model.editedDuration))")
                        .foregroundStyle(Theme.violet)
                }
                Spacer()
                Text(TimeFormatting.string(from: model.duration))
            }
            .font(.caption.monospacedDigit())
            .foregroundStyle(Theme.textSecondary)
        }
        .card()
    }
}

struct WaveformView: View {
    let peaks: [Float]
    let progress: Double
    let onSeek: (Double) -> Void

    @State private var dragFraction: Double?

    var body: some View {
        GeometryReader { proxy in
            let width = proxy.size.width
            let shown = dragFraction ?? progress
            Canvas { context, size in
                let barWidth: CGFloat = 2
                let spacing: CGFloat = 1
                let count = max(1, Int(size.width / (barWidth + spacing)))
                let bars = WaveformGenerator.resample(peaks, to: count)
                let midY = size.height / 2
                for (index, value) in bars.enumerated() {
                    let x = CGFloat(index) * (barWidth + spacing)
                    let height = max(2, CGFloat(value) * (size.height - 4))
                    let rect = CGRect(x: x, y: midY - height / 2, width: barWidth, height: height)
                    let played = Double(x) / Double(size.width) <= shown
                    context.fill(Path(roundedRect: rect, cornerRadius: 1),
                                 with: .color(played ? Theme.neonGreen : Theme.neonGreen.opacity(0.32)))
                }
                // Wiedergabeposition
                let playheadX = CGFloat(shown) * size.width
                let line = CGRect(x: playheadX - 1, y: 0, width: 2, height: size.height)
                context.fill(Path(line), with: .color(Theme.violet))
                context.fill(Path(ellipseIn: CGRect(x: playheadX - 5, y: -1, width: 10, height: 10)),
                             with: .color(Theme.violet))
            }
            .shadow(color: Theme.neonGreen.opacity(0.35), radius: 6)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        dragFraction = WaveformGenerator.fraction(forX: value.location.x, width: width)
                    }
                    .onEnded { value in
                        let fraction = WaveformGenerator.fraction(forX: value.location.x, width: width)
                        dragFraction = nil
                        onSeek(fraction)
                    }
            )
        }
    }
}

#Preview {
    ContentView()
}
