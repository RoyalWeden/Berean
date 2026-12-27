# Lexicon side panel polish — November 28, 2026

The owner reported overflow in the Lexicon side panel, asked for larger Strong’s numbers with hover feedback in Selected Verses, and wanted an obvious way back after opening a number.

The original `SelectedVersesStrongs.tsx` uses individual linked numbers with pointer feedback, and `BibleRightPanel.tsx` labels the initial entry’s back action “Verses.” The native panel used caption-sized superscripts and a separate, quiet return control. The November 23 excerpt work already allows the highlighted verse excerpt to wrap. The new scope covers entry prose, related entries, the occurrence heading, and the compact header.

## Native implementation

- `StudyInspector.swift` renders selected-verse links at callout size, with semibold monospaced digits and underlines. The verse remains a wrapping text run. Additional Strong’s numbers on the same word can break onto a new line. The Mac uses the existing native reference text view for tagged verses. iPhone retains its SwiftUI link handling.
- `ReferenceCursorTextView.swift` enables pointer highlighting for those Mac links. The hit test checks the actual glyph bounds, and the temporary highlight clears when the pointer leaves the number or the text changes.
- `StudyViews.swift` pins the compact entry’s number, return action, copy, guide and adjacent-entry controls above the scroll area. The controls move below the title when a single row is too narrow. Compact related-term glosses wrap below the lemma. Prose, headwords and occurrence headings can grow vertically, and the occurrence excerpt keeps its existing bounded match highlighting.
- `StudyInspector.swift` uses the parent’s pane-specific back route. “Back” returns to the previous entry, and “Verses” returns to the selection at the end of the entry history. The inspector clears that history when a new verse selection replaces the entry.

## Verification

`git diff --check` and the Mac and iPhone Simulator-target Swift parser checks passed for the three changed UI files on `native/reader-notes` from `ad2f8ea2`. The coordinating worker owns app builds and UI verification. No app, library, simulator or device was operated for this slice.

Exercise Genesis 1:1 in the Mac and iPhone QA profiles. Open H776 from Selected Verses and check the fixed header while scrolling through occurrences. Follow a related or adjacent entry, use Back, then Verses, and confirm the reader selection and tab remain in place. Narrow the Mac pane and enlarge iPhone text to check the header, related-term glosses and wrapped occurrence headings. Move the Mac pointer over adjacent numbers, ordinary verse text and blank line space to check the highlight and cursor. VoiceOver link navigation through the Mac text view also remains to be verified.
