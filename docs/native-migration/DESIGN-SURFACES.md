# Berean design audit · native surface inventory

**Original inventory · December 26, 2026 · 43680548.** Entries describe what to test. The four groups have since been approved. Keep the distinction between a route declared in Swift and a control someone can find and operate. Keep user data, sync, signing, keyboard capture and production environments untouched. Use isolated fixtures only. [Handoff](HANDOFF.md) · [Completion checklist](COMPLETION-CHECKLIST.md).

## Recent coverage by platform

See [delivery log](DESIGN-DELIVERY.md) for exact routes, commits and repeatable fixtures. Each row covers just the named examples. No whole section is accepted by association.

| IDs | Mac | iPhone simulator |
|---|---|---|
| A01–02, S01–02, S07 | Operated checklist, Read, Back, theme preview cancel, shortcut search and Word Replacer | Setup model covered, control states open |
| A08–09, R08–11 | Round trip with “faith”, LXX, smart quotes, Tab browse and full search | Operated Go, previews, Greek lookup, Back to selected Psalm 120 |
| A13, N03–05 | Round trip holding a source, inserting and undoing links and blocks | Inspected ordinary same-tab return and selection, pairing with an active draft open |
| R02–04, R06–07 | Operated H7225 lookup, personal reference mark beside Genesis 1:1 | Round trip LXX Psalm 3, Genesis 50 to Exodus, multiple selected groups at two restart positions |
| N06–07 | Operated Save Version, displayed table headings, changed paragraph, Restore and Undo twice | Shared transaction tests only for this pass |
| R12–14 | Synthetic audience timing checks. Multi-display, rapid reversal and final selection focus open | No new audience interaction in this pass |
| R12–14, N03–05 | Live Hold, Blank and latest selection. Inspected a shared chart with scaled caption and table | Reviewed the editor with chart, table and links after returning from Scripture |
| N08–09 | Sticky overlap, reversible Trash, competing edit recovery, Week and Timeline Back | Daily Notes month, Week and Timeline across the new year. No sticky window on phone |
| A08–09, N02–04 | CC74s. Opened a search hit after hidden link text in 218 and 3,200 paragraph notes, then Back and Forward at 1190 × 820. Verified a timed cue without a selection. | CC74s. Operated Go from John 1:3, opened the last page of a 4,800-line note, reversed twice and canceled a short swipe. One tab and original selection preserved. See the [search evidence](DESIGN-DELIVERY.md). |

## How to record coverage

Use the IDs below in the dated review. Record platform, device or window size, source, fixture, starting state, route, action, observed result, screenshot or test reference and gaps. Track each variant separately. Opening a menu verifies only the visible choices. A screenshot cannot establish that the command works. Use **source**, **seen**, **operated**, **round trip**, **unavailable** or **blocked**. Keep new discoveries with their parent route. Separate both platforms even when they share SwiftUI code.

For each family, try a fresh state, populated data, a failed lookup and a return after navigating away. Look for keyboard-only paths on Mac, one-handed reach and keyboard obstruction on phone, and actions that disappear in narrow windows. Check names with VoiceOver, focus order, accessibility sizes, contrast in light and dark modes, Reduce Motion, Reduce Transparency, long labels, right-to-left content, lost selections, stale previews and accidental duplicate tabs. Never clear or import an owner library to reach a state.

## 1 · Entering the app and moving between studies

