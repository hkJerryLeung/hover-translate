import SwiftUI
import AppKit

@main
struct HoverTranslateApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var appDelegate
    
    var body: some Scene {
        Settings {
            SettingsView()
                .environmentObject(appDelegate.translationCoordinator)
        }
        
        // Pausing translation must leave Settings and the resume action reachable.
        MenuBarExtra {
            MenuBarView()
                .environmentObject(appDelegate.translationCoordinator)
        } label: {
            Image(systemName: "text.bubble.fill")
        }
        .menuBarExtraStyle(.menu)
    }
}

// MARK: - Menu Bar View
struct MenuBarView: View {
    @EnvironmentObject var coordinator: TranslationCoordinator
    
    var body: some View {
        Button(action: { coordinator.toggle() }) {
            HStack {
                Image(systemName: coordinator.isActive ? "checkmark.circle.fill" : "circle")
                Text(coordinator.isActive ? "暫停翻譯" : (coordinator.isEnabled ? "繼續翻譯" : "啟用翻譯"))
            }
        }
        .keyboardShortcut("t", modifiers: [.command, .option])
        
        Divider()
        
        SettingsLink {
            Text("設定...")
        }
        .keyboardShortcut(",", modifiers: .command)
        
        Divider()
        
        Button("退出") {
            NSApplication.shared.terminate(nil)
        }
        .keyboardShortcut("q")
    }
}
