// check.py prepends the real SettingsView shortcut list. No UI, database
// writes, user library, or generated copy of the search index is involved.
func check(_ query: String, _ expected: [SettingsTopic]) {
    let matches = SettingsTopic.matching(query)
    precondition(matches == expected, "Unexpected topics for \(query): \(matches)")
}

check("red", [.verseStyle])
check("red letters", [.verseStyle])
check("replacement", [.replacement])
check("history", [.navigation, .retention])
check("note spelling", [.editing])
check("default note status", [.editing])
check("print margin", [.printing])
check("verse numbers", [.verseStyle])
check("reset hints", [.help])
check("snapsHOT", [.snapshots])
check("strong's reference", [.references])
check("  ", [])
check("no_such_setting", [])
precondition(SettingsTopic.matching("neon", themeNames: ["Neon"]) == [.palette])
precondition(SettingsTopic.matching("Elijah", textNames: ["Apocalypse of Elijah"]) == [.edition])
precondition(Set(SettingsTopic.allCases.map(\.page)) == Set(SettingsPage.allCases))
for topic in SettingsTopic.allCases {
    precondition(SettingsTopic.matching(topic.title).contains(topic), "Missing title \(topic.title)")
}

func command(_ query: String, _ expected: [String]) {
    let matches = SettingsTopic.shortcuts(shortcuts, matching: query).map(\.1)
    precondition(matches == expected, "Unexpected shortcuts for \(query): \(matches)")
}

command("cmd+t", ["New tab"])
command("command t", ["New tab"])
command("⌘L", ["Change current tab"])
command("⌘⇧N", ["New note"])
command("option cmd c", ["Compare texts"])
command("ctrl+cmd+c", ["Messages"])
command("command return", ["Send message"])
command("command shift b", ["Presenter window"])
command("forward", ["Back · Forward"])
command("shift ctrl tab", ["Previous tab"])
command("⌘[", ["Back · Forward"])
command("⌘3", ["Spaces"])
command("⌥⌘2", ["Heading level · body text (notes)"])
command("cmd+6", [])
command("cmd presenter", ["Presenter window"])
command("+", [])
command("not a shortcut", [])
precondition(SettingsTopic.shortcuts(shortcuts, matching: "").count == shortcuts.count)
print("Settings directory passed · \(SettingsTopic.allCases.count) topics, \(SettingsPage.allCases.count) pages, \(shortcuts.count) shortcut rows")
