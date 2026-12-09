# Scripture search scope verification — December 9, 2026

The updated picker is shared by iPhone and Mac. iPhone shows the current text scope beside Search Options and keeps the floating Find field for text and book lists. Mac keeps its popover layout, fixed Find placement and summary. Search Options now resets matching, verse tags and result presentation. Search in owns the text, book and chapter limits.

## Live regression checks

Run on the integrated Mac QA profile and the owned iPhone simulator with a disposable Search tab. Record its starting query and scope before each case. Live checks are pending.

| Case | Actions and expected result |
| --- | --- |
| First use | Open a word Search tab with no filters. Locate the All Texts control next to Search Options. Open Search in and check the Texts, Books and Chapter labels, page guidance and Reset/Done or popover dismissal. Repeat at narrow phone width and confirm the query field, clear button and both controls fit while typing. |
| Text and group selection | Choose Bible Texts, Other Writings, one individual edition and a combination, checking the current text label and selected state each time. On Books, verify Old Testament → Apocrypha → New Testament. Select a group and check the resulting limit. Clear a group or book through its chip and confirm the text selection stays in place. |
| Selected-book review and Find | Choose John and Romans on Books. Open Review Selected Books and use Find for Romans. Only the listed selection is filtered by Find. Clear Find, remove one book, and verify the other remains in scope. Browse Books returns to the full list with the remaining choice selected. Remove the final selected book while reviewing and verify the available list returns and the result scope reflects that explicit removal. |
| Chapter browsing and dismissal | Start with KJVA + John and a query with results. Open Chapter, change the draft edition, choose a book if prompted and check that a chapter grid appears. Dismiss without tapping a chapter and confirm the query, edition, book, results and history position match the starting state. Repeat by switching back to Books before dismissing. |
| Single-book edition and prologue | On Chapter, choose Apocalypse of Elijah and verify the chapter grid opens directly. When the grid is shown, Find a book and Change book are absent. Switch editions quickly and then choose a chapter to verify only the current edition's chapters are actionable. Separately choose KJVA → Sirach → Prologue. Verify that the active chapter label and results use the exact edition, book and prologue. |
| Reset Options preserves scope | Search for `loved`, scope to KJVA → John → chapter 3, choose Any word and change result order or context. Open Options again and choose Reset Options. Check the option defaults and inactive Options indicator. KJVA, John and chapter 3 must still constrain results. Then clear only the chapter and verify the KJVA/John limits remain. Repeat with an active testament limit and no chapter. |

## Existing automated coverage

Run `swift test --package-path Packages/BereanKit --filter 'ScriptureChapterScope|SavedScriptureChapter'` with the local corpora available. The conformance suites cover strict search execution before limits, conflicts, aliases, prologues and cold storage recovery. The checks above cover live interactions with the picker and Search Options.

December 9 local run passed all 10 tests in four suites with the installed corpora. The run used a fresh scratch directory and module cache under `build/apple` after SwiftPM failed to write its default user cache.

## Scripture chapter and history swipe follow-up

Chapter Find focus blocks interior swipes at touchdown and release. Closing Find restores the usual swipe eligibility. Back and Forward give one haptic when the drag first reaches the threshold, matching the chapter gesture. The progress cue still follows the finger after retraction, and the release position decides whether to navigate.

The changed Swift files parsed against the iPhone SDK and `git diff --check` passed. The existing horizontal navigation and chapter-pull checks passed, covering swipe direction with zero UIKit velocity, release thresholds, retraction, visit ownership, and vertical pull hysteresis. These checks do not exercise native focus, cue rendering, or haptics. In the integrated iPhone build, open Chapter Find and attempt a full interior swipe while the field is focused, then close Find and repeat. On both history edges hold past the threshold, retract, cross it again, and release to verify the cue and haptic behavior.
