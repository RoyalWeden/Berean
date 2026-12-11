import BereanWorkspace
import Testing

@Suite struct WorkspacePreviewTests {
    private let reader = Tab(id: "reader", spaceId: .scripture, type: "bible", title: "John 3")
    private let otherReader = Tab(id: "other-reader", spaceId: .scripture, type: "bible", title: "John 4")
    private let note = Tab(id: "note", spaceId: .notes, type: "note", title: "Study notes")
    private let otherNote = Tab(id: "other-note", spaceId: .notes, type: "note", title: "Other notes")

    private var workspace: Session {
        Session(id: "study", name: "Workspace 2",
                tabs: [.scripture: [otherReader, reader], .notes: [otherNote, note]],
                activeTabId: [.scripture: reader.id, .notes: note.id])
    }

    @Test func preferredSpacePromotesItsActiveTabWithoutChangingWorkspace() {
        let session = workspace
        #expect(session.previewTabs(preferredSpace: .notes) == [note, reader, otherReader, otherNote])
        #expect(session.previewTabs() == [reader, note, otherReader, otherNote])
        #expect(session == workspace)
    }

    @Test func absentOrStaleActiveTabFallsBackToNormalOrder() {
        var session = workspace
        #expect(session.previewTabs(preferredSpace: .lexicon) == session.previewTabs())

        session.activeTabId[.notes] = .some(nil)
        #expect(session.previewTabs(preferredSpace: .notes) == [reader, otherReader, otherNote, note])

        session.activeTabId[.notes] = "missing"
        #expect(session.previewTabs(preferredSpace: .notes) == [reader, otherReader, otherNote, note])
    }

    @Test func duplicateIDsKeepTheFirstPreviewRecord() {
        var session = workspace
        var duplicateNote = note
        duplicateNote.id = reader.id
        session.tabs[.notes] = [otherNote, duplicateNote, otherReader]
        session.activeTabId[.notes] = duplicateNote.id
        let original = session

        #expect(session.previewTabs(preferredSpace: .notes) == [duplicateNote, otherReader, otherNote])
        #expect(session.previewTabs() == [reader, otherReader, otherNote])
        #expect(session == original)
    }
}