| ID | Route and variants to inspect | Next action to test |
|---|---|---|
| A01 | First launch or Settings → About → Replay Getting Started. Welcome, default text shortlist, appearance. | Back through all three pages, finish, relaunch, compare shortlist with Reading settings. Check introductory instructions against the actual gestures. |
| A02 | Getting Started checklist via Help or Go on Mac, More on iPhone, About on both. Automatic progress, manual context or swipe action, saved step IDs. | Compare a completed task with one manually marked. Check platform-specific tasks, old “session” wording, Mac window instructions and deferred vault references. |
| A03 | Hints for Go, Picture in Picture, Strong’s, formatting, verse actions, highlight and Compare. | Trigger once, act on the hint, relaunch, then reset hints in the fixture. Check which platforms actually show each one. |
| A04 | Cold launch, resume, no tab, archived tabs only, unknown legacy tab and removed tab. Crash banner, library error, workspace save failure, retry, Later and message alerts. | Verify precedence when a sheet is open, action ownership after changing workspace and recovery after interruption. Use controlled faults only. |
| A05 | Mac application menu and File, Edit, View, Go, Window, Help. Study window, secondary document, Messages, sticky and Presenter focus. | Compare enabled commands, shortcut labels and routing across windows. Check Close Tab vs Close Window, Print, import/export, text zoom, sidebar, space shortcuts and tab cycling. |
| A06 | Mac sidebar header, workspace switcher, location breadcrumb, New Tab, filter strip, tabs and footer. Sidebar visible and hidden, Back and Forward disabled/enabled. | Open a second tab, close it, confirm recent-tab return. Double-click empty sidebar space, drag empty space, resize dividers and move window between screens. |
| A07 | iPhone bottom dock, reader controls, browser search docks for Notes, Lexicon and History, More menu, landscape alternate controls and keyboard state. | Check the same commands before and after scrolling, opening Find, keeping a selection, rotating and dismissing the keyboard. Test short chapters and large type. |
| A08 | Mac ⌘K, ⌘L and ⌘T. Empty, recent, typed, sticky, current tab, archive, command, passage, lexicon, note and video results. Tab into inline results, split note preview, actions, full search and escape. | Verify focus and selection, hovered vs keyboard result, opening intent across types, Shift-Tab, ⌘Return, outside click and no results. |
| A09 | iPhone Go vs explicit New Tab. Scripture, Notes, Study Trail, Messages, History, Lexicon, New Note, Today’s Note, Tags, PDFs, YouTube, archives, command aliases, sticky creation and search modes. | Compare ordinary open with explicit creation. Check sheet-to-sheet transitions, keyboard dismissal, query cancellation and Back with an existing matching tab. |
| A10 | Workspace switch, current and inactive workspace actions, browse or search another workspace’s tabs, icon, rename, duplicate, snapshot, delete confirmation and return. | Compare live vs saved items with repeated names and many tabs. Verify opening a tab in another workspace, cancel changes, retry save and return to the exact study. |
| A11 | Sidebar tab context menu or iPhone tab cards. Filter by text, type, space or repeated titles as offered. Pin, unpin, duplicate, change type, move, archive, close and close others. | Check long LXX labels, hover buttons, drag order, explicit New Tab with a long list, phone selection mode, batch move and preview accuracy after editing. |
| A12 | Inactive tab cleanup, archive notice, Undo, archive browser. Exact duplicates, recency threshold, filtered selection, hidden picks, kept-open tab and group restore. | Check single and batch restore here vs original workspace, unavailable source, background restore, cancelled removal and empty browser. |
| A13 | Mac split by tab drop or Split Right/Below. Preview, reject, resize, equalize, focus secondary pane, remove from split, collapse to compact layout. iPhone Pair with Current Tab, switch via paired strip and unpair. | Exercise every pair of the ten document kinds below. Distinguish live panes, focused fallback and simultaneous Compare columns. Verify resizing through minimums, nested drops, focus, unsaved editor and closing one member. |
| A14 | System entry. Four App Intents for Scripture, search, daily note and workspace. iPhone Spotlight. Native links for verse, note, lexicon, query, daily, workspace name, legacy session ID, PDF page, video timestamp, trail and chat. | Check cold and warm routing, escaping, duplicate names, missing resources, invalid targets and letting an edited note save before navigation. Only use the development scheme. |

The two tab hosts explicitly switch on **Scripture, Lexicon, Search, Note, Settings, Calendar, History, Tags, PDF and YouTube**. Search includes a tag route. Notes includes a browser and a document. Compare is a Scripture mode. Inspector tabs, Study Trail, Messages, Presenter, sticky windows, the note calendar and global Settings can have other ownership rules. Test a route launched from each of these contexts independently.

## 2 · Reading, research and audience presentation

