#if os(iOS)
import SwiftUI

/// A live browser session receives its app-wide controls directly from the iPhone root.
struct IOSBrowserSearchDockContext {
    enum Destination: Equatable { case notes, lexicon }

    let tabID: String
    let destination: Destination
    let tabCount: Int
    let onTabs: () -> Void
    let onGo: () -> Void
    let moreMenu: AnyView
}

extension EnvironmentValues {
    @Entry var iosBrowserSearchDock: IOSBrowserSearchDockContext? = nil
}

struct IOSBrowserSearchDockMetrics: DynamicProperty {
    @ScaledMetric(relativeTo: .body) private var textHeight: CGFloat = 24

    let horizontalPadding: CGFloat = 16
    let bottomGap: CGFloat = 8
    var controlHeight: CGFloat { max(48, textHeight + 12) }
    var clearance: CGFloat { controlHeight + bottomGap + 12 }
}

struct IOSBrowserSearchDock<Field: View, Trailing: View>: View {
    let context: IOSBrowserSearchDockContext
    let metrics: IOSBrowserSearchDockMetrics
    let focused: Bool
    let onClear: (() -> Void)?
    let onDismissKeyboard: () -> Void
    @ViewBuilder let field: () -> Field
    @ViewBuilder let trailing: () -> Trailing

    var body: some View {
        HStack(spacing: 8) {
            if !focused { IOSBrowserDockTabs(context: context) }
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(.secondary)
                    .accessibilityHidden(true)
                field()
                    .frame(maxWidth: .infinity)
                if let onClear {
                    Button("Clear search", systemImage: "xmark.circle.fill", action: onClear)
                        .labelStyle(.iconOnly)
                        .foregroundStyle(.secondary)
                        .frame(width: 44, height: 44)
                        .contentShape(.rect)
                        .buttonStyle(.interactivePlain)
                }
                trailing()
            }
            .padding(.leading, 14)
            .padding(.trailing, 6)
            .frame(minHeight: metrics.controlHeight)
            .glassEffectCompat(interactive: true)

            if focused {
                IOSBrowserDockButton(title: "Dismiss keyboard", symbol: "keyboard.chevron.compact.down", action: onDismissKeyboard)
            } else {
                context.moreMenu
                    .buttonStyle(.interactivePlain)
                    .glassEffectCompat(interactive: true)
            }
        }
        .padding(.horizontal, metrics.horizontalPadding)
        .padding(.bottom, metrics.bottomGap)
    }
}

/// Browser routes without local search use the same floating region for navigation alone.
struct IOSBrowserNavigationDock: View {
    let context: IOSBrowserSearchDockContext
    let metrics: IOSBrowserSearchDockMetrics

    var body: some View {
        HStack(spacing: 8) {
            IOSBrowserDockTabs(context: context)
            IOSBrowserDockButton(title: "Go to a passage or search", symbol: "magnifyingglass", action: context.onGo)
            context.moreMenu
                .buttonStyle(.interactivePlain)
                .glassEffectCompat(interactive: true)
        }
        .frame(minHeight: metrics.controlHeight)
        .padding(.horizontal, metrics.horizontalPadding)
        .padding(.bottom, metrics.bottomGap)
    }
}

private struct IOSBrowserDockTabs: View {
    let context: IOSBrowserSearchDockContext

    var body: some View {
        IOSBrowserDockButton(title: "Tabs and workspaces, \(context.tabCount) open", symbol: "square.on.square", action: context.onTabs)
            .overlay(alignment: .topTrailing) {
                if context.tabCount > 0 {
                    Text(context.tabCount > 99 ? "99+" : String(context.tabCount))
                        .font(.system(size: 9, weight: .semibold).monospacedDigit())
                        .padding(.horizontal, 3).padding(.vertical, 2)
                        .background(.thinMaterial, in: .capsule)
                        .offset(x: 2, y: 1)
                        .accessibilityHidden(true)
                        .allowsHitTesting(false)
                }
            }
    }
}

private struct IOSBrowserDockButton: View {
    let title: String
    let symbol: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Label(title, systemImage: symbol)
                .labelStyle(.iconOnly)
                .font(.system(size: 19, weight: .medium))
                .frame(width: 44, height: 44)
                .contentShape(.circle)
        }
        .buttonStyle(.interactivePlain)
        .glassEffectCompat(interactive: true)
    }
}
#endif
