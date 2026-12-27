#if os(iOS)
import SwiftUI

/// A live browser session receives its app-wide controls directly from the iPhone root.
struct IOSBrowserSearchDockContext {
    enum Destination: Equatable { case notes, lexicon, history }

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

/// Result titles and highlighted matches move under these controls. Shield
/// only the capsules, just like the floating controls over Scripture.
struct IOSModalSearchDock: View {
    let prompt: String
    @Binding var query: String
    let metrics: IOSBrowserSearchDockMetrics
    var onSubmit: (() -> Void)? = nil
    @FocusState private var focused: Bool

    var body: some View {
        HStack(spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 19, weight: .medium))
                    .foregroundStyle(.secondary)
                    .accessibilityHidden(true)
                TextField(prompt, text: $query)
                    .textFieldStyle(.plain)
                    .autocorrectionDisabled()
                    .textInputAutocapitalization(.never)
                    .focused($focused)
                    .submitLabel(.search)
                    .onSubmit {
                        if let onSubmit { onSubmit() }
                        else { focused = false }
                    }
                if !query.isEmpty {
                    Button("Clear search", systemImage: "xmark.circle.fill") { query = "" }
                        .labelStyle(.iconOnly)
                        .font(.system(size: 19, weight: .medium))
                        .foregroundStyle(.secondary)
                        .frame(width: 44, height: 44)
                        .contentShape(.rect)
                        .buttonStyle(.interactivePlain)
                }
            }
            .padding(.leading, 14)
            .padding(.trailing, query.isEmpty ? 14 : 6)
            .frame(minHeight: metrics.controlHeight)
            .readerControlGlass()

            if focused {
                Button("Dismiss keyboard", systemImage: "keyboard.chevron.compact.down") { focused = false }
                    .labelStyle(.iconOnly)
                    .font(.system(size: 19, weight: .medium))
                    .frame(width: 44, height: 44)
                    .contentShape(.circle)
                    .buttonStyle(.interactivePlain)
                    .readerControlGlass()
            }
        }
        .padding(.horizontal, metrics.horizontalPadding)
        .padding(.bottom, metrics.bottomGap)
        .onDisappear { focused = false }
    }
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
                    .font(.system(size: 19, weight: .medium))
                    .foregroundStyle(.secondary)
                    .accessibilityHidden(true)
                field()
                    .frame(maxWidth: .infinity)
                if let onClear {
                    Button("Clear search", systemImage: "xmark.circle.fill", action: onClear)
                        .labelStyle(.iconOnly)
                        .font(.system(size: 19, weight: .medium))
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
            .readerControlGlass()

            if focused {
                IOSBrowserDockButton(title: "Dismiss keyboard", symbol: "keyboard.chevron.compact.down", action: onDismissKeyboard)
            } else {
                context.moreMenu
                    .buttonStyle(.interactivePlain)
                    .readerControlGlass()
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
                .readerControlGlass()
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
        .readerControlGlass()
    }
}
#endif
