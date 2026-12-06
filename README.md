# Demonic Music Editor

Native iPhone-App (Swift, SwiftUI, AVFoundation) zum Ändern von **Tempo** und **Tonhöhe**
einer einzelnen Audiodatei – unabhängig voneinander und vollständig lokal auf dem iPhone.

## Start in Xcode

1. `DemonicMusicEditor.xcodeproj` in Xcode (26.x) öffnen.
2. Schema **DemonicMusicEditor** und ein iPhone-Gerät oder einen iPhone-Simulator wählen.
3. Für ein echtes iPhone unter *Signing & Capabilities* das eigene Team wählen.
4. **⌘R** startet die App, **⌘U** führt Unit- und UI-Tests aus.

Kommandozeile:

```sh
xcodebuild -project DemonicMusicEditor.xcodeproj -scheme DemonicMusicEditor \
  -destination 'platform=iOS Simulator,name=iPhone 17' test
```

Testdateien zum manuellen Ausprobieren (10 s, 440 Hz) liegen in `TestAudio/`
(WAV, AIFF, M4A, MP3, FLAC). Im Simulator per Drag & Drop in die Dateien-App ziehen.

## Funktionen

| Bereich | Umsetzung |
|---|---|
| Import | „Datei öffnen“ → iOS-Dateiauswahl (lokal, iCloud Drive). Security-Scoped URL + `NSFileCoordinator`, Kopie in `tmp/Import/<UUID>/`. Dekodierprüfung (Anfang + Mitte). Deutsche Fehlermeldungen. |
| Formate (Import) | MP3, M4A/AAC, WAV, AIFF; FLAC und CAF, sofern AVAudioFile sie dekodieren kann. Mono/Stereo. |
| Wellenform | Blockweise (64 k Frames) im Hintergrund berechnet; Tippen/Ziehen springt zur Stelle. |
| Vorschau | `AVAudioEngine` → `AVAudioPlayerNode` → `AVAudioUnitTimePitch`. Regler wirken live. |
| Tempo | 25 % … 400 % (Faktor = % / 100), logarithmischer Regler, 100 % in der Mitte. |
| Tonhöhe | −12 … +12 Halbtöne (1 Halbton = 100 Cent). |
| A/B | „Original / Bearbeitet“ – Position wird in Quell-Frames geführt, dieselbe Stelle bleibt hörbar. |
| Export | WAV (16-Bit PCM), M4A (AAC), AIFF (16-Bit PCM). Separate Offline-Engine mit demselben `AudioGraph`. Fortschritt, Abbrechen, Aufräumen, iOS-Teilen-Dialog. |
| MP3-Export | Nicht angeboten: iOS enthält keinen MP3-Encoder, und es ist keiner integriert/getestet. |

## Architektur

```
DemonicMusicEditor/
  Model/        EditSettings, ExportFormat, AudioDocument, AudioEditorError, TimeFormatting
  Audio/        AudioImporter, WaveformGenerator, AudioGraph (gemeinsame Kette),
                PreviewPlayer (Echtzeit), OfflineExporter (Offline-Rendering)
  ViewModel/    EditorViewModel (verbindet UI, Wiedergabe, Export)
  Views/        ContentView, TransportView, AdjustmentsView, ExportSheet, SharePresenter, Theme
DemonicMusicEditorTests/   Swift-Testing-Tests inkl. Abnahme, Fixtures (MP3/FLAC)
DemonicMusicEditorUITests/ UI-Tests (Hauptbildschirm, Dateiauswahl)
Tools/analyze_audio.py     Misst Dauer/Grundfrequenz exportierter WAV-Dateien
```

### Export-Ablauf

1. Reglerwerte werden beim Start erfasst (`ExportRequest`).
2. Offline-Rendering (`enableManualRenderingMode(.offline)`) blockweise in eine temporäre Float-CAF.
3. Die Verzögerung des Time-Pitch-Moduls am Anfang wird entfernt; die Länge wird auf
   Quelllänge ÷ Tempo-Faktor zugeschnitten (Nachklang max. 0,25 s) – das Ende ist vollständig,
   es wird keine Stille angehängt.
4. Blockweises Schreiben ins Zielformat; bei Abbruch/Fehler wird das Arbeitsverzeichnis gelöscht.
5. Die fertige Datei bleibt bis zum Schließen des Teilen-Dialogs erhalten und wird danach gelöscht.

## Abnahme

`ExportAcceptanceTests` erzeugt einen 10-s-WAV-Testton (440 Hz) und misst die exportierten WAV-Dateien.
Toleranz: **±2 %** für Dauer und Grundfrequenz (Autokorrelation, 0,5 s aus der Dateimitte).

| Tempo | Tonhöhe | Erwartet |
|---|---|---|
| 25 % | 0 | ≈ 40 s / 440 Hz |
| 50 % | 0 | ≈ 20 s / 440 Hz |
| 100 % | 0 | ≈ 10 s / 440 Hz |
| 100 % | +12 | ≈ 10 s / 880 Hz |
| 200 % | +12 | ≈ 5 s / 880 Hz |
| 400 % | 0 | ≈ 2,5 s / 440 Hz |

Weitere Tests: Vorschau bei 25 %/400 % (Offline-Rendermodus derselben Engine-Kette),
Springen, A/B-Wechsel bei geändertem Tempo, Import von WAV/AIFF/M4A/CAF/MP3/FLAC,
beschädigte/nicht unterstützte Dateien, Abbruch ohne Restdateien, Wiederöffnen von WAV/M4A/AIFF.
