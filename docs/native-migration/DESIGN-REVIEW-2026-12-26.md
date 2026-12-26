# Berean · Designing for the return trip

December 26, 2026 · Native Mac and iPhone · Decision requested · No redesign implemented

The test I would use for Berean is simple. Start writing about creation, follow a word into Hebrew, compare two accounts, then get back to the exact sentence you were writing. Count how many decisions you had to make about windows, tabs or workspaces. I think the right number is zero.

The reader itself is already strong. The biggest improvement would be to make one study easy to leave and resume. Keep the current document by default. Offer a temporary look, an explicit way to work beside it, and a deliberate way to keep an independent tab. Apply that rule consistently even when the destination already exists.

The local file `Berean-Design-Review.html` in the parent Berean folder pairs isolated QA screen captures with interactive design studies. The concepts use sample content and illustrate behavior. The evidence appendix distinguishes live input, in-app capture, accessibility inspection and source reading. See [56-area inventory](DESIGN-SURFACES.md) for control families and [reader measurements](READER-STRESS-2026-12-22.md) for engineering results.

## 1. Overall application design and visual identity

### A1 · Put the page first
**Impact high · Difficulty medium** · R01–06, S01–02

**Today.** Psalm 119 on a wide Mac is calm. On phone, the clock, two floating tool rows, blue verse numbers, blue Strong’s links and selection can compete for the same lines. In Baruch the status area actually overlapped words.

**Direction.** Keep the system face for navigation and the current configurable reader font. Give references quiet tabular numerals, reserve accent for the active passage or actionable link, use warm emphasis only for matches. Keep selection dashed and lightly filled, distinguish a saved highlight from a live selection, and give annotations one aligned margin mark with a count and accessible description.

**In use.** A page still reads as one continuous text. A tap or hover opens a small preview with the verse, source and note body. Touching the text can still select a verse. Glass is confined to movable controls. A local edge fade keeps the first and last lines legible without a full-width blur.

**Cost.** Quieter markers reveal fewer details on sight. Offer an expanded study display, solid materials under Reduce Transparency, stationary selection under Reduce Motion, and shape plus text cues independent of colour.

### A2 · Make the controls predictable
**Impact high · Difficulty medium** · A05–09, R06–12, N03–07

**Today.** Similar filters, scope selectors and ellipsis buttons can refer to a tab, a column, the entire library or a result. The selected phone Compare capture has four separate ellipsis targets.

**Direction.** Give each level one job. Navigation stays in the frame, document actions stay beside the title, and selection actions belong to the selected object. Use the same visible focus, pressed, disabled, pointer and menu states. Make a whole row activate its main action, leaving an independent control for destructive or secondary actions.

**In use.** A user can identify what will change before clicking. A filter shows a count when active. Keyboard focus, hover and VoiceOver name the same destination and scope.

**Cost.** Some uncommon actions move one level deeper. Retain Mac commands and context menus and offer direct customization for frequently used tools.

## 2. Fundamental navigation and structure

### B1 · One study, one return path
**Impact very high · Difficulty high** · A08–14, R03, R15, N03–05

**Today.** In the Mac walkthrough a linked verse note left two tabs, disabled ordinary Back and offered a special John 1 return. On iPhone the editor chevron led to the notes collection while edge history could lead elsewhere. The user has to remember how a document opened.

**Direction.** Ordinary activation visits in place. Back restores the originating query, selected result, verse range, scroll position, inspector and draft caret. Give the back control the actual source name. Use a press-and-hold for the trail. Keep ⌘L for replacement, ⌘T for creation, ⌘K for actions and explicit Open in New Tab everywhere. A preview should never commit history.

**In use.** From result 312 open a passage, inspect a word, write a note, then step back to result 312 even if another tab has the same passage. Following a new link after Back discards the abandoned forward path. No automatic tab switch.

**Cost.** People who intentionally collect a tab per link must choose Open Beside or New Tab. Keep modifier clicks. Persist small restoration records, bound image previews, save draft changes before moving and refuse navigation with an actionable retry if saving fails.

### B2 · Find an old study without naming it
**Impact high · Difficulty medium** · A06–12, R15, S04–05

**Today.** A grid with 23 tabs includes generic previews such as “One bible”. A workspace, a saved snapshot, an archived tab, History and a Trail all seem like ways to get back.

