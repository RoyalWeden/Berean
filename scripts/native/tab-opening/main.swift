for onPhone in [false, true] {
    for legacyNewTab in [false, true] {
        for legacyPrefersCurrent in [false, true] {
            func resolve(_ intent: TabOpeningIntent) -> TabOpeningIntent.Disposition {
                intent.disposition(onPhone: onPhone, legacyNewTab: legacyNewTab,
                                   legacyPrefersCurrent: legacyPrefersCurrent)
            }

            precondition(resolve(.currentTab) == .currentTab)
            precondition(resolve(.newTab) == .newTab)
            let creates = !onPhone && legacyNewTab
            precondition(resolve(.automatic) == (creates ? .newTab : .currentTab))
        }
    }
}
print("Tab opening passed for iPhone and desktop with every intent and legacy flag combination")
