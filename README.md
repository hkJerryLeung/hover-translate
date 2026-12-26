# HoverTranslate

HoverTranslate is a lightweight, native macOS menu bar application that provides instant, seamless translation right where your mouse is. Simply hover over text or select it, and HoverTranslate will instantly recognize and translate it for you—no need to switch between apps or interrupt your workflow.

## 🌟 Features

- **Hover to Translate**: Point your mouse at any word on the screen, and HoverTranslate will use OCR to instantly recognize and translate it.
- **Selection Translation**: Select any text (sentences, paragraphs), and get an instant translation popup.
- **Text-to-Speech (TTS)**: Hold down the `Option (⌥)` key to hear the pronunciation of the recognized or selected text.
- **Global Hotkey Command**: Quickly toggle the translation feature on or off using `Command + Option + T` (`⌘⌥T`).
- **Native & Lightweight**: Built purely with SwiftUI and native macOS APIs, making it fast and energy-efficient.
- **Menu Bar Integration**: Open Settings or pause and resume translation from the speech bubble in the menu bar.

## 📋 Requirements

- **macOS 15.0 (Sequoia) or later**
- Xcode 16.0+ (For building the project)

## 🚀 Installation & Build

1. Clone this repository:
   ```bash
   git clone https://github.com/hkJerryLeung/hover-translate.git
   ```
2. Open the project folder in Xcode.
   - The project is built using Swift Package Manager (SPM). Look for the `Package.swift` file.
3. Select your local Mac as the build destination.
4. Press `Cmd + R` (`⌘R`) to build and run the application.

## ⚙️ Permissions

HoverTranslate requests missing permissions the first time translation is enabled. With translation disabled in Settings, launch does not ask for screen or selection access.

1. **Screen Recording**: Required for the OCR (Optical Character Recognition) engine to capture the words under your mouse cursor.
   - *System Settings* → *Privacy & Security* → *Screen Recording*
2. **Accessibility**: Required to detect and read the text you have highlighted/selected across different applications.
   - *System Settings* → *Privacy & Security* → *Accessibility*

*Note: HoverTranslate processes OCR and reads selected text entirely on-device.*

## 📖 Usage

1. Open the app. You will see a `chat bubble` icon in your macOS menu bar.
2. When translation is running, the first menu item reads **暫停翻譯**. Choose **繼續翻譯** to resume after a pause, or **啟用翻譯** after disabling it in Settings.
3. **Translating Single Words**: Rest the pointer on a word. Its popup lets clicks pass through to the app underneath.
4. **Translating Sentences**: Highlight a passage. The panel shows a short preview of the source and the full translation. Scroll inside the panel to read a long result. A new result starts at the top.
5. **Speech/Pronunciation**: Hold `Option (⌥)` by itself to hear the current word or selected text. Releasing the key, starting a shortcut or pausing stops speech.
6. **Pause and resume**: Press `Command + Option + T` (`⌘⌥T`) to pause or resume. A pause lasts until you resume or quit the app. To stay disabled on future launches, turn off **啟用** under **設定 → 一般**. Using the shortcut when disabled turns that switch back on.

Under **設定 → 進階**, adjust the OCR area in screen points (default 400 × 120) and the check interval (default 0.2 seconds). Changes apply to the running translator and persist across launches. Shorter intervals check selections more often. Vision uses automatic language detection and the display’s native detail up to 2× without enlarging the capture area. An unchanged pointer does not trigger continuous OCR. After a scroll, click, display or app change, HoverTranslate checks the new content even if the pointer stayed in place.

## Translation and privacy

Vision recognizes words locally. Screenshots stay on the Mac. While translation is active, the selected text or recognized word is sent to Google Translate over HTTPS. The app waits for a mouse drag to finish and checks for a newer selection before sending a recognized word. Changing the target language translates the current text again.

HoverTranslate skips translation while macOS reports secure input, or when Accessibility identifies a secure text field in focus or under the pointer during a hover check. Some apps do not expose these indicators. Without Accessibility access, hover translation can still run but cannot check the field's role. Pause before opening sensitive material.

The app uses an ephemeral HTTPS session, refuses redirects and holds at most 300 translations with a combined text payload of 1 MiB in memory. Pausing cancels pending requests, hides the overlay and clears the translation cache and capture filter. It cannot recall requests that have already reached Google.

Long selections are split into sequential requests at paragraph, sentence, word or character boundaries. Context can change across a split. Selections over 24 KiB of UTF-8 text are declined locally to avoid submitting whole documents accidentally. Select a smaller passage to continue. The app also declines a single combined character too large to encode in one request. A failed request or malformed fragment discards the partial result.

## Testing

Run `swift test -Xswiftc -strict-concurrency=complete -Xswiftc -warnings-as-errors` from a Mac with full Xcode. Repeat with `-c release` to exercise the optimized build. The tests use simulated key events, permissions, pointer input, speech and translation responses. Vision reads generated English and Traditional Chinese controls. No screen capture or Accessibility permission is needed.

Vision work runs serially in a separate Swift actor. A text selection can still take priority during an expensive first model load. An in-progress native request can finish locally after cancellation. Its output is discarded before use.

To try the SwiftUI controls with isolated preferences and export synthetic previews, run the following in a graphical macOS session. Each run needs a new, private directory. The test sends events only to its own test window.

```bash
export HT_TEST_RENDER_DIR="$(mktemp -d)"
swift test -Xswiftc -warnings-as-errors --filter HostedViewTests
printf '%s\n' "$HT_TEST_RENDER_DIR"
```

## 🛠️ Architecture / Technologies

- **SwiftUI**: Modern, declarative UI framework for the menu bar and overlay panels.
- **Vision Framework / ScreenCaptureKit**: Used for real-time Optical Character Recognition (OCR) around the mouse cursor.
- **AVFoundation**: Powers the Text-to-Speech (TTS) engine.
- **Accessibility APIs**: To read currently selected text buffer from the active application.

## 📄 License

This project is open-source. Please refer to the [LICENSE](LICENSE) file for more details.
