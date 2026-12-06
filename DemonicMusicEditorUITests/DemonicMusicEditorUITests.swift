//
//  DemonicMusicEditorUITests.swift
//  DemonicMusicEditorUITests
//

import XCTest

final class DemonicMusicEditorUITests: XCTestCase {

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    /// Hauptbildschirm zeigt alle Bedienelemente in deutscher Sprache.
    @MainActor
    func testMainScreenShowsControls() throws {
        let app = XCUIApplication()
        app.launch()

        XCTAssertTrue(app.staticTexts["Keine Datei geöffnet"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["openFileButton"].exists)
        XCTAssertTrue(app.buttons["playPauseButton"].exists)
        XCTAssertTrue(app.buttons["variant_original"].exists)
        XCTAssertTrue(app.buttons["variant_edited"].exists)
        XCTAssertTrue(app.sliders["tempoSlider"].exists)
        XCTAssertTrue(app.sliders["pitchSlider"].exists)
        XCTAssertTrue(app.buttons["resetButton"].exists)
        XCTAssertTrue(app.buttons["exportButton"].exists)
        // Ohne Datei ist der Export deaktiviert.
        XCTAssertFalse(app.buttons["exportButton"].isEnabled)
    }

    /// „Datei öffnen“ öffnet den iOS-Dateiauswahldialog.
    @MainActor
    func testOpenFileShowsDocumentPicker() throws {
        let app = XCUIApplication()
        app.launch()
        app.buttons["openFileButton"].tap()
        // Der Dateiauswahldialog ist ein Systemdialog; er erscheint als eigenes Fenster/Navigationsleiste.
        let appeared = app.navigationBars.firstMatch.waitForExistence(timeout: 5)
            || app.buttons["Abbrechen"].waitForExistence(timeout: 2)
            || app.buttons["Cancel"].waitForExistence(timeout: 2)
        XCTAssertTrue(appeared)
    }

    @MainActor
    func testLaunchPerformance() throws {
        measure(metrics: [XCTApplicationLaunchMetric()]) {
            XCUIApplication().launch()
        }
    }
}