**Direction.** Default to one workspace. Show pinned items followed by recent tabs with the last meaningful reference, query or first line. Suggest a display title such as “Genesis 1 · Word study” when the stored name is generic. Never overwrite names. Put Review duplicates and Restore tabs together, with a selection preview and Undo. Keep snapshots in workspace management.

**In use.** Search across workspaces from the switcher and see where a match lives before switching. History is automatic, a Trail is a curated sequence and a snapshot is a saved arrangement. The switcher explains each only when needed. Treat the legacy Space filter as an advanced control, since its category can differ from a tab’s current type.

**Cost.** Recency can disrupt spatial memory. Keep manually ordered tabs stable, make Recents a separate view and never silently archive or deduplicate. A similar title need not mean equivalent state.

### B3 · Search once, narrow when needed
**Impact very high · Difficulty high** · A08–09, R01, R08–11, N02

**Today.** The same term can mean a passage, a word, a note or a command. Phone Go offered Notes first for “faith”. In advanced search, 765 hits spanned a clipped row of text counts. A reference could previously show zero alongside working cross-references.

**Direction.** Share one parser and results model across Go, picker and full search. Prefer a direct passage for a valid address, otherwise show Scripture hits, Notes and Lexicon with samples. Preserve explicitly chosen scope. Keep title search local to Tabs, Settings or Notes unless the user broadens it. Distinguish Find on this page.

**In use.** “rec 7 6” resolves to “Recognitions · Book 7 · Ch 6”. “faith” shows Contains or Whole word beside the query. Offer one scope control with All texts, Old Testament, Apocrypha, New Testament and Other writings, then books and optional chapter range. Preview the count, show exclusions and offer Clear. Return keeps the list anchored.

**Cost.** Mixed results can be noisy. Bound each preview, cancel old searches and keep Full Search for detailed work. Never hide the active filters, replace an exact query with a guess or quietly broaden an empty result.

## 3. Major Mac redesign opportunities

### C1 · One inspector, with an explicit way to work beside it
**Impact very high · Difficulty high** · A13, R06–12, N03

**Today.** The 16 layouts include useful combinations, but choosing between Compare, a tab split and a study panel takes expertise. In a live split I saw the notes browser under the passage as well as the note editor beside it. Some actions were remote from their apparent target.

**Direction.** Start with Read, Study and Compare. Study opens one inspector with Notes, Words and References following the active passage. Open Beside turns a temporary lookup into an independent pane. Offer Follow or Hold with a visible source in its header. Keep all existing layouts under More Layouts, including custom restoration and keyboard routes.

**In use.** A word list with three lines takes three lines, leaving space for references until the user adjusts the divider. The focused pane owns commands and indicates that visibly. Dragging a tab to an edge previews the entire destination and closing the split keeps both documents.

**Cost.** The distinction between a following tool and a held document must stay obvious. Tiny windows should collapse to a switchable pair without dropping state. Avoid using “pin” for a third meaning.

### C2 · Let the note be the primary document
**Impact high · Difficulty high** · N01–08, R07–09

**Today.** A rich note can link passages and Strong’s entries, but repeated visits pull attention away from the argument being written. A large Mac window can spend most of its width on empty space.

**Direction.** Offer a writing layout. The original note stays on the left and links reuse a reading pane on the right. A deliberate Hold keeps the current source. Insert quotation, reference or word block into the last editing position with one action.

**In use.** Follow Genesis 1:1, then John 1:1 from the same draft. Both open on the right. The text insertion point stays available. A source label on the inserted block reopens its passage. This is the better default when entering from an editor. Reader-led Study remains my choice when entering from a verse.

**Cost.** Two panes need space and explicit focus ownership. At compact widths use a preview with Return to draft. Avoid writing through a stale selection or changing the storage format.

### C3 · Separate the audience view from the controls
**Impact high · Difficulty high** · R12–14

**Today.** The Presenter capture gives text welcome prominence, but the reader, Presenter viewport and Compare columns can have very different heights. Earlier reports include a jump at the end and no travel when the main chapter fits.

**Direction.** Show a quiet chapter label and minimal auto-hiding controls in Presenter. Put the primary controls and an optional audience preview in the main window. Make Follow, Hold, text size, on-top and blank screen directly available. Indicate each displayed column separately. Retain a draggable clear top margin.

**In use.** Follow the same verse and fractional line rather than a percentage of two different pages. Let the operator advance within Presenter even if the source cannot scroll. Highlight selected text only when sharing is enabled. Keep private notes and popovers out of the projected content.

**Cost.** More state and an extra display to test. Simulate mismatched widths, font changes, end clamping and bidirectional input before promising smoothness. The captures establish composition only.

