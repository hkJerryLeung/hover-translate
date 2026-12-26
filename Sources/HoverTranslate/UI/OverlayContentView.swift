import SwiftUI

struct OverlayContentView: View {
    let result: TranslationResult?
    var scrolls = false
    // A replacement can arrive while the previous paragraph is scrolled to the end.
    private let scrollID = UUID()

    var body: some View {
        if let result {
            Group {
                if scrolls {
                    ScrollView {
                        content(for: result)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.trailing, 10)
                    }
                    .id(scrollID)
                    .scrollIndicatorsFlash(onAppear: true)
                } else {
                    content(for: result)
                }
            }
            .padding(.horizontal, 15)
            .padding(.vertical, 12)
            .background(Color.wwtOverlay)
            .overlay(alignment: .leading) {
                Rectangle().fill(Color.wwtIndicator).frame(width: 3)
            }
            .clipShape(RoundedRectangle(cornerRadius: WWT.cornerRadius))
            .overlay {
                RoundedRectangle(cornerRadius: WWT.cornerRadius)
                    .strokeBorder(Color.white.opacity(0.14), lineWidth: 1)
            }
            .environment(\.colorScheme, .dark)
        }
    }

    private func content(for result: TranslationResult) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            // Keep the source preview short so that the translation is visible immediately.
            Text(verbatim: result.originalText)
                .font(.system(size: 12))
                .foregroundColor(.wwtTextSecondary)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)

            if result.isLoading {
                HStack(spacing: 8) {
                    ProgressView().controlSize(.small)
                    Text("翻譯中⋯")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundColor(.wwtTextBody)
                }
            } else {
                Text(verbatim: result.translatedText)
                    .font(.system(size: 15, weight: .medium))
                    .foregroundColor(.wwtTextPrimary)
                    .lineSpacing(3)
                    .fixedSize(horizontal: false, vertical: true)
                    .textSelection(.enabled)
            }
        }
        .frame(minWidth: 140, alignment: .leading)
    }
}
