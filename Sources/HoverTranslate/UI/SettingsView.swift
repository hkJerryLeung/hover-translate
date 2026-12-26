import SwiftUI

// MARK: - Settings View (WWT Design System)
struct SettingsView: View {
    @EnvironmentObject var coordinator: TranslationCoordinator
    @State private var selectedTab: SettingsTab = .general

    private var version: String? {
        guard Bundle.main.bundleURL.pathExtension == "app" else { return nil }
        return Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String
    }
    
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
        .frame(width: 480, height: 480)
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
            
            if let version {
                Text("v\(version)")
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundColor(.wwtTextTertiary)
                    .padding(.bottom, 12)
            }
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
                                .fill(Color.wwtIndicator)
                                .frame(width: 4, height: 4)
                                .offset(x: 12, y: -8)
                        }
                    }
                    
                    Text(tab.label)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundColor(selectedTab == tab
                            ? .wwtTextBody
                            : .wwtTextTertiary)
                }
            }
            .frame(width: 44, height: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selectedTab == tab ? .isSelected : [])
        .animation(.easeInOut(duration: WWT.hoverDuration), value: selectedTab)
    }
    
    // MARK: - General Content
    
    private var generalContent: some View {
        ScrollView {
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
                                ? Color.wwtIndicator
                                : Color.wwtTextTertiary)
                            .frame(width: 8, height: 8)
                    }
                    
                    VStack(alignment: .leading, spacing: 2) {
                        Text("HoverTranslate")
                            .font(.system(size: 13, weight: .medium))
                            .foregroundColor(.wwtTextPrimary)
                        Text(coordinator.isActive ? "運作中" : (coordinator.isEnabled ? "已暫停" : "已停用"))
                            .font(.system(size: 11))
                            .foregroundColor(.wwtTextSecondary)
                    }

                    Spacer()

                    if coordinator.isEnabled {
                        Button(coordinator.isActive ? "暫停" : "繼續") { coordinator.toggle() }
                            .controlSize(.small)
                            .help("暫停只適用於本次使用。")
                    }
                    Toggle("啟用", isOn: $coordinator.isEnabled)
                        .toggleStyle(.switch)
                        .font(.system(size: 12))
                        .tint(.wwtAccent)
                        .help("系統會保留這項設定，直至你再次更改。")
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
                        
                        Picker("目標語言", selection: $coordinator.targetLanguageCode) {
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
                
                Text("螢幕截圖只在此 Mac 處理。\n選取的文字或辨識到的單字會傳送至 Google 翻譯。")
                    .font(.system(size: 12))
                    .lineSpacing(3)
                    .foregroundColor(.wwtTextBody)
                    .fixedSize(horizontal: false, vertical: true)

                // Usage guide / Shortcuts
                sectionLabel("操作快捷鍵")
                
                VStack(alignment: .leading, spacing: 12) {
                    shortcutRow(icon: "cursorarrow.rays", title: "單字翻譯", shortcut: "游標懸停")
                    shortcutRow(icon: "text.alignleft", title: "段落翻譯", shortcut: "選取文字")
                    shortcutRow(icon: "speaker.wave.2", title: "文字讀音", shortcut: "按住 ⌥")
                    shortcutRow(icon: "power", title: "暫停或繼續", shortcut: "⌘ ⌥ T")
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
    
    private var advancedContent: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                sectionLabel("擷取區域大小")
                
                VStack(spacing: 14) {
                    WwtSliderRow(
                        label: "寬度",
                        value: $coordinator.capturePreferences.width,
                        parameter: CapturePreferences.widthSetting,
                        suffix: " pt"
                    )
                    
                    Divider()
                        .background(Color.white.opacity(0.05))
                    
                    WwtSliderRow(
                        label: "高度",
                        value: $coordinator.capturePreferences.height,
                        parameter: CapturePreferences.heightSetting,
                        suffix: " pt"
                    )
                }
                .wwtCard()
                
                sectionLabel("更新頻率")
                
                VStack(spacing: 10) {
                    WwtSliderRow(
                        label: "檢查間隔",
                        value: $coordinator.capturePreferences.interval,
                        parameter: CapturePreferences.intervalSetting,
                        suffix: " 秒",
                        decimals: 1
                    )
                    
                    Text("間隔越短，回應越快，耗電量也會增加。")
                        .font(.system(size: 11))
                        .foregroundColor(.wwtTextTertiary)
                }
                .wwtCard()

                sectionLabel("目前設定")
                
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("擷取大小")
                            .font(.system(size: 11))
                            .foregroundColor(.wwtTextTertiary)
                        Spacer()
                        Text("\(Int(coordinator.capturePreferences.width)) × \(Int(coordinator.capturePreferences.height)) pt")
                            .font(.system(size: 11, design: .monospaced))
                            .foregroundColor(.wwtTextSecondary)
                    }
                    HStack {
                        Text("檢查間隔")
                            .font(.system(size: 11))
                            .foregroundColor(.wwtTextTertiary)
                        Spacer()
                        Text("\(coordinator.capturePreferences.interval, specifier: "%.1f") 秒")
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
            
            if let version {
                Text("v\(version)")
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundColor(.wwtTextSecondary)
                    .padding(.top, 8)
            }
            
            Spacer()
            
            // Bottom info
            VStack(spacing: 6) {
                Divider()
                    .background(Color.white.opacity(0.05))
                
                Text("游標懸停或選取文字即可翻譯，按住 ⌥ 朗讀原文。")
                    .font(.system(size: 11))
                    .foregroundColor(.wwtTextTertiary)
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