## 4. Major iPhone redesign opportunities

### D1 · One reachable row that changes with selection
**Impact very high · Difficulty medium** · A07, R02–05, R12

**Today.** Selecting Genesis 1:1–2 adds a second floating row. Together the bars obscure several lines. The user can lose the source after scrolling a Compare selection out of sight.

**Direction.** Keep Go fixed at thumb center. Replace the outside actions with Copy, Highlight, Study and Done during selection. Label the active range and edition in Study and tint the owning column header. Put Tag, Share and Note inside Study with accessible shortcuts. Keep a stable scroll extent even when visibility changes.

**In use.** Copy takes one tap. Go still works. Back returns to the same range. At the last verse, selecting or clearing changes controls without moving the page. Controls return on a small upward movement or an empty-margin tap, without requiring a trip to the top.

**Cost.** Tabs and More move during selection. An alternative keeps navigation fixed and adds a single range button to reveal actions. That makes frequent switching easier but makes every copy slower. I recommend the contextual row.

### D2 · A study sheet that knows its source
**Impact high · Difficulty medium** · R06–09, N03–05

**Today.** The References sheet showed groups of 79 and 15 closed above largely empty space. Moving between nested sheets could hide the editor. A missing Strong’s index looks similar to an unselected verse.

**Direction.** Keep the passage visible above a height-adjustable sheet. Start with the first few references for the active verse, preserve section state, and offer an explicit See all. Explain unavailable data by edition. Replace the sheet before opening the full editor. Keep search above the keyboard and put the end of the last result within reach.

**In use.** Read a parallel passage briefly, switch to a word or write a note, then return to the exact source. Retain full-screen reading for long entries and a visible Back route for people who avoid gestures.

**Cost.** Long content competes with the keyboard. At large text sizes prefer the full-height sheet and a labeled close button. Never stack a new study destination under a dismissing sheet.

### D3 · Make tabs useful at 3 and at 30
**Impact high · Difficulty medium** · A07, A09–13, R03

**Today.** The grid works for a handful of recognizable pages. On the same four-note filter, one grid tile showed a title and an otherwise empty icon. The existing list used the second line of every result for the same word, “Notes”. Long-pressing a tile shrank the whole scrollable grid into a miniature strip.

**Direction.** Keep New Tab reachable in the header. Keep the existing list and grid toggle, with a compact list suggested for crowded workspaces. Show the current place, pinned entries and recents. In a type-filtered list, replace repeated types with useful excerpts. Preview only the pressed tile. Use one floating search field over the list with a scrollable end inset. Keep multi-select and filtered bulk actions explicit.

**In use.** Switch directly to the tab showing a particular verse or draft. An edge swipe previews Back or Forward and an interior swipe previews the next chapter with its title. Reversal cancels cleanly. With Reduce Motion use a static preview and progress cue.

**Cost.** Live previews consume memory. Store semantic position first, render only adjacent previews as needed and discard abandoned paths. Do not show stale snapshots of edited notes.

## 5. Feature and workflow redesigns

### E1 · Make word study explain the match
**Impact high · Difficulty medium** · R02, R08–11

**Today.** Turning on every Strong’s number pushes text down and makes codes compete with verse numbers. H7225 occurrences include “beginning”, “first” and “firstfruits”. A quoted search for “the beginning” highlighted unrelated articles and letters inside Bethel.

**Direction.** Give the existing word tool a mode in which tapping a word reveals the lemma, transliteration, brief meaning and keyed occurrences without reflow. Keep Show all codes available. Anchor to the same line on change. In results show one line either side of the precise matched span and offer grouping by translated wording when supported by the source.

**In use.** Outside word mode a tap still selects a verse and a long press selects text. In word mode the reader sees why a result matched. Offer aligned match snippets on Mac and tap to expand on either platform. Highlight only ranges confirmed by the matching engine.

**Cost.** Word alignment varies across editions. Never infer a Hebrew or Greek code from spelling. Show all candidates when ambiguous. Fix mismatched highlights separately from the proposed layout.

### E2 · Compare passages without implying false equivalence
**Impact high · Difficulty high** · R01, R04, R12–14

**Today.** Side-by-side reading is powerful. Repeated titles and an unlabeled default edition make it harder to tell which column owns an action. A Psalm heading and a different numbering tradition can make visually lined-up verses misleading.

