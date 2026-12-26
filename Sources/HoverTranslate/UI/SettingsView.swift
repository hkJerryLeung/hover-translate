import SwiftUI

// MARK: - Settings View (WWT Design System)
struct SettingsView: View {
    @EnvironmentObject var coordinator: TranslationCoordinator
    @State private var selectedTab: SettingsTab = .general
    
    enum SettingsTab: String, CaseIterable {
        case general, advanced, about
        
        var icon: String {
            switch self {
            case .general: return "gearshape"
            case .advanced: return "slider.horizontal.3"
            case .about: return "info.circle"
            }
        }
        
        var label: String {
            switch self {
            case .general: return "一般"
            case .advanced: return "進階"
            case .about: return "關於"
            }
        }
    }
    
    var body: some View {
        HStack(spacing: 0) {
            // Sidebar
            sidebar
            
            // Divider
            Rectangle()
                .fill(Color.white.opacity(0.05))
                .frame(width: 1)
            
            // Content area
            ZStack {
                Color.wwtSurface.ignoresSafeArea()
                
                Group {
                    switch selectedTab {
                    case .general:
                        generalContent
                    case .advanced:
                        advancedContent
                    case .about:
                        aboutContent
                    }
                }
                .transition(.opacity.combined(with: .move(edge: .trailing)))
                .animation(.easeOut(duration: WWT.enterDuration), value: selectedTab)
            }
        }
        .frame(width: 480, height: 360)
        .background(Color.wwtSurface)
        .preferredColorScheme(.dark)
    }
    
    // MARK: - Sidebar
    
