#if os(iOS)
import SwiftUI

struct IOSNavigationSwipeFeedback: View {
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    let progress: CGFloat
    let title: String
    let symbol: String
    let leading: Bool

    var body: some View {
        glassCue
            .frame(maxWidth: 264)
            .padding(.horizontal, 12)
            .frame(maxWidth: .infinity, alignment: leading ? .leading : .trailing)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    @ViewBuilder private var glassCue: some View {
        if reduceTransparency {
            cue.background(Color(uiColor: .systemBackground), in: .rect(cornerRadius: 18))
                .overlay { RoundedRectangle(cornerRadius: 18).strokeBorder(.primary.opacity(0.18)) }
        } else if #available(iOS 26.0, *) {
            cue.glassEffect(.regular, in: .rect(cornerRadius: 18))
        } else {
            cue.background(.regularMaterial, in: .rect(cornerRadius: 18))
        }
    }

    private var cue: some View {
        VStack(alignment: .leading, spacing: 7) {
            Label(title, systemImage: symbol)
                .font(.callout.weight(.semibold))
            ProgressView(value: progress)
            Text(progress >= 1 ? "Release to open" : "Swipe further · release to cancel")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
    }
}
#endif