| ID | Route and variants to inspect | Next action to test |
|---|---|---|
| R01 | Scripture header and passage picker from reader, Compare, note attachment and insertion where available. Text chooser, same passage, books, section shortcuts, chapter and verse grids, history, text search, references and Strong’s. | Try current book vs new book, prologue, single-book text, single chapter, abbreviated multivolume title, overlapping labels and keyboard return. Compare Mac popover and phone sheet. |
| R02 | Chapter body, verse numbers, headings, annotation markers, supplied words, red letters, Strong’s, replacements, themes, empty and unavailable chapter, retry. | Compare Psalm title handling, KJVA/LXX flip with and without matching verses, numbering explanation, Baruch 6 aliases, rapid navigation and restoration of a multi-verse selection. |
| R03 | Interior swipe vs history edges, top/bottom pull, chapter buttons, reader pinch, Mac keyboard, trackpad and Find. | Slow partial drag, cancel, reverse, quick repeats and interruptions. Try a short chapter, Psalm 119, a selected verse, native text handles, Find keyboard and active Compare. Inspect final offsets before and after dismissal. |
| R04 | Verse markers, reading text, word selection, separate and adjacent verse selections. Mac Shift-click, context menu and hover. iPhone tap, long press, native edit menu and nested verse sheet. | Confirm the distinction between text and verse actions. Verify copy variants, reference and link, range formatting, selection boundaries and ability to scroll past the floating actions. |
| R05 | Verse and chapter commands. Highlight/remove, tag, add or open note, cross references, compare, share, save, copy chapter and reveal more. | Check action reachability, anchors, cancellation without losing selection and correct edition. Inspect system panels without sending anything. |
| R06 | Study inspector or mobile study surface. Slot chooser, second pane controls where present, move/close, chapter vs verse context, external indicator hover and note return shortcut. | Switch focus mid-lookup, change chapter and tab, resize, verify loaded text belongs to the selected verse. Include chapter tags without notes. |
| R07 | Cross references. TSKe, Classic and My Notes, expandable verse groups, filters, previews, source note, copy, open and return. | Compare whole-row vs arrow targets. Test missing source, own-note reference, multiple selected verses and LXX reference labels. |
| R08 | Lexicon browser, inline code, selection word list, inspector and full entry, entry guide, language, previous/next, Back, Find, definition, gloss and BDB Notes. | Compare Hebrew with Greek and English, selecting mixed-direction text, linked codes, hover, context copy variants, no entry, retries and overflow at narrow width. |
| R09 | Lexicon occurrences, filters, edition, matching words, order, paging, open entry, Search Scripture and return. | Check selected-word visibility near both snippet ends, title boundaries, focused hit, filter discoverability and restoration of scroll and filters. |
| R10 | Advanced Scripture search via typed query, tag-only, Strong’s, exact phrase, single reference to cross references, Search Words Instead, short or empty query and recent searches. | Verify edited vs submitted query, keyboard traversal on Mac, pending results, no results, unavailable chapter, tag failure, limited results and accidental new tabs. |
| R11 | Search scope and options. Text, book, testament, chapter, selected chips, edition counts, tags, match mode, order, grouping, context and reset. | Combine incompatible filters, remove only one, collapse and jump between groups, scroll to a later result, open and return. Check row menu actions and selection over long lists. |
| R12 | Compare. Per-column picker, add translation or arbitrary passage, reorder, resize, independently step, sync scrolling, remove unavailable column, open in reader and exit. | Mix unmatched chapters, missing verses and different editions. Verify verse action source, selected range, first number, release after a cancelled drag and final-column exit. |
| R13 | Mac Presenter window from sidebar or toolbar, Window command and shortcut. Zoom, reset, keep above, mirror selections, full screen and content-specific modes. | Drag across screens, resize, mirror partial text and Compare, check scroll both directions in long and short chapters, end-of-chapter continuity, switching tabs and commands while pinned. |
| R14 | iPhone full-screen Presenter for a loaded non-Compare chapter or saved note. Scripture sizing, themed content, saved note preview, close. | Check stale source rejection, unfinished edits, unsupported tab, rotation and touch dismissal. Compare with Mac live following without assuming equivalent modes. |
| R15 | History log vs per-tab Back/Forward vs picker history vs Study Trail. All, Scripture, Notes, Lexicon, YouTube, Search, Imports, Study Only, search, older entries, source passage and removal. | Confirm what is recorded in each view. Follow a Strong’s source or Compare entry, go Back, branch, relaunch and verify clearing one history does not imply another was cleared. |

**Mac layout submatrix.** Inspect all 16 choices from `ScriptureLayouts.swift` and the new-tab default. The standard, Reading and Focus options can use the same Scripture host with different chrome. Check Scripture · Panel, Scripture over Panel, Scripture over Notes, Scripture & Notes · Lexicon & Cross Refs, Reading, Panel · Scripture, Slim Scripture · Wide Panel, Wide Scripture · Slim Panel, Compare over Notes, Scripture · Lexicon over Cross Refs, Focus, Scripture · Notes, Notes over Scripture, Notes · Scripture · Lexicon, Commentary (Notes · Scripture), Scripture over Notes · Lexicon. Record which controls survive on a narrow MacBook, at 5120 × 1440 if available, in a second pane and after restoring the tab. Recheck which options actually switch Compare on.

