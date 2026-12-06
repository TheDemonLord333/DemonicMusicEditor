//
//  ExportSheet.swift
//  DemonicMusicEditor
//
//  Dateiname und Format wählen, Fortschritt anzeigen, abbrechen,
//  danach den iOS-Teilen-Dialog öffnen.
//

import SwiftUI

struct ExportSheet: View {
    let model: EditorViewModel
    @Environment(\.dismiss) private var dismiss
    @State private var fileName = ""
    @State private var format: ExportFormat = .wav
    @State private var isSharing = false

    var body: some View {
        NavigationStack {
            ZStack {
                Theme.background.ignoresSafeArea()
                Form {
                    Section("Datei") {
                        TextField("Dateiname", text: $fileName)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .accessibilityIdentifier("exportFileNameField")
                        Picker("Format", selection: $format) {
                            ForEach(ExportFormat.allCases) { format in
                                Text(format.displayName).tag(format)
                            }
                        }
                        .accessibilityIdentifier("exportFormatPicker")
                        if let name = format.sanitizedFileName(fileName) {
                            LabeledContent("Ergebnis", value: name)
                                .foregroundStyle(Theme.textSecondary)
                        }
                    }
                    .listRowBackground(Theme.card)

                    Section("Bearbeitung") {
                        LabeledContent("Tempo", value: TimeFormatting.tempoLabel(model.settings.tempoPercent))
                        LabeledContent("Tonhöhe", value: TimeFormatting.pitchLabel(model.settings.semitones))
                        LabeledContent("Dauer", value: TimeFormatting.string(from: model.editedDuration))
                    }
                    .listRowBackground(Theme.card)

                    Section {
                        exportControls
                    } footer: {
                        Text("Die Audioverarbeitung erfolgt vollständig auf diesem iPhone. Die Quelldatei bleibt unverändert.")
                    }
                    .listRowBackground(Theme.card)
                }
                .scrollContentBackground(.hidden)
            }
            .navigationTitle("Exportieren")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Schließen") { close() }
                        .disabled(isSharing)
                }
            }
        }
        .preferredColorScheme(.dark)
        .tint(Theme.violet)
        .interactiveDismissDisabled(model.isExporting || isSharing)
        .onAppear {
            if fileName.isEmpty { fileName = model.defaultExportName() }
        }
        .onChange(of: model.exportPhase) { _, phase in
            if case .finished(let url) = phase, !isSharing {
                share(url)
            }
        }
    }

    @ViewBuilder
    private var exportControls: some View {
        switch model.exportPhase {
        case .idle:
            Button {
                model.startExport(fileName: fileName, format: format)
            } label: {
                Label("Export starten", systemImage: "waveform.badge.plus")
                    .font(.headline)
                    .frame(maxWidth: .infinity)
            }
            .disabled(format.sanitizedFileName(fileName) == nil || model.document == nil)
            .accessibilityIdentifier("startExportButton")
        case .running(let progress):
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text("Wird gerendert …")
                    Spacer()
                    Text("\(Int((progress * 100).rounded())) %").monospacedDigit()
                }
                ProgressView(value: progress)
                    .tint(Theme.neonGreen)
                Button(role: .destructive) {
                    model.cancelExport()
                } label: {
                    Text("Abbrechen").frame(maxWidth: .infinity)
                }
                .accessibilityIdentifier("cancelExportButton")
            }
        case .finished(let url):
            Button {
                share(url)
            } label: {
                Label("Teilen / Sichern", systemImage: "square.and.arrow.up")
                    .frame(maxWidth: .infinity)
            }
            .disabled(isSharing)
        }
    }

    private func share(_ url: URL) {
        isSharing = true
        SharePresenter.present(fileURL: url) {
            isSharing = false
            // Der Teilen-Dialog ist fertig – temporäre Datei jetzt entfernen.
            model.finishSharing()
            dismiss()
        }
    }

    private func close() {
        if model.isExporting { model.cancelExport() }
        if case .finished = model.exportPhase { model.finishSharing() }
        dismiss()
    }
}