**Direction.** Keep two independent floating pickers, each with its edition and passage. Add one shared control for linked or independent movement. Put actions in the picker menu. Show a small alternate reference only where mapping differs. Retain unmapped text with a gap marker and explanation.

**In use.** Select a range in one column and copy the identified edition. Switch back after an unchanged mapping to recover the precise original selection. Keep columns on phone, with horizontal paging at accessibility sizes. Lift the entire pane when reordering.

**Cost.** There is no universal one-to-one verse map. Preserve native numbering, saved keys, notes and existing alias handling. Test split, merged, missing, superscription and overlapping ranges. Never silently substitute the nearest verse.

### E3 · Separate writing from filing
**Impact high · Difficulty medium** · N01–11, S03, S06

**Today.** Notes mixes sticky windows, folders, daily writing, recent edits and browsing modes. The source-linked table in “Creation references” is valuable, but the home and history tools require context switching.

**Direction.** Lead with Continue writing, then pinned or sticky items, folders and dates. Keep folders collapsed by default, with full-row opening and a separate disclosure. Unify Daily Notes and Calendar around a selected date. Offer a clean rich editor with direct emphasis, list and table commands. Show formatted revision differences with explicit restore and a safety copy.

**In use.** A new verse note inherits its passage. Typed references remain traceable as text or blocks. The table menu changes to row and column operations inside a cell. Pin to Notes, Keep Window on Top and Add to Trail stay distinct. Show formatted previews in search, hover, history and print.

**Cost.** Rich editing can damage imported markup or Unicode selections. Keep source bytes, unknown fields and old versions intact. Test round trips, unsaved edits, pasted Hebrew, tables, idiom variants and export before changing the editor.

### E4 · Give secondary tools a place in the study
**Impact medium · Difficulty medium** · A09, N12–19

**Today.** Messages, Tags, Trail and Archive can all open to empty screens. Study tools are easy to miss in a long phone menu. A chat-like composer can suggest an external destination even though the study material is local.

**Direction.** Provide a searchable Study Tools list on both platforms with the last used tools first. Start a Trail from the current verse, add a selection to a local conversation and open tagged passages from the same place. Offer a browsable list alongside the tag graph. Keep the archive in tab management and resource status in Library.

**In use.** “Collect these three passages” becomes an action on a selection. The active Trail shows whether recording is on. A conversation can link back to the source. Label local storage clearly. Keep Return and Shift-Return predictable and preserve old messages.

**Cost.** A tool list can become another dumping ground. Limit the first view to relevant actions with an explicit All Tools route. Preserve existing video and PDF entry points, defer PDF expansion and keep all non-voice AI out.

## 6. Smaller usability and visual refinements

### F1 · Explain empty and unavailable states
**Impact high · Difficulty low** · A01–03, R06–11, S04, S08

**Today.** A blank word inspector might mean no selection or no indexed words. A zero count could appear over working reference results. A phone setting directed readers to a desktop sidebar. The welcome selection covered fewer texts than the library.

**Direction.** Name the state and the next valid action. Distinguish a filter with no hits, a short query, unavailable edition data, loading and failure. Show a removable filter or Retry, never a dead button. Give onboarding Skip and Resume with three practical starting tasks and an optional full checklist.

**In use.** Opening Baruch can explain why no codes appear. A reader sees exactly where to find all installed texts. A new user can immediately read, search or take a note.

**Cost.** Requires accurate state from each data source. The zero summary and snapshot directions have already been corrected in the reliability checkpoint. The rest is proposed.

### F2 · Show the effect of settings
**Impact medium · Difficulty medium** · S01–08, N10–11

**Today.** Reading, Appearance, Notes, Word Replacer and Print can change the same passage in different contexts. The settings list does little to illustrate those differences.

**Direction.** Show a brief live sample at actual size with a heading, verse number, link, highlight and mixed script. Label whether a change affects this tab, all reading, notes or output. Search all settings by terms such as “replacement”, “red”, “history” and shortcuts. Separate recovery actions from destructive ones.

**In use.** Compare a preset before committing it, see how word replacement affects the sample, and distinguish print styling from screen styling. Show the stored default and a way to revert.

**Cost.** The sample must use the same rendering path as the reader. Keep it small, local and free of real private material. Verify larger type, dark appearance and split widths.

### F3 · Protect small targets and large lists
**Impact medium · Difficulty low to medium** · A06–11, R01, R09–12, N02, N16

**Today.** Long work names compete with arrows and edition controls. The phone’s floating Jump to button sits over result text. A dense Mac result list can look static even when rows are actionable.

