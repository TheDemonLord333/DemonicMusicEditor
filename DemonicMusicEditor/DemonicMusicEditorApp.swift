//
//  DemonicMusicEditorApp.swift
//  DemonicMusicEditor
//
//  Created by David Martens on 06.12.26.
//

import SwiftUI

@main
struct DemonicMusicEditorApp: App {
    init() {
        // Reste früherer Sitzungen (Import-Kopien, nicht geteilte Exporte) entfernen.
        AudioImporter.cleanUpAll()
        OfflineExporter.cleanUpAll()
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
        }
    }
}