## 3 · Notes, organization, messages and resources

| ID | Route and variants to inspect | Next action to test |
|---|---|---|
| N01 | Notes root, pinned/sticky section, folders and subfolders, Recent, system folders, Trash, folder disclosure, create, move, rename and deletion choices. | Test a deep hierarchy, empty folder, nested disclosure, whole-row click, parent navigation, duplicate titles, disabled destinations and keeping notes when removing a fixture folder. |
| N02 | Notes list, gallery and board. Search here vs everywhere, type, status, sort, grouping, reset and batch actions. | Check filtered no-match vs empty, long formatted previews, board without statuses, selection after sorting, keyboard focus, iPhone swipe and long-press actions. |
| N03 | New general, folder, daily, verse and idiom note. Note detail from browser, inspector, trail, link or search. Title, icon or emoji, statistics, status, folder and return action. | Create a draft in each scope, leave while saving, reopen, verify folder ownership and return to the prior query and scroll. Use only test records. |
| N04 | Rich editor menu, toolbar, iPhone keyboard accessory, contextual menu and shortcuts. Headings, body, lists, checklist, quote, callout, inline style, code, highlight and divider. | Type markup triggers, paste formatted and plain text, undo, redo, multi-paragraph selection, switch tabs and verify round-trip. Include non-Latin text and multiline boundaries. |
| N05 | Links, note suggestions, scripture and Strong’s references and blocks, attachments, manual insertion, pasted verse threshold and Back to note. | Test disabled detection, partial matches, linked references in different texts, duplicate titles, search indexing and My Notes cross-reference visibility. |
| N06 | Table editing, cell navigation, insertion and deletion of rows/columns, selection spanning a table, image import or paste, resize and broken attachments. | Test narrow editor, keyboard and full-screen, odd aspect ratios, preview vs doc vs version vs print. Cancel photo/file pickers without accessing personal media. |
| N07 | Note version history, no versions, error, current vs previous, restore confirmation. Unsaved draft recovery, retry, save failure, duplicate, trash and restore. | Compare history against live editor after rapid tab changes. Cancel destructive actions and confirm selection survives. Use isolated fixtures for restore and conflicts. |
| N08 | Sticky Notes via Notes, Mac menu bar or palette, iPhone Go. Floating Mac document, window pin, edit, search, Show More, unpin and trash. | Distinguish pinning an ordinary note, keeping its Mac window on top and anchoring a Study Trail sticky. Test opening the same note twice and focus on close. |
| N09 | Daily Notes folder, embedded month, Calendar tab, month/year jump, timeline, Today, sunrise location and midnight fallback. | Test dates with and without entries, previous/next, timezone boundary, invalid coordinates and return from a selected date. Use synthetic location only. |
| N10 | Idiom creation, term, alternate forms, plural handling, formatted meaning, reader underline preference and export. | Compare overlapping words, changes while editing, retry and display in reader. Check which creation and export routes appear per platform. |
| N11 | Import Markdown, share/export Markdown, formatted print, idiom export, Mac e-Sword choose/read/preview/select/import. | Inspect cancellation, unsupported file, empty result, imported folder, link and image handling. No real user files, print job or external send. |
| N12 | Tags manager, list or graph, filter, create, merge, colour, rename and deletion warning. Tag picker on a verse, chapter, Compare selection, note details where available, tag results. | Verify assignment vs removing membership vs deleting tag, chapter vs verse context, blocked merge or deletion and route back from a tag hit. |
| N13 | Graph controls, fit, zoom, labels, shared verses, pinning, reset layout, connections, arrows, dashed lines, colours, explanation and edge notes. | Try sparse and dense sets, graph resize, editing a connection, search and an equivalent non-drag route with keyboard or VoiceOver. |
| N14 | Study Trail library, active/finished trails, search, start, pause, automatic chapter recording, resume, rename, reorder, finish, merge. | Compare manual and automatic capture. Move through passage, note and search while recording. Verify duplicate handling and restoration. |
| N15 | Trail stops, recap, branches, connections, multi-select, transfer, split, edit note, tags, section headers, anchored and unanchored stickies. | Reopen from a connection, move the anchor, undo or cancel edits, test missing note and failed save. Confirm distinction from the Notes sticky collection. |
| N16 | Messages window or sheet, All, pinned and folder views, conversation search, add/rename, move/unfile, folder actions and empty state. | Test row selection, long labels, keyboard navigation and alerts while the search is active. No generated answers or remote model controls. |
| N17 | Message search, destination chooser, multiline composer, reply, original message, edit, cancel, copy, delete and linked citations. | Check Return vs Shift-Return on Mac, software keyboard on phone, scrolling to the original, rich previews and linked scripture return. Only synthetic local drafts. |
| N18 | PDF library and PDF document. Filter, import or relink, missing file, rename, outline, bookmarks, page links, find, highlights, notes and Search Scripture. | Inventory the current experience only. PDF expansion remains deferred. Check missing document recovery and retained page with a disposable file. |
| N19 | YouTube home, channels, video, search where exposed, transcript, timestamp, picture in picture and note insertion. | Check offline/no transcript, unsupported OS, internal Back vs app history and disabled note targets. No sign-in, public posts or changes to external accounts. |

