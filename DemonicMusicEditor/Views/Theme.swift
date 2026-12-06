//
//  Theme.swift
//  DemonicMusicEditor
//
//  Farben passend zum App-Icon: schwarzvioletter Hintergrund,
//  leuchtendes Violett als Hauptakzent, Neongrün für Wellenform und aktive Elemente.
//

import SwiftUI

enum Theme {
    static let backgroundTop = Color(red: 0.03, green: 0.00, blue: 0.07)
    static let backgroundBottom = Color(red: 0.11, green: 0.02, blue: 0.20)
    static let violet = Color(red: 0.71, green: 0.36, blue: 1.00)
    static let violetDeep = Color(red: 0.45, green: 0.12, blue: 0.78)
    static let neonGreen = Color(red: 0.55, green: 1.00, blue: 0.18)
    static let card = Color.white.opacity(0.06)
    static let cardStroke = Theme.violet.opacity(0.35)
    static let textPrimary = Color.white
    static let textSecondary = Color.white.opacity(0.72)

    static var background: LinearGradient {
        LinearGradient(colors: [backgroundTop, backgroundBottom], startPoint: .top, endPoint: .bottom)
    }

    static var exportGradient: LinearGradient {
        LinearGradient(colors: [violet, violetDeep], startPoint: .leading, endPoint: .trailing)
    }
}

/// Einheitliche Karte für die Bereiche des Hauptbildschirms.
struct CardModifier: ViewModifier {
    func body(content: Content) -> some View {
        content
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.card, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .stroke(Theme.cardStroke, lineWidth: 1)
            )
    }
}

extension View {
    func card() -> some View { modifier(CardModifier()) }
}
