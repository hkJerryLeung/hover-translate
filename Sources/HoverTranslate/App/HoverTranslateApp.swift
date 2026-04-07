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
        
        MenuBarExtra(
            isInserted: Binding(
                get: { appDelegate.translationCoordinator.isActive },
                set: { newValue in
                    if newValue {
                        appDelegate.translationCoordinator.activate()
                    } else {
                        appDelegate.translationCoordinator.deactivate()
                    }
                }
            )
        ) {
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
                Text(coordinator.isActive ? "翻譯中" : "已關閉")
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