## 4 · Settings and customization

Mac has a Settings scene as well as a settings tab route. On iPhone inspect More → Settings and any restored settings tab. Test all eight destinations, nested controls, help, persisted changes and dismissal with or without an open editor.

| ID | Destination | Conditions to cover |
|---|---|---|
| S01 | Reading | Default text, both Hermas editions, auto-copy on highlight, Word Replacer and Rules search, divine names vs phrases, turn all on, Mac idiom underlining and layout default. Also inspect Scripture Display and per-tab annotations for text size, family, spacing, width, verse numbers, red letters, pull gesture, hidden markers and edition changes. |
| S02 | Appearance | System, light and dark, reading presets vs whole app, custom theme create/name/edit/use/duplicate/delete and contrast in both modes. Phone haptic preference needs hardware verification. |
| S03 | Notes | Font, independent scripture and Strong’s detection and suggestions, block formatting and conditional match threshold, spelling, trash confirmation, em dash and default status including unavailable legacy value. |
| S04 | Workspaces | Empty, saved snapshots, creation date, open, rename and delete confirmation. Compare with workspace switcher and check phone instructions for sidebar vocabulary. |
| S05 | History | Back/Forward limit and immediate clear vs log retention and confirmed clear, current count, changed limits and relaunch. Avoid destructive controls outside a disposable library. |
| S06 | Print / Print & Export | Presets, margin choices, all four custom margins, size, family, paper size on Mac vs system panel on phone, title and colour. Compare a note with an idiom book preview. |
| S07 | Shortcuts | Search by title and keys, clear, no matches, command availability by focused window, iPhone hardware keyboard. |
| S08 | About | Version, text count, replay, checklist, reset hints and library disclosure. Verify that installed texts can be distinguished from downloadable resources and that no sync is implied. |

## 5 · Cross-feature sessions

1. **Research.** Open Genesis 1 from Go, select verses 1–3, compare an alternate text, look up a word, filter its occurrences, run a full search, open the seventh match, create a verse note with a linked passage and revisit it via My Notes. Capture tab count, text, selection, scroll and source at every Back step.
2. **Interrupted writing.** Begin a daily note, add a table, pasted verse and Strong’s block, open the lexicon, change workspace, return and compare the editor with history, previews, a sticky window and print. Exercise draft recovery only with a fixture.
3. **Teaching.** Create a trail, split a search and reader on Mac or pair tabs on phone, annotate multiple verses, present, resize, switch texts and move through short and long chapters. Return to the trail, add a sticky, open a citation from Messages and check whether the prior study remains obvious.
4. **Cleanup and resumption.** Populate repeated chapter names in several workspaces, pin two, search across workspaces, archive inactive duplicates, undo, close the active tab, relaunch, restore an archived group and check a saved snapshot. Verify focus after each transition.
5. **Recovery.** Restore legacy tabs including missing local resources. Try an invalid link, no results, a missing note, empty tag graph and interrupted loading. Check retry, dismiss, offline reading, accessibility and memory pressure without touching production state.

## 6 · Discovery gaps to check before proposing a design

- The checklist includes desktop-specific concepts, “session” and a deferred vault task. Check whether the tasks can actually be completed from each platform. Preserve persisted identifiers even if visible labels change.
- Mac and phone use different entry points for Presenter, sticky notes, settings and paired documents. The phone Presenter request excludes Compare. Verify whether contextual absence is explained.
- Check whether saved Workspaces, live workspaces, tab archive, History, recent searches, the picker and Study Trail explain which state each restores. Test the empty Workspaces copy on iPhone.
- Some fallback strings refer to iOS on Mac. The static tab hosts include unsupported-type placeholders, which must preserve older data. Verify actual supported deployment versions before treating any fallback as a reachable defect.
- The library count in About, Reading preferences and picker catalogs are separate entry points. No standalone corpus manager or native read-aloud screen was identified in this scan. Do not infer one from a historical parity entry. Voice is the only allowed AI exception. PDF expansion stays parked.
- Keep `CoreStatusView` preview-only until an actual app entry point is identified. Native controls provided by macOS, UIKit, WebKit, PDFKit, document panels, contextual text selections, TipKit and share extensions require runtime inspection beyond the index below.