    private var sidebar: some View {
        VStack(spacing: 2) {
            // App branding
            VStack(spacing: 4) {
                Image(systemName: "character.bubble.fill")
                    .font(.system(size: 22))
                    .foregroundStyle(
                        .linearGradient(
                            colors: [.wwtAccent, .wwtAccent.opacity(0.6)],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                Text("HT")
                    .font(.system(size: 10, weight: .bold, design: .monospaced))
                    .foregroundColor(.wwtTextTertiary)
            }
            .padding(.top, 16)
            .padding(.bottom, 12)
            
            // Nav items
            ForEach(SettingsTab.allCases, id: \.self) { tab in
                sidebarButton(tab: tab)
            }
            
            Spacer()
            
            // Version
            Text("v1.0")
                .font(.system(size: 9, design: .monospaced))
                .foregroundColor(.wwtTextFaint)
                .padding(.bottom, 12)
        }
        .frame(width: 56)
        .background(Color.wwtSurfaceLighter.opacity(0.5))
    }
    
    private func sidebarButton(tab: SettingsTab) -> some View {
        Button(action: { selectedTab = tab }) {
            ZStack {
                // Active background
                if selectedTab == tab {
                    RoundedRectangle(cornerRadius: 8)
                        .fill(Color.white.opacity(0.08))
                }
                
                VStack(spacing: 3) {
                    ZStack {
                        Image(systemName: tab.icon)
                            .font(.system(size: 16, weight: .light))
                            .foregroundColor(selectedTab == tab
                                ? .wwtTextPrimary
                                : .wwtTextSecondary)
                        
                        // Accent dot
                        if selectedTab == tab {
                            Circle()
                                .fill(Color.wwtAccent)
                                .frame(width: 4, height: 4)
                                .offset(x: 12, y: -8)
                        }
                    }
                    
                    Text(tab.label)
                        .font(.system(size: 9, weight: .medium))
                        .foregroundColor(selectedTab == tab
                            ? .wwtTextBody
                            : .wwtTextTertiary)
                }
            }
            .frame(width: 44, height: 44)
        }
        .buttonStyle(.plain)
        .animation(.easeInOut(duration: WWT.hoverDuration), value: selectedTab)
    }
    
    // MARK: - General Content
    
    private var generalContent: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 16) {
                // Section: Status
                sectionLabel("狀態")
                
                HStack {
                    // Status indicator
                    ZStack {
                        Circle()
                            .fill(coordinator.isActive
                                ? Color.wwtAccent.opacity(0.3)
                                : Color.white.opacity(0.05))
                            .frame(width: 28, height: 28)
                        Circle()
                            .fill(coordinator.isActive
                                ? Color.wwtAccent
                                : Color.white.opacity(0.2))
                            .frame(width: 8, height: 8)
                    }
                    
                    VStack(alignment: .leading, spacing: 2) {
                        Text("HoverTranslate")
                            .font(.system(size: 13, weight: .medium))
                            .foregroundColor(.wwtTextPrimary)
                        Text(coordinator.isActive ? "運作中" : (coordinator.isEnabled ? "已暫停" : "已停用"))
                            .font(.system(size: 11))
                            .foregroundColor(.wwtTextTertiary)
                    }
                    
                    Spacer()
                    
                    Toggle("", isOn: $coordinator.isEnabled)
                        .toggleStyle(WwtToggleStyle())
                        .labelsHidden()
                }
                .wwtCard()
                
                // Section: Language
                sectionLabel("翻譯設定")
                
                VStack(spacing: 0) {
                    HStack {
                        Image(systemName: "globe")
                            .font(.system(size: 14))
                            .foregroundColor(.wwtTextSecondary)
                            .frame(width: 20)
                        
                        Text("目標語言")
                            .font(.system(size: 12))
                            .foregroundColor(.wwtTextBody)
                        
                        Spacer()
                        
                        Picker("", selection: $coordinator.targetLanguageCode) {
                            ForEach(LanguageList.supported, id: \.code) { lang in
                                Text("\(lang.flag) \(lang.name)").tag(lang.code)
                            }
                        }
                        .labelsHidden()
                        .frame(width: 140)
                        .tint(.wwtAccent)
                    }
                }
                .wwtCard()
                
                // Usage guide / Shortcuts
                sectionLabel("操作快捷鍵")
                
                VStack(alignment: .leading, spacing: 12) {
                    shortcutRow(icon: "cursorarrow.rays", title: "單字翻譯", shortcut: "游標懸停 + ⌥")
                    shortcutRow(icon: "text.alignleft", title: "段落翻譯", shortcut: "選取文字 + ⌥")
                    shortcutRow(icon: "speaker.wave.2", title: "文字讀音", shortcut: "按住 ⌥")
                    shortcutRow(icon: "power", title: "翻譯開關", shortcut: "⌘ ⌥ T")
                }
                .wwtCard(padding: 14)
            }
            .padding(20)
        }
    }
    
    private func shortcutRow(icon: String, title: String, shortcut: String) -> some View {
        HStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 6)
                    .fill(Color.white.opacity(0.05))
                    .frame(width: 26, height: 26)
                Image(systemName: icon)
                    .font(.system(size: 12))
                    .foregroundColor(.wwtTextSecondary)
            }
            
            Text(title)
                .font(.system(size: 12))
                .foregroundColor(.wwtTextBody)
            
            Spacer()
            
            Text(shortcut)
                .font(.system(size: 11, weight: .medium, design: .monospaced))
                .foregroundColor(.wwtTextSecondary)
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(
                    RoundedRectangle(cornerRadius: 6)
                        .fill(Color.white.opacity(0.06))
                        .overlay(
                            RoundedRectangle(cornerRadius: 6)
                                .stroke(Color.white.opacity(0.08), lineWidth: 1)
                        )
                )
        }
    }
    
    // MARK: - Advanced Content
    
    @AppStorage("captureWidth") private var captureWidth: Double = 400
    @AppStorage("captureHeight") private var captureHeight: Double = 120
    @AppStorage("pollInterval") private var pollInterval: Double = 0.3
    
    private var advancedContent: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 16) {
                sectionLabel("擷取區域大小")
                
                VStack(spacing: 14) {
                    WwtSliderRow(
                        label: "寬度",
                        value: $captureWidth,
                        range: 200...800,
                        step: 50,
                        suffix: "px"
                    )
                    
                    Divider()
                        .background(Color.white.opacity(0.05))
                    
                    WwtSliderRow(
                        label: "高度",
                        value: $captureHeight,
                        range: 60...300,
                        step: 20,
                        suffix: "px"
                    )
                }
                .wwtCard()
                
                sectionLabel("更新頻率")
                
                VStack(spacing: 10) {
                    WwtSliderRow(
                        label: "輪詢間隔",
                        value: $pollInterval,
                        range: 0.1...1.0,
                        step: 0.1,
                        suffix: "s",
                        decimals: 1
                    )
                    
                    HStack(spacing: 6) {
                        Image(systemName: "exclamationmark.triangle")
                            .font(.system(size: 10))
                        Text("更短的間隔 = 更快回應，但更耗 CPU")
                            .font(.system(size: 10))
                    }
                    .foregroundColor(.wwtTextTertiary)
                }
                .wwtCard()
                
                sectionLabel("偵錯")
                
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("擷取大小")
                            .font(.system(size: 11))
                            .foregroundColor(.wwtTextTertiary)
                        Spacer()
                        Text("\(Int(captureWidth)) × \(Int(captureHeight))")
                            .font(.system(size: 11, design: .monospaced))
                            .foregroundColor(.wwtTextSecondary)
                    }
                    HStack {
                        Text("輪詢頻率")
                            .font(.system(size: 11))
                            .foregroundColor(.wwtTextTertiary)
                        Spacer()
                        Text("\(pollInterval, specifier: "%.1f")s / 次")
                            .font(.system(size: 11, design: .monospaced))
                            .foregroundColor(.wwtTextSecondary)
                    }
                }
                .wwtCard()
            }
            .padding(20)
        }
    }
    
    // MARK: - About Content
    
    private var aboutContent: some View {
        VStack(spacing: 0) {
            Spacer()
            
            // App icon with accent glow
            ZStack {
                Circle()
                    .fill(
                        RadialGradient(
                            colors: [.wwtAccent.opacity(0.3), .clear],
                            center: .center,
                            startRadius: 5,
                            endRadius: 50
                        )
                    )
                    .frame(width: 80, height: 80)
                
                Image(systemName: "character.bubble.fill")
                    .font(.system(size: 36, weight: .light))
                    .foregroundStyle(
                        .linearGradient(
                            colors: [.wwtAccent, .wwtAccent.opacity(0.5)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
            }
            .padding(.bottom, 12)
            
            Text("HoverTranslate")
                .font(.system(size: 20, weight: .light))
                .tracking(0.02 * 20)
                .foregroundColor(.wwtTextPrimary)
            
            Text("即時螢幕文字翻譯")
                .font(.system(size: 12))
                .foregroundColor(.wwtTextTertiary)
                .padding(.top, 4)
            
            // Version badge
            Text("v1.0.0")
                .font(.system(size: 10, weight: .medium, design: .monospaced))
                .foregroundColor(.wwtTextSecondary)
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                .background(
                    Capsule()
                        .fill(Color.white.opacity(0.06))
                        .overlay(
                            Capsule()
                                .stroke(Color.white.opacity(0.08), lineWidth: 1)
                        )
                )
                .padding(.top, 8)
            
            Spacer()
            
            // Bottom info
            VStack(spacing: 6) {
                Divider()
                    .background(Color.white.opacity(0.05))
                
                HStack(spacing: 4) {
                    Image(systemName: "command")
                        .font(.system(size: 9))
                    Text("按住 ⌥ Option + 滑鼠懸停 = 即時翻譯")
                        .font(.system(size: 10))
                }
                .foregroundColor(.wwtTextFaint)
                .padding(.vertical, 10)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 20)
    }
    
    // MARK: - Helpers
    
    private func sectionLabel(_ text: String) -> some View {
        Text(text)
            .wwtSectionLabel()
            .padding(.leading, 4)
    }
}
