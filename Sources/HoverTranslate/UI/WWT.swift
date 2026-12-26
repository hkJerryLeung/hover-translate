import SwiftUI

// MARK: - WWT Design System Color Tokens
extension Color {
    /// Main background, cards — #232323
    static let wwtSurface = Color(red: 0x23/255, green: 0x23/255, blue: 0x23/255)
    /// Elevated layers, hover states — #2b2b2b
    static let wwtSurfaceLight = Color(red: 0x2b/255, green: 0x2b/255, blue: 0x2b/255)
    /// Deep recesses, insets — #000000
    static let wwtSurfaceLighter = Color.black
    /// Brand red — active states, dots, glows — #990011
    static let wwtAccent = Color(red: 0x99/255, green: 0x00/255, blue: 0x11/255)
    /// A lighter red for small indicators against dark cards.
    static let wwtIndicator = Color(red: 1, green: 0.44, blue: 0.48)
    /// Context menu / overlay background — #1a1a1a
    static let wwtOverlay = Color(red: 0x1a/255, green: 0x1a/255, blue: 0x1a/255)
}

// MARK: - WWT Text Opacity Ladder
extension Color {
    /// Primary titles — white/95
    static let wwtTextPrimary = Color.white.opacity(0.95)
    /// Body text, file names — white/80
    static let wwtTextBody = Color.white.opacity(0.80)
    // Keep small labels legible on both the surface and elevated cards.
    static let wwtTextSecondary = Color.white.opacity(0.72)
    static let wwtTextLabel = Color.white.opacity(0.66)
    static let wwtTextTertiary = Color.white.opacity(0.60)
}

// MARK: - WWT Animation Constants
enum WWT {
    /// Spring easing used for page enter, icon pop — cubic-bezier(0.34, 1.56, 0.64, 1)
    static let springAnimation = Animation.interpolatingSpring(
        mass: 1.0,
        stiffness: 300,
        damping: 18,
        initialVelocity: 0
    )
    /// Button hover — 150ms ease
    static let hoverDuration: Double = 0.15
    /// Page enter — 220ms
    static let enterDuration: Double = 0.22
    /// Page leave — 120ms
    static let leaveDuration: Double = 0.12
    /// App fade-in — 150ms
    static let fadeInDuration: Double = 0.15
    /// Glow spin — 2500ms
    static let glowSpinDuration: Double = 2.5
    /// Standard corner radius
    static let cornerRadius: CGFloat = 12
    /// Card corner radius
    static let cardRadius: CGFloat = 10
    /// Icon button size
    static let iconButtonSize: CGFloat = 36
}

// MARK: - WWT View Modifiers

/// Dark card with subtle border — matches WWT list/grid row pattern
struct WwtCardModifier: ViewModifier {
    var padding: CGFloat = 12
    
    func body(content: Content) -> some View {
        content
            .padding(padding)
            .background(
                RoundedRectangle(cornerRadius: WWT.cardRadius)
                    .fill(Color.wwtSurfaceLight)
            )
            .overlay(
                RoundedRectangle(cornerRadius: WWT.cardRadius)
                    .stroke(Color.white.opacity(0.05), lineWidth: 1)
            )
    }
}

/// Section label
struct WwtSectionLabelModifier: ViewModifier {
    func body(content: Content) -> some View {
        content
            .font(.system(size: 11, weight: .medium))
            .textCase(.uppercase)
            .tracking(0.8)
            .foregroundColor(.wwtTextLabel)
    }
}

extension View {
    func wwtCard(padding: CGFloat = 12) -> some View {
        modifier(WwtCardModifier(padding: padding))
    }
    
    func wwtSectionLabel() -> some View {
        modifier(WwtSectionLabelModifier())
    }
}

// MARK: - WWT Slider Style
struct WwtSliderRow: View {
    let label: String
    @Binding var value: Double
    let parameter: CapturePreferences.Parameter
    let suffix: String
    var decimals: Int = 0
    
    var body: some View {
        VStack(spacing: 6) {
            HStack {
                Text(label)
                    .font(.system(size: 12))
                    .foregroundColor(.wwtTextBody)
                Spacer()
                Text(decimals > 0
                     ? String(format: "%.\(decimals)f\(suffix)", value)
                     : "\(Int(value))\(suffix)")
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundColor(.wwtTextSecondary)
            }
            
            Slider(value: $value, in: parameter.range, step: parameter.step) { Text(label) }
                .labelsHidden()
                .tint(.wwtAccent)
        }
    }
}