## 7 · Source index by file

This mechanical index scans **80 Swift files** under `apple/` at the revision above. **52files** matched at least one pattern. Line numbers use the pinned revision. File links follow the working tree. Use the symbol name if lines have shifted. Values count textual callsites, including repeated conditional branches and declarations in previews. A single call can produce many controls or none. These numbers are neither counts of unique screens nor a coverage percentage.

The scan matches single-line call openings after stripping simple quoted strings and line comments. Multiline calls, forwarding helpers, system commands, platform-specific subclasses, gesture delegates and dynamically built actions need manual inspection. Files are grouped by directory, so shared sources still need their `#if` branches checked separately.

- **Controls** counts SwiftUI buttons, toggles, pickers, text fields/editors, sliders, steppers, share links, links, toolbar items/groups and control groups.
- **Input** counts matched tap, long press, key, submit, hover, drag/drop, gesture and accessibility action modifiers.
- **scenes** includes windows, Settings, menu bar and command groups. **bar** identifies toolbar builders. **route** includes navigation links, destinations and inspector. **native** covers direct AppKit and UIKit menu, item, action, alert, panel and popover construction. **picker** includes SwiftUI transfer and photo modifiers and native file, share, print and alert panels.
- **context**, **swipe**, **confirm**, **cover** and **tip** identify context menus, swipe actions, confirmation dialogs, full-screen covers and popover tips. The other labels match their SwiftUI names.

**Source totals** · controls 1182 · interaction 73 · scenes 15 · sheet 46 · cover 3 · popover 18 · tip 6 · alert 33 · confirm 16 · context 42 · swipe 13 · menu 92 · bar 51 · route 18 · picker 11 · native 74

### Mac

| Source | Controls | Input | Presentation and menu line numbers |
|---|---:|---:|---|
| [BereanMacApp](../../apple/BereanMac/BereanMacApp.swift) | 38 | 0 | **scenes** 26, 50, 54, 67, 74, 83, 87, 107, 112, 120, 129, 133, 144, 190 · **sheet** 35, 38, 41, 44 |
| [ChapterTextView](../../apple/BereanMac/ChapterTextView.swift) | 0 | 0 | **native** 1436, 1771, 1772, 1797, 1799, 1886 |
| [ESwordImportView](../../apple/BereanMac/ESwordImportView.swift) | 11 | 0 | **bar** 28 · **picker** 119 |
| [MacPaneCanvas](../../apple/BereanMac/MacPaneCanvas.swift) | 2 | 7 | — |
| [MacRootView](../../apple/BereanMac/MacRootView.swift) | 10 | 1 | **sheet** 70, 97 · **alert** 100, 101 · **bar** 27, 53 · **route** 32 |
| [MacTabContentHost](../../apple/BereanMac/MacTabContentHost.swift) | 2 | 0 | **menu** 27 · **bar** 21 |
| [NoteReferenceHover](../../apple/BereanMac/NoteReferenceHover.swift) | 0 | 0 | **native** 88 |
| [PresenterView](../../apple/BereanMac/PresenterView.swift) | 11 | 0 | **menu** 408 |
| [RichNoteEditor](../../apple/BereanMac/RichNoteEditor.swift) | 0 | 0 | **native** 833, 838, 844 |
| [Sidebar](../../apple/BereanMac/Sidebar.swift) | 77 | 8 | **sheet** 148, 173 · **popover** 475 · **alert** 174, 183 · **confirm** 180 · **context** 142, 401, 520, 651, 750, 1017 · **menu** 275, 576, 678, 684, 756, 762, 1035, 1045 |

### iPhone

