import SwiftUI

/// View model for the overlay content
class OverlayContentViewModel: ObservableObject {
    @Published var originalText: String = ""
    @Published var translatedText: String = ""
    @Published var isLoading: Bool = false
}

/// The SwiftUI view displayed inside the overlay panel — WWT Design System
struct OverlayContentView: View {
    @ObservedObject var viewModel: OverlayContentViewModel
    
    var body: some View {
        HStack(spacing: 0) {
            // Accent left-edge indicator
            Rectangle()
                .fill(Color.wwtAccent)
                .frame(width: 2)
                .clipShape(RoundedRectangle(cornerRadius: 1))
            
            // Content
            VStack(alignment: .leading, spacing: 5) {
                // Original text
                if !viewModel.originalText.isEmpty {
                    Text(viewModel.originalText)
                        .font(.system(size: 11, weight: .regular))
                        .foregroundColor(.wwtTextSecondary)
                        .lineLimit(2)
                        .truncationMode(.tail)
                }
                
                // Translated text or loading
                if viewModel.isLoading {
                    HStack(spacing: 6) {
                        ProgressView()
                            .controlSize(.small)
                            .tint(.wwtAccent)
                        Text("翻譯中...")
                            .font(.system(size: 13, weight: .medium))
                            .foregroundColor(.wwtTextTertiary)
                    }
                } else if !viewModel.translatedText.isEmpty {
                    Text(viewModel.translatedText)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundColor(.wwtTextPrimary)
                        .lineLimit(3)
                        .textSelection(.enabled)
                }
            }
            .padding(.leading, 12)
            .padding(.trailing, 14)
            .padding(.vertical, 10)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            ZStack {
                // Vibrancy / blur background
                VisualEffectView(material: .hudWindow, blendingMode: .behindWindow)
                
                // Dark tint overlay to match WWT surface
                Color.wwtOverlay.opacity(0.4)
                
                // Subtle border
                RoundedRectangle(cornerRadius: WWT.cornerRadius)
                    .stroke(Color.white.opacity(0.10), lineWidth: 0.5)
            }
        )
        .clipShape(RoundedRectangle(cornerRadius: WWT.cornerRadius))
        .shadow(color: .black.opacity(0.4), radius: 12, x: 0, y: 4)
    }
}

/// NSVisualEffectView wrapper for SwiftUI
struct VisualEffectView: NSViewRepresentable {
    let material: NSVisualEffectView.Material
    let blendingMode: NSVisualEffectView.BlendingMode
    
    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = material
        view.blendingMode = blendingMode
        view.state = .active
        view.wantsLayer = true
        view.layer?.cornerRadius = WWT.cornerRadius
        return view
    }
    
    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {
        nsView.material = material
        nsView.blendingMode = blendingMode
    }
}

struct OverlayContentView_Previews: PreviewProvider {
    static var previews: some View {
        OverlayContentView(viewModel: {
            let vm = OverlayContentViewModel()
            vm.originalText = "Hello, World!"
            vm.translatedText = "你好，世界！"
            vm.isLoading = false
            return vm
        }())
        .frame(width: 320)
        .preferredColorScheme(.dark)
    }
}
