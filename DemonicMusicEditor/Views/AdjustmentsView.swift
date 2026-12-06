//
//  AdjustmentsView.swift
//  DemonicMusicEditor
//

import SwiftUI

/// Regler „Tempo“ und „Tonhöhe“ sowie „Zurücksetzen“.
struct AdjustmentsView: View {
    @Bindable var model: EditorViewModel

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            // Tempo: logarithmische Skala, damit 100 % in der Mitte liegt (25 % … 400 %).
            ParameterRow(title: "Tempo",
                         valueText: TimeFormatting.tempoLabel(model.settings.tempoPercent),
                         minLabel: "25 %", midLabel: "100 %", maxLabel: "400 %",
                         decrement: { model.settings.tempoPercent = (model.settings.tempoPercent - 1).rounded() },
                         increment: { model.settings.tempoPercent = (model.settings.tempoPercent + 1).rounded() }) {
                Slider(value: tempoSliderBinding, in: -2...2)
                    .accessibilityLabel("Tempo")
                    .accessibilityValue(TimeFormatting.tempoLabel(model.settings.tempoPercent))
                    .accessibilityIdentifier("tempoSlider")
                    .tint(Theme.neonGreen)
            }

            ParameterRow(title: "Tonhöhe",
                         valueText: TimeFormatting.pitchLabel(model.settings.semitones),
                         minLabel: "−12", midLabel: "0", maxLabel: "+12",
                         decrement: { model.settings.semitones -= 1 },
                         increment: { model.settings.semitones += 1 }) {
                Slider(value: $model.settings.semitones, in: EditSettings.pitchRange, step: 1)
                    .accessibilityLabel("Tonhöhe")
                    .accessibilityValue(TimeFormatting.pitchLabel(model.settings.semitones))
                    .accessibilityIdentifier("pitchSlider")
                    .tint(Theme.neonGreen)
            }

            HStack {
                if model.variant == .original && !model.settings.isNeutral {
                    Label("Vorschau zeigt das Original", systemImage: "info.circle")
                        .font(.caption)
                        .foregroundStyle(Theme.textSecondary)
                }
                Spacer()
                Button {
                    model.resetSettings()
                } label: {
                    Label("Zurücksetzen", systemImage: "arrow.counterclockwise")
                        .font(.subheadline.weight(.semibold))
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                        .foregroundStyle(Theme.violet)
                        .overlay(Capsule().stroke(Theme.violet, lineWidth: 1.5))
                }
                .buttonStyle(.plain)
                .disabled(model.settings.isNeutral)
                .opacity(model.settings.isNeutral ? 0.45 : 1)
                .accessibilityIdentifier("resetButton")
            }
        }
        .card()
    }

    /// Slider-Position = log2(Faktor); Werte werden auf ganze Prozent gerundet.
    private var tempoSliderBinding: Binding<Double> {
        Binding(
            get: { log2(model.settings.tempoFactor) },
            set: { model.settings.tempoPercent = (100 * pow(2, $0)).rounded() }
        )
    }
}

private struct ParameterRow<SliderContent: View>: View {
    let title: String
    let valueText: String
    let minLabel: String
    let midLabel: String
    let maxLabel: String
    let decrement: () -> Void
    let increment: () -> Void
    @ViewBuilder let slider: () -> SliderContent

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(title)
                    .font(.headline)
                    .foregroundStyle(Theme.textPrimary)
                Spacer()
                Text(valueText)
                    .font(.headline.monospacedDigit())
                    .foregroundStyle(Theme.neonGreen)
                    .accessibilityIdentifier("\(title)Value")
            }
            HStack(spacing: 10) {
                stepButton(systemImage: "minus", label: "\(title) verringern", action: decrement)
                slider()
                stepButton(systemImage: "plus", label: "\(title) erhöhen", action: increment)
            }
            HStack {
                Text(minLabel)
                Spacer()
                Text(midLabel)
                Spacer()
                Text(maxLabel)
            }
            .font(.caption2)
            .foregroundStyle(Theme.textSecondary)
            .padding(.horizontal, 40)
        }
    }

    private func stepButton(systemImage: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.system(size: 13, weight: .bold))
                .frame(width: 30, height: 30)
                .foregroundStyle(Theme.textPrimary)
                .background(Color.white.opacity(0.1), in: Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}