| Source | Controls | Input | Presentation and menu line numbers |
|---|---:|---:|---|
| [BereanIOSApp](../../apple/BereanIOS/BereanIOSApp.swift) | 0 | 0 | **scenes** 20 |
| [IOSChapterTextView](../../apple/BereanIOS/IOSChapterTextView.swift) | 0 | 0 | **native** 1208, 1210, 1215, 1222, 1226, 1232, 1241, 1252, 1255, 1258, 1259, 1260, 1261, 1343, 1347, 1350, 1356, 1358, 1368, 1372, 1378, 1384, 1393 |
| [IOSPresenterView](../../apple/BereanIOS/IOSPresenterView.swift) | 1 | 1 | — |
| [IOSRootView](../../apple/BereanIOS/IOSRootView.swift) | 113 | 3 | **sheet** 216, 335, 345, 352, 355, 368, 381, 391, 1102 · **cover** 336, 342, 349 · **tip** 557 · **alert** 1747, 1753, 2059 · **confirm** 1758 · **context** 1470, 1558, 1688, 1810 · **swipe** 1461, 1467, 1681, 1687, 1822 · **menu** 691, 732, 741, 765, 766, 785, 1205, 1206, 1215, 1224, 1255, 1573, 1697, 1832, 1844 · **bar** 335, 360, 384, 1105, 1731 · **route** 889, 1377, 1405, 1728 |
| [RichNoteEditorIOS](../../apple/BereanIOS/RichNoteEditorIOS.swift) | 0 | 0 | **native** 227, 228, 245, 249, 252, 266, 267, 268, 272, 275, 299, 308, 327, 335, 337, 339, 667, 678, 682, 683, 685, 689, 690, 691, 692, 693, 695, 698, 703, 706, 712, 714, 716, 763 |

### Shared

