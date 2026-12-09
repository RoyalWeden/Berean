enum TabOpeningIntent {
    case automatic
    case currentTab
    case newTab

    enum Disposition: Equatable {
        case currentTab
        case newTab
        case reuse
    }

    func disposition(onPhone: Bool, legacyNewTab: Bool, legacyPrefersCurrent: Bool = false) -> Disposition {
        switch self {
        case .currentTab: return .currentTab
        case .newTab: return .newTab
        case .automatic:
            if onPhone { return .currentTab }
            if legacyNewTab { return .newTab }
            return legacyPrefersCurrent ? .currentTab : .reuse
        }
    }

    func disposition(legacyNewTab: Bool, legacyPrefersCurrent: Bool = false) -> Disposition {
        disposition(onPhone: Self.onPhone, legacyNewTab: legacyNewTab, legacyPrefersCurrent: legacyPrefersCurrent)
    }

    var replacesDestinationState: Bool { Self.onPhone || self == .currentTab }

    private static var onPhone: Bool {
        #if os(iOS)
        true
        #else
        false
        #endif
    }
}
