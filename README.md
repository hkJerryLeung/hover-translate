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

To work its magic, HoverTranslate requires certain system permissions on its first launch:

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
5. **Speech/Pronunciation**: Hold `Option (⌥)` while hovering over or selecting text to hear it spoken aloud.
6. **Pause and resume**: Press `Command + Option + T` (`⌘⌥T`) to pause or resume. A pause lasts until you resume or quit the app. To stay disabled on future launches, turn off **啟用** under **設定 → 一般**. Using the shortcut when disabled turns that switch back on.

Under **設定 → 進階**, adjust the OCR area in screen points (default 400 × 120) and the check interval (default 0.2 seconds). Changes apply to the running translator and persist across launches. Shorter intervals check selections more often. An unchanged pointer does not trigger continuous OCR.

## Translation and privacy

The app uses Accessibility to read a selection and Vision to recognize a word near the pointer. Screenshots stay on the Mac. While translation is active, the selected text or recognized word is sent to Google Translate over HTTPS. Avoid enabling translation over sensitive material. Changing the target language translates the current text again. Pausing cancels pending requests, hides the overlay and clears the in-memory translation cache. It cannot recall requests that already reached the service.

## Testing

Run `swift test -Xswiftc -warnings-as-errors` from a Mac with full Xcode. The tests exercise the request format, language changes, cancellation, multi-display coordinates and repeated words. Vision runs on generated text. The tests use fake translation responses and do not need screen capture or Accessibility permissions.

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
