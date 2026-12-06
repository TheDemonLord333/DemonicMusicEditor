//
//  TransportView.swift
//  DemonicMusicEditor
//

import SwiftUI

/// Play/Pause und A/B-Umschalter „Original / Bearbeitet“.
struct TransportView: View {
    @Bindable var model: EditorViewModel

    var body: some View {
        HStack(spacing: 16) {
            Button {
                model.togglePlayback()
            } label: {
                Image(systemName: model.isPlaying ? "pause.fill" : "play.fill")
                    .font(.system(size: 26, weight: .bold))
                    .foregroundStyle(Color.black)
                    .frame(width: 64, height: 64)
                    .background(Theme.neonGreen, in: Circle())
                    .shadow(color: Theme.neonGreen.opacity(0.7), radius: model.isPlaying ? 14 : 6)
            }
            .buttonStyle(.plain)
            .disabled(model.document == nil)
            .opacity(model.document == nil ? 0.4 : 1)
            .accessibilityLabel(model.isPlaying ? "Pause" : "Abspielen")
            .accessibilityIdentifier("playPauseButton")

            VStack(alignment: .leading, spacing: 6) {
                Text("Vorschau")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Theme.textSecondary)
                HStack(spacing: 0) {
                    ForEach(PlaybackVariant.allCases) { variant in
                        let selected = model.variant == variant
                        Button {
                            model.variant = variant
                        } label: {
                            Text(variant.title)
                                .font(.subheadline.weight(.semibold))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 10)
                                .foregroundStyle(selected ? Color.black : Theme.textPrimary)
                                .background(selected ? Theme.neonGreen : Color.clear, in: Capsule())
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(selected ? .isSelected : [])
                        .accessibilityIdentifier("variant_\(variant.rawValue)")
                    }
                }
                .padding(3)
                .background(Color.white.opacity(0.08), in: Capsule())
                .overlay(Capsule().stroke(Theme.cardStroke, lineWidth: 1))
            }
        }
        .card()
    }
}