**Direction.** Prefer “Book 7 · Ch 6” under a clear work label. Keep LXX visible, use three or two book columns as width allows, and align the scope and options hit areas. Let the last result scroll fully above floating controls. Give rows a subtle hover and keyboard selection with a visible focus ring. Keep plain cursor over blank space.

**In use.** A reader can scan, move by keyboard, press Return, then return without losing the current row. Targets stay generous even when symbols are small.

**Cost.** Compact labels need full accessible names. Hit testing must not steal text selection, native divider resizing or window dragging.

## 7. What should stay

### G1 · Preserve the things already doing real work
**Impact high · Difficulty low to preserve** · A08, R01–05, R12, N03–08

**Today.** The Mac palette already lets someone inspect a rich Notes result before opening it. The grouped dashed range remains legible over saved annotations. The book grid reaches Baruch 6:73 directly. The independent sticky window and two-column Compare solve genuine problems.

**Direction.** Keep those interactions, the calm reading width, keyboard routes, one-line single-verse and multi-line range copy formats, source-linked notes and user-selected fonts. Do not add a large permanent navigation strip, a mandatory workspace wizard or decorative cards over the reader.

**In use.** Experienced readers retain their muscle memory. A user can ignore workspaces, layouts and advanced modes until needed.

**Cost.** Supporting old entry points adds regression work. Keep compatibility tests for copy, undo, source links, histories, legacy IDs, exports and restores. Preserving a useful pattern is separate from claiming every implementation is correct.

## Evidence and limits

### What I could reproduce

- **Return trip.** In isolated Mac testing I followed John 1 into a linked note, observed the tab count change and used the special return action. I opened the workspace and tab filters, tried Split Right and removal, and inspected note formatting, sharing, table and history menus. With “faith” I used the down arrow twice and Return, reached Deuteronomy 7:9, and returned to 765 results with one tab. A one-letter query displayed guidance. I used the palette’s inline Notes preview and inspected its formatted table.
- **Long phone session.** A simulator with 23 existing tabs retained the same tab identity in all 35 recorded route states. This was an in-app route exercise, not 35 independent tap tests. Direct gestures, picker navigation to Baruch 6:73, Notes and Cross References exposed a real failure. An empty sheet stayed over the editor even after dismissing the keyboard. After the routing fix, opening an existing linked note and creating a chapter note both revealed an unobstructed editor. The keyboard dismissed cleanly. Verify all outgoing lexicon and interrupted dismissal paths separately.
- **Workspace regression.** I reopened the signed app with the Baruch note focused. Tabs → Study → long press → Browse Tabs exposed a leaked note toolbar and rows for Notes, PDF, Tags and History labeled Scripture. At eaf1a17a the same actions showed correct labels without the toolbar. Save Snapshot was present on long press. All ten filter types appeared. Selecting Notes showed four of 23 tabs in both grid and list. The count remained 23 after pairing Genesis 1 with Baruch 6, switching back and forth, unpairing and dismissing the keyboard. The pair strip replaced the normal document controls. Test an explicit route to those controls before treating pairing as equivalent to standalone reading.
- **Search evidence.** The screenshots precede the fix to the redundant zero count in reference mode. “faith” included “faithful” and “faithfully”. “the beginning” highlighted extra fragments. The latter is a display problem to investigate, not proof that search returned the wrong verses.
- **Reading evidence.** The fast swipe test and stress measurements are linked above. A real delayed completion left an old chapter onscreen before the fix. A simulator cannot establish hardware smoothness. The small memory change in the branched-history experiment does not establish a whole-app memory win.

### Coverage ledger

Source baseline 43680548 plus focused checks at 7e7b991a and eaf1a17a. Mac captures used an isolated development profile at 1000×640, 1160×760, 1480×760 and 1740×850 among other sizes. Layout checks used 1320×780. Phone used a 402-point iOS 27 simulator. 51 Mac and 35 phone capture attempts were inspected, including transient or misleading captures. The Mac capture path omits native window chrome and can render material black. Some Mac screenshots look dark despite a requested light setting. Do not score contrast or toolbar presence from those captures. The local review includes selected legible examples. No owner data is required to repeat the exercises.