| Source | Controls | Input | Presentation and menu line numbers |
|---|---:|---:|---|
| [ChatViews](../../apple/Shared/ChatViews.swift) | 47 | 1 | **alert** 105, 110, 115, 134, 339 · **confirm** 127, 137 · **context** 53, 182, 482 · **menu** 185, 510 · **bar** 86, 328 |
| [CompareView](../../apple/Shared/CompareView.swift) | 56 | 5 | **sheet** 1386, 1412 · **popover** 2778, 2843, 2843, 3266 · **context** 3135 · **menu** 1509, 1519, 1537, 1542, 1561, 3080, 3263, 3525, 3555 · **bar** 1357, 1374, 1392, 1399 |
| [CoreStatusView](../../apple/Shared/CoreStatusView.swift) | 2 | 0 | — |
| [CrashReporter](../../apple/Shared/CrashReporter.swift) | 2 | 0 | — |
| [CustomReaderThemes](../../apple/Shared/CustomReaderThemes.swift) | 9 | 1 | **menu** 149 |
| [DailyNoteCalendar](../../apple/Shared/DailyNoteCalendar.swift) | 23 | 1 | **sheet** 79 · **popover** 205 |
| [DailyNotesMonth](../../apple/Shared/DailyNotesMonth.swift) | 5 | 0 | — |
| [GettingStartedChecklist](../../apple/Shared/GettingStartedChecklist.swift) | 4 | 0 | **context** 147 · **swipe** 152 · **bar** 160 |
| [GoSheet](../../apple/Shared/GoSheet.swift) | 18 | 1 | **sheet** 48 · **context** 314 · **bar** 46 |
| [HistoryView](../../apple/Shared/HistoryView.swift) | 16 | 1 | **confirm** 158 · **context** 408 · **swipe** 430 · **menu** 252, 253 · **bar** 147 |
| [IOSBrowserSearchDock](../../apple/Shared/IOSBrowserSearchDock.swift) | 5 | 1 | — |
| [IdiomViews](../../apple/Shared/IdiomViews.swift) | 17 | 1 | **sheet** 63 · **bar** 126, 211 |
| [LexiconSearchView](../../apple/Shared/LexiconSearchView.swift) | 6 | 2 | **context** 260 |
| [NoteDraftRecoveryView](../../apple/Shared/NoteDraftRecoveryView.swift) | 7 | 0 | **bar** 50, 121 · **route** 26 |
| [NoteFileTransfer](../../apple/Shared/NoteFileTransfer.swift) | 0 | 0 | **picker** 32, 56, 78, 87, 147 |
| [NoteImageInput](../../apple/Shared/NoteImageInput.swift) | 0 | 0 | **picker** 58, 66 |
| [NoteLookupResult](../../apple/Shared/NoteLookupResult.swift) | 1 | 0 | — |
| [NotesHome](../../apple/Shared/NotesHome.swift) | 94 | 4 | **sheet** 450, 454, 473, 950 · **alert** 497, 510, 527 · **confirm** 523, 535, 545 · **context** 425, 438, 940, 1220, 1779, 1781, 1910 · **swipe** 1784, 1785, 1915, 1916 · **menu** 408, 683, 755, 1224, 1554, 1836, 1851, 1859 · **bar** 386, 467, 487 |
| [NotesViews](../../apple/Shared/NotesViews.swift) | 87 | 5 | **sheet** 944, 962 · **tip** 1076 · **alert** 699, 909, 919, 927 · **confirm** 3512 · **menu** 865, 1019, 1050, 1088, 1094, 1114, 1123, 1159, 1168, 1182, 1204, 1319, 3436 · **bar** 908, 956, 3508 · **picker** 644 |
| [OnboardingView](../../apple/Shared/OnboardingView.swift) | 4 | 0 | — |
| [PassagePicker](../../apple/Shared/PassagePicker.swift) | 22 | 2 | **sheet** 267 · **menu** 483 · **bar** 274 |
| [PdfViews](../../apple/Shared/PdfViews.swift) | 49 | 2 | **sheet** 354, 356, 451, 456 · **alert** 163, 460 · **confirm** 168 · **context** 140, 598, 620 · **swipe** 142 · **menu** 477 · **bar** 159, 381, 459 · **route** 449 · **picker** 52, 61 |
| [PrintPreferences](../../apple/Shared/PrintPreferences.swift) | 9 | 0 | — |
| [ScriptureSearchView](../../apple/Shared/ScriptureSearchView.swift) | 59 | 6 | **sheet** 501, 505 · **popover** 650, 765 · **context** 1513 · **menu** 861, 1299, 1542 · **bar** 488, 515 |
| [ScriptureView](../../apple/Shared/ScriptureView.swift) | 69 | 4 | **sheet** 1097, 2146, 2207, 3056 · **popover** 1705, 2261, 2262, 2284, 3053, 3653 · **tip** 1643, 1920, 2309 · **menu** 1747, 1815, 1936, 1939, 2317, 3837 · **bar** 1021, 2168, 2212, 2231, 3061 · **route** 2178 · **native** 3496, 3497, 3500, 3511, 3512, 3537, 3538 |
| [SettingsView](../../apple/Shared/SettingsView.swift) | 54 | 0 | **sheet** 19 · **alert** 349 · **confirm** 354, 497 · **menu** 341 · **bar** 423 · **route** 42, 45, 56, 61, 64, 67, 70, 73 |
| [StickyNotes](../../apple/Shared/StickyNotes.swift) | 9 | 1 | — |
| [StudyInspector](../../apple/Shared/StudyInspector.swift) | 16 | 4 | **popover** 1301 · **context** 1193 · **menu** 186 |
| [StudyPassageTags](../../apple/Shared/StudyPassageTags.swift) | 4 | 0 | **sheet** 50 · **context** 86 |
| [StudyTrailView](../../apple/Shared/StudyTrailView.swift) | 73 | 1 | **sheet** 380, 386, 389, 1172, 1307 · **alert** 88, 94, 373, 395, 1093, 1219, 1310, 1318 · **confirm** 99, 392 · **context** 165, 739, 1282 · **menu** 175, 403, 497, 504, 599, 747, 769, 1294, 1412 · **bar** 72, 1080, 1211, 1304, 1382 · **route** 83, 155 |
| [StudyViews](../../apple/Shared/StudyViews.swift) | 67 | 3 | **popover** 1011, 1218 · **context** 424, 457, 478, 889, 1752 · **menu** 691, 1478 · **bar** 679, 1959 |
| [TabCleanupView](../../apple/Shared/TabCleanupView.swift) | 18 | 0 | **context** 167 · **menu** 119 · **bar** 216 |
| [TagGraphView](../../apple/Shared/TagGraphView.swift) | 22 | 5 | **menu** 363, 423, 520, 530 |
| [TagManagerView](../../apple/Shared/TagManagerView.swift) | 20 | 0 | **alert** 38, 98 · **confirm** 107, 110 · **context** 90 · **swipe** 92 · **menu** 125, 132 · **bar** 26 |
| [VerseTagViews](../../apple/Shared/VerseTagViews.swift) | 9 | 1 | **alert** 130 · **context** 176 · **bar** 125 |
| [WorkspaceDisplay](../../apple/Shared/WorkspaceDisplay.swift) | 3 | 1 | — |
| [YouTubeTabView](../../apple/Shared/YouTubeTabView.swift) | 11 | 0 | **popover** 152 · **tip** 170 · **menu** 173 · **bar** 72 |
