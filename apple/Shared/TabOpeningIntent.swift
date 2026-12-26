enum TabOpeningIntent {
    case automatic
    case currentTab
    case newTab

    enum Disposition: Equatable {
        case currentTab
        case newTab
    }

    /// Ordinary visits never borrow another tab or create a sibling merely
    /// because the destination has a different type. Legacy Mac commands still
    /// pass a deliberate New Tab flag. On phone only .newTab is explicit.
    func disposition(onPhone: Bool, legacyNewTab: Bool, legacyPrefersCurrent: Bool = false) -> Disposition {
        switch self {
        case .currentTab: return .currentTab
        case .newTab: return .newTab
        case .automatic: return !onPhone && legacyNewTab ? .newTab : .currentTab
        }
    }

    func disposition(legacyNewTab: Bool, legacyPrefersCurrent: Bool = false) -> Disposition {
        disposition(onPhone: Self.onPhone, legacyNewTab: legacyNewTab, legacyPrefersCurrent: legacyPrefersCurrent)
    }

    private static var onPhone: Bool {
        #if os(iOS)
        true
        #else
        false
        #endif
    }
}