| Inventory | Mac evidence | iPhone evidence | Still to prove |
|---|---|---|---|
| A01–05 | Help, checklist capture 32 and menu inspection | More, onboarding replay and checklist 31. Capture 32 missed the settled welcome | Every hint, cold empty or unknown document, multiple windows and restoration |
| A06–09 | Live palette, tab filters, sidebar, location and keyboard result route | Live Go, dock, outer menus, reader and tab sheet | All command combinations, Dictation, hardware keyboard, sticky focus |
| A10–14 | Switcher, context choices, live split and all 16 layout frames | Tabs 27, empty archive 28, live workspace menu, grid, list, type filter and note–Scripture pairing | Bulk actions, pair matrix, duplicate names, archive recovery, intents and deep links |
| R01–05 | Picker, John 1, Genesis, Psalm 3 and 119, selected range | Direct selection and gestures, display, tag and code views 01–10 | Pointer precision, all translations, color combinations, haptics and rotation |
| R06–09 | Inspector visits and search, Greek and Hebrew 19–21 | Direct sheet and note route plus 04, 16–18. Automated Lexicon sheet capture unreliable | All sources and selection changes, mixed direction copy, paging and focus |
| R10–11 | Live keyboard, full search 15–18 and controls | Search, phrase, empty, short, reference 11–15 | Full scope combinations, paging and cancellation |
| R12–15 | Compare 10, Presenter 11–12, History 27, Back and split | Compare 08, Presenter 03 and 22, History 25 and real swipes | Separate displays, end motion, drag, unavailable matches, media. Compare over Notes captured a spinner, retest before filing a defect |
| N01–07 | Browse, note detail, preview, menu and version checks | Notes 19–22, real note creation, opening and keyboard dismissal | All editing commands, restore, conflicts, board and nested moves |
| N08–11 | Floating sticky 34, output choices and source inventory | Sticky entry, Calendar 24 and settings | Full daily boundary, idiom variants, import and actual printing |
| N12–17 | Empty tags, Trail and Messages 26, 30, 33 | Picker 06 and empty tools 23, 29, 30 | Dense graph, merged trails, replies, attachments, recovery and keyboard-only alternatives |
| N18–19 | PDF and video landing screens 28–29 | Source and tab entry only | No account, playback, private media, real document import or PDF expansion |
| S01–08 | Reading visible, remaining sections inspected through accessibility and source | All eight sections and Rules explored, overview 26 | Full theme and VoiceOver matrix, destructive paths, physical inputs, hardware and output |

The detailed [inventory](DESIGN-SURFACES.md) is a test map, not a passed checklist. Follow up with independent users on the return trip, 30-tab retrieval and multi-screen presentation. Do not infer coverage of every button from source counts. Local evidence lives under ignored build/apple/cc72 and the isolated codex-study-72a audit folder. Keep private screenshots out of the repository.

### Design references

- [Apple search fields](https://developer.apple.com/design/human-interface-guidelines/search-fields) informs the reachable phone field and broad-to-narrow scope. Use bottom search for browsing collections, keep the advanced query visible while comparing matches.
- [Apple toolbars](https://developer.apple.com/design/human-interface-guidelines/toolbars) and [sidebars](https://developer.apple.com/design/human-interface-guidelines/sidebars) inform grouping by task and keeping primary actions discoverable. This is why I would avoid a universal glass treatment.
- [Obsidian tabs](https://obsidian.md/help/tabs) separates active-tab links from explicit new tabs. Berean should keep the distinction even in long reading sessions and make exceptions visible.
- [Logos linked resources](https://support.logos.com/hc/en-us/articles/360016827711-How-to-Link-Resources-to-Scroll-Together) demonstrates parallel resources that can move together. Berean can expose Follow and Hold directly without requiring a named group first.
- [Zotero source-linked annotations](https://www.zotero.org/support/pdf_reader) suggests preserving a route from an inserted quotation back to its origin. Apply that to verses and word entries. No PDF expansion is proposed.

### Decision and delivery order

1. **Reading and return** · A, B1–2, F, G. My first choice. Measure by an unchanged tab count, restored query and range, no lost draft, and no automatic archival.
2. **Mac study** · C1–3. Reader-led by default, writing-led when entering from Notes. Prove both compact and wide focus and multi-display behavior.
3. **Phone study** · D1–3. Contextual row with fixed Go preferred over a permanent navigation row plus a range button. Check the last verse, keyboard, VoiceOver and cancellation on hardware.
4. **Research tools** · B3, E1–4. Search and precise matches first, then comparison, notes and secondary tools. Preserve all existing capabilities and compatibility.

Approve together, choose individual groups, exclude parts or ask for alternatives. No substantial implementation until owner review. Treat reliability work separately.
