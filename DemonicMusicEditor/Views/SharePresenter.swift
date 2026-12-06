//
//  SharePresenter.swift
//  DemonicMusicEditor
//
//  Präsentiert den iOS-Teilen-Dialog (UIActivityViewController) direkt über UIKit.
//  Der Completion-Handler wird erst aufgerufen, wenn der Dialog die Datei nicht mehr benötigt.
//

import SwiftUI
import UIKit

enum SharePresenter {
    static func present(fileURL: URL, completion: @escaping @MainActor () -> Void) {
        guard let presenter = topViewController() else {
            completion()
            return
        }
        let controller = UIActivityViewController(activityItems: [fileURL], applicationActivities: nil)
        controller.completionWithItemsHandler = { _, _, _, _ in
            Task { @MainActor in completion() }
        }
        if let popover = controller.popoverPresentationController {
            popover.sourceView = presenter.view
            popover.sourceRect = CGRect(x: presenter.view.bounds.midX, y: presenter.view.bounds.midY,
                                        width: 0, height: 0)
            popover.permittedArrowDirections = []
        }
        presenter.present(controller, animated: true)
    }

    private static func topViewController() -> UIViewController? {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let window = scenes.flatMap(\.windows).first(where: \.isKeyWindow) ?? scenes.first?.windows.first
        var top = window?.rootViewController
        while let presented = top?.presentedViewController {
            top = presented
        }
        return top
    }
}
