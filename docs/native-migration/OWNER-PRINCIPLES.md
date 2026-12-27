# Current owner principles

**December 26 · CC73.** Deliver the Mac app at `/Applications/Berean Native Dev.app` alongside untouched `/Applications/Berean.app`. After all three signed builds in ~/Berean-native run `npm run native:mac:install -- --built` there, verify the installed app and include the Applications launch path. The standalone rebuild command is `npm run native:mac:install`. Do not force quit any owner process. Phone discovery now uses Xcode JSON. Use `npm run native:ios:device -- --check` without installation or `npm run native:ios:device` for owner installation. These supersede older launch instructions.

**December 26 · CC73.** The owner approved all four recommended design groups without exclusions. See [delivery log](DESIGN-DELIVERY.md). This supersedes the CC72 design hold. Approval is for development, not merging or production rollout.

**December 22 owner override · voice only.** The native apps must have no AI features except voice. Do not revive Ask Berean, model selection, Ollama, embedding/indexing proposals, generated summaries or answer generation from older tasks. Preserve saved records and deterministic search, links, Study Trail, notes and personal Messages. Keep Berean Voices work, with no Apple voice fallback. See [completion checklist](COMPLETION-CHECKLIST.md) and [reader stress checks](READER-STRESS-2026-12-22.md).

December13 owner steering — Desktop Notes search field and related controls stay at the top while typing, loading, showing matches or no results; never center the complete search UI. Keep native Mac organization and appropriate empty-state placement within the remaining results area. Applies to Notes browsing, distinct from the existing floating command-search panel.

## December 12 — latest navigation and workspace direction

Ordinary **desktop Advanced Search** result activation replaces the current tab, just as on iPhone, even when the destination is already open elsewhere. This supersedes the earlier desktop fresh-reader policy for Advanced Search only. Preserve Search's return anchor and Back/Forward history. Explicit Open in New Tab remains separate; do not extend this supersession to unrelated desktop document links.

iPhone Back/Forward drags should progressively reveal the actual destination page/card. A title or progress cue alone does not meet this request. Previewing must not navigate the model, change tab count or write preview images to the library/sync. Retain cancellation and source-visit guards. December12 Simulator acceptance covers one captured Genesis→Recognitions return, normal Back/Forward and short cancellation; cache misses, accessibility and physical-device breadth remain open.

Desktop workspace context actions must work on the clicked workspace without opening it first or implicitly changing the active workspace/tab. Compare's per-column passage controls should float over content on both platforms, with coherent overflow actions; improve choppy scrolling from measurements without widening columns merely to fit controls. iPhone Advanced Search scope lists should reach the bottom under floating Find with content-only final-row clearance; desktop scope layout stays unchanged.

Quick navigation should understand `rec 7 6` / `rec7 6` as Recognitions of Clement Book7, Chapter6. Sensible named Hermas section shortcuts should share the same resolver across Go, pickers and Search. Preserve canonical IDs, explicit edition/corpus validation, single-number conventions and existing aliases; reject invalid new compound addresses rather than guessing a different book. [Current implementation and scoped evidence](OWNER-UX-2026-12-12.md).

**December11 iPhone Find/navigation —0f6e41e0.** Find floats directly above the keyboard; reader dock and verse actions yield while it is open. Ordinary Go/search/verse/Strong's navigation stays in the current tab, including matching open destinations; a direct Go workspace-switch shortcut was removed. Search keeps full-height results/filters and now has a visible native Back button. Only explicit New Tab adds a tab. Compare picker results/dismissals are openingUUID/visit qualified. All3 builds/signatures and scoped Mac/iPhone acceptance passed; full Search sheet, delayed callback/accessibility matrix and physical crash confirmation remain open. [Evidence](IOS-SEARCH-2026-12-11.md).

**Required input-restoration check (owner, December11).** Before every handoff, pause, usage/context limit or AI switch, restore any temporary keyboard/input/access changes and verify the resulting state. Never leave the owner's normal keyboard unusable. Record the initial state before changing input routing; release Device Hub/Simulator keyboard capture after test typing so keys return to the Mac. Capture Keyboard OFF means simulator capture is released, not that the user's keyboard is disabled. Preserve macOS Accessibility/Input Monitoring permissions; do not toggle permissions as test cleanup. Verify live state rather than assuming a click worked, and record anything that could not be restored. Latest actual check: Device Hub Capture Keyboard OFF, simulator returned to Home; no OS access permissions changed.

Curated from the owner’s direct instructions through 2026-11-23. Read with [AI-CONTINUITY](AI-CONTINUITY.md). This is a living decision record: add new instructions and explicit supersessions, preserve the reason for a change, and verify implementation separately in [TASKS](TASKS.md)/[parity](FULL-FEATURE-PARITY.md). These principles do not mean every feature is finished.

## Mission and continuity

Build substantial actual native Swift improvements in **both macOS and iPhone**, preserving the original Electron/Capacitor functionality and data compatibility. Better native workflows are welcome; recreating clutter or bad behavior is not mandatory pixel parity. Keep the legacy apps buildable. Do not substitute another Claude prompt or an audit for implementation. Work iteratively for sustained periods, test real interactions, and keep durable notes for every successor AI. HANDOFF is the one entry point the owner gives Claude.

Protect production data/sync/identities and existing review guards. The owner permits ordinary reversible implementation/testing/pushing draft work; do not keep stopping to ask whether to continue. Do not merge under that broad permission. Do not claim completion, verification or background work that evidence does not establish. No quota resets.

**Install-ready handoff (2026-11-23).** Every AI must prepare and verify the native Dev build in `/Users/roywe/Berean-native` before handing the work back to the owner for use. The final reply gives simple Terminal commands for Mac and iPhone. Follow the [install-ready checklist](INSTALL-READY-HANDOFF.md) and report any platform that remains blocked or unverified.

## Reading and native controls

- **December 11.** Compare passage controls should have the regular reader's floating, interactive glass appearance, with the same anchored passage browser. Preserve clear LXX identification, chapter arrows and drag ownership; a matching browser alone does not satisfy the visual request.

- **December 10.** Clicking or tapping a verse keeps the source reading position, including at the chapter bottom. Keep actions floating and let the reader scroll deliberately. This supersedes earlier automatic selection reveal. Mac Compare Presenter shows every available passage in order, with distinct audience panes and separate coverage outlines. This supersedes selected-only output. Compare columns use the normal passage picker with a visible edition badge for LXX. Keep Strong’s numbers in the Study Panel readable, including inline links. [Implementation and acceptance](COMPARE-MOTION-2026-12-10.md).
- Minimal, coherent native controls. Use glass/translucency where it helps floating chrome and grouped controls; retain contrast and readable Scripture. Do not turn everything into opaque panels or random materials.
- Scripture top bars and find/selection controls genuinely float **over** flowing verse text. Add only the scroll clearance needed to reach the final content; do not end the reading text above the action bar. Top background lets Scripture remain visible/translucent.
- Keep the Mac passage/book picker in the top bar. Keep sidebar toggle and Back/Forward grouped in the sidebar title area, including its collapsed behavior. The owner explicitly reverted relocations; do not move them again without a new reason/direction.
- Remove unnecessary carets (passage/layout/actions controls as specified). Group related toolbar actions, avoiding a long undifferentiated row. Uniform icon weight, neutral styling and coherent hover treatment; Share/Highlight should not arbitrarily use different colors/materials.
- **Latest cursor direction supersedes the old “hand everywhere” goal wording.** Use stable native cursors appropriate to the actual hit: ordinary arrow on empty sidebar/Notes space, I-beam on text, resize on dividers, clickable/link affordances where appropriate. No flicker, giant ancestor hand regions or global cursor forcing. Native menus must own hover feedback on the control, not a non-live label.
- Tab/chapter returns should appear ready at the saved position, with no top-bar flash, delayed scroll jump, inspector reopen animation or repeated loading flicker. Audit every tab family and state, not just Scripture once. Strong’s/LXX toggles retain the user’s reading anchor. Scrolling and release/momentum/pull behavior must remain smooth. Chapter pulls must work in short chapters and all supported texts, including LXX; slow pulls must not immediately disarm/disappear.

## Selection, annotations and references

- Adjacent selected verses form one rounded dashed outline, faint interior fill and a slow unobtrusive moving dash. Respect reduced motion. This must look distinct from native text selection.
- Verse action bar is minimal, spaced, native/glassy, with consistent buttons and hover feedback; it must float without reserving the verse-text area. Compare selection should use the same pattern.
- Native text selection copies/highlights actual verse text, excluding verse numbers, gutter padding, trailing line space and controls. Keep continuous cross-verse selection. Strong’s links remain individually tappable/clickable.
- iPhone can select several verses by tapping **body text or number**, with visible actions; a single-number-only selection workflow is insufficient.
- Tags should not disrupt reading. Indicators must truthfully distinguish attached notes, related passages and mentions elsewhere. Hover should show the actual cited passage from the verse note. A chapter tag/reference must not be presented as an attached note. Latest source1f4e7361 separates these categories; do not restore the generic dot/note labeling merely from an old design document.
- Cross-reference sections open by clicking the row/section, not just a tiny caret. Source choices are direct source names without redundant “Cross reference source” wording. Filter controls are compact, accessible and visibly interactive. Copy is called Copy and includes no edition label unless LXX, as requested.
- Single-book texts (such as Apocalypse of Elijah) open their chapters directly; single-chapter books open the passage. Do not ask the user to choose a text again after choosing it. Keep uncommon writings/prologues reachable.
- LXX Psalms show superscription and opening body together consistently with the reader’s intended numbering. Keep raw stored annotation identities intact; use shared mapping for display/navigation/Compare/copy/previews/Notes. Other LXX/KJV differences should be quiet, understandable metadata, not distracting clutter. DATA-01 Hebrew article reuse is a data-pipeline issue, not license for an app-side content guess.

## Tabs, workspaces and command search

- Reduce tab/workspace accumulation and the burden of unnamed workspaces. Ordinary reading/search/navigation should not feel like constant New Tab creation. Use discovery, previews, filtering, intentional reuse and reversible archive/cleanup; never silently delete the owner’s study context.
- iPhone dock is minimal and icon-focused, with no unnecessary button text or big New Tab-centered workflow. The Scripture header also omits the edition name except LXX. Preserve useful fluid iPhone chrome behavior without making state restoration reanimate. Modern creative changes are allowed if functionality remains easy to find.
- In tab rows omit the text/edition badge except LXX. Keep badges away from titles so they do not cause premature ellipsis. Pinned/LXX trailing affordances make room for Close on hover, retaining their resting alignment.
- Tab filters include tab types and are simple to navigate. Double-clicking empty tab-bar space opens floating search for a new tab.
- Command-L edits/replaces the **current tab**, across tab-type combinations, prefilled with its current location/query/title selected. It must not create a tab or switch/edit a different existing match instead. Explicit New Tab remains intentional. Test combinations and history.
- Floating search is Raycast-inspired, glassy, top-anchored while typing, auto-focused, hover-selectable and dismissible by outside click/Escape. Input text is modestly sized. Footer controls are taller, comfortable pills; show action labels such as Switch to Tab/Open in New Tab when accurate, and the Actions Command-K shortcut rather than a caret. Dim the whole window/title chrome consistently without an overly dark/opaque backdrop.
- Advanced search scope/Options belong together at the right of or inside the search field, with organized unclipped filters. Search controls stay at the top when no results are found. All Texts means every installed text; matched substrings should be highlighted, not only whole-word matches.
- Find floats below the top controls, is glassy, opens on type-to-find in Scripture and dismisses after inactivity without stealing editing input. Back/Forward must restore the prior search/result anchor and scroll position immediately; opening Scripture from Lexicon must preserve Lexicon in history.

## Notes and Lexicon

- User-facing name is **Notes**, not Notes Home. Home/folders feel like a spacious, clean native Notes app. Simplify duplicate filters; full folder rows are easy to open. Empty folders center their empty state both ways; nested folders default collapsed with clear expansion.
- Daily Notes need calendar-oriented discovery and date-aware creation; Verse Notes can create notes. Preserve daily-date keys and existing note identities.
- Rich clean editing, normal note/system font except actual code, real formatted tables, accessible quick formatting and pleasant keyboard shortcuts. No Markdown viewer/eyeball toggle. Markdown syntax may be a typing shortcut, but raw formatting markers should not be the visual editing experience.
- Keep saved Markdown/source compatible. Formatting must not reserialize whole notes, break tables, rename wiki identities or disturb user text. Use safe UTF16 edits and coherent Undo/Redo. Table controls become row/column actions in a cell; paragraph/nested-block insertion must not split a table row.
- Automatic Scripture/Strong’s links, suggestions, visual blocks and backlink tracking are **separate features**. Respect settings and original grammar; do not call a plain link or manually inserted text full automatic-block parity. Scripture blocks need canonical-text verification, safe async invalidation and legacy threshold semantics. The preserved draft is not delivered code.
- Notes inspector needs clear groups, compact scope/sort, an accessible filter in/near search, small chapter scope control, and useful references/tags without dense clutter. Share menus/popovers anchor at their button, not window center. Version history should look native and readable.
- Lexicon/side panel need consistent edition/book/filter structure and readable occurrences, matched-word highlighting (including partial-word search matches), visible Strong’s link affordances, and a native search-Scripture action. Avoid repeated Strong’s labels; navigation buttons belong with the top controls. Info button matches the control family. Preserve natural English/Hebrew selection direction.
- Read Aloud must use the intended higher-quality neural voice pipeline. **Do not use Apple system voices as the app’s Read Aloud fallback.** This does not remove accessibility support.

## Compare and broader layout

- Grab/reorder whole Compare sections naturally, with no dedicated little drag handle. The rendered block lifts as a unit with its actual look and pickup offset; do not center the cursor or leave a stationary imitation behind. Preserve verse numbers, colors and other columns.
- Closing the last additional Scripture split disables Compare. Do not offer nonexistent chapter/edition combinations (for example a missing LXX New Testament chapter). Selection/actions work independently for each compared text.
- Dragging an existing tab onto content with a split preview must eventually work for all intended tab combinations and persist safely. Current model/focus tests alone are not proof of live hosts, editors, drag preview, routing or persistence. Follow [TAB-SPLIT-DESIGN](TAB-SPLIT-DESIGN.md).
- Sidebar/study pane minimum widths must contain their controls; dividers need a stable resize cursor. Preserve the owner’s current layout when testing.

When an item is improved, retain this principle, update the evidence/status and record deliberate replacements. Do not silently revert a working choice to a stale screenshot or a different AI’s default taste.

## 2026-11-21 — iPhone Scripture top edge

Owner explicitly requests no full-width top-bar blur on iPhone Scripture. Keep text clear between floating controls; only the individual glass controls blur text beneath their bounds. This supersedes any broad automatic top scroll-edge blur. Preserve existing Mac toolbar design. Owner also reported a physical-phone termination watchdog; investigate actual lifecycle evidence and do not dismiss it as harmless or claim simulator tests prove hardware stability.

## 2026-11-21 — Faster desktop search and wider iPhone Scripture

Owner observes titlebar dimming ahead of content and a slow floatingsearch open. Dim together in one presentation update; opening should feel immediate while retaining glass, autofocus, CmdLselection, outsideclick and Actions. Owner requests slightly reduced iPhoneScripturesidepadding so verses span wider; retain numbergutter/selectionoutline and distinctwidthpresets. Macreadingwidthunchanged.

Owner clarification (2026-11-21): the reduced Scripture margins apply to iPhone only. Verified change 0d6c0ad3 changes phoneInset from 12/20/32 to 8/14/26; only IOSChapterTextView consumes it. Mac ChapterTextView still uses max(20, (width - macMaximum) / 2), with unchanged 920/760/600 width caps. Do not propagate the phone reduction to desktop. No desktop rollback was needed.

Owner steering (2026-11-21): iPhone Compare must remain side-by-side columns, including narrow screens. Preserve column identity and useful reading width; allow horizontal movement for extra columns instead of vertically stacking editions/whole passages. Keep synchronized verse alignment, independent passage controls, selection/actions and accessibility intact.

Owner resumed 2026-11-21: iPhone Strong’s must be easy to discover, preferably to the left of the passage picker. Audit excessive top gaps that change after app foregrounding. Long book/chapter names must remain readable with the available controls; avoid crowded or tiny text. These requests are iOS-only.

Owner correction (same resumed session): adding Strong’s and Compare must NOT hide previous/next chapter buttons on iPhone. Keep both arrows visible; adapt the title instead. Supersedes the uncommitted ViewThatFits toolbar fallback that hid arrows.

Owner clarified “wider margins” means wider verse text, with less space at the edges. iPhone-only width presets now use6/10/22pt side insets (previous8/14/26). Desktop width caps920/760/600 and native inset formula remain unchanged.

Owner explicit copy contract (both Mac and iPhone): audit all verse-copy actions against original. Single verse puts reference and verse text on one line. Multiple verses put book/chapter/verse range on first line and each verse on its own following line; preserve fuller original semantics for ranges/gaps/editions and rendering preferences. Do not treat this as iPhone-only.

- 2026-11-22: Note previews must render rich content rather than Markdown source, on Mac and iPhone. Keep code styling where intended; preserve note storage and editing compatibility.

- 2026-11-23: Audit all new Claude work and fix poor behavior/quality. Every AI must continuously record results in HANDOFF and CURRENT-STATE together; historical appends alone do not keep the current handoff usable.

- 2026-11-23: Lexicon occurrence excerpts must keep the highlighted match visible, including narrow Scripture sidepanels. Make Study Trail and Messages easy to access on both apps without clutter or routine new tabs. KJVA passage picker opens at books (currentbook highlighted), with faster access across OT/NT/Apocrypha; single-book texts retain direct chapter access.

- 2026-11-23 follow-up: Passage picker uses concise work-relative names forRecognitions ofClement books (Book1,Book2,etc.) andHermas sections, without changingcanonicalreferences/identities. Auditreferencehovercursors inNotes/Messages andallrelatedrichtext: linkedpassages shouldshowlinkaffordance, ordinaryeditable/selectabletextretainsIbeam. AdvancedScripturesearch andsimilarclickableresultrows need clearrestrainedhoverfeedback.

## November26 desktop passage picker
Keep the Mac three-column search/history, books/chapters and texts layout. Compact phone navigation must not leak into Compare or Notes sheets on desktop. Make desktop books easier to see without replacing its established layout; retain iPhone-specific navigation independently.

## November27 — Search, books and Presenter
Owner reports advanced Scripture Search scrolling choppy; verify actual interaction and restore/history, not source-only smoothness claims. Desktop KJVA books should show two columns inside the established Mac picker so more are visible; retain separate iPhone design. Presenter launch must be easy to find, but use an icon-only presenter/play-window symbol with tooltip/accessibility rather than a labelled toolbar button. Presenter window controls should be individual floating glass with no defined full-width top band; central following-status control is circular. Floating search keyboard shortcut glyphs should use regular weight, preserving size/keycap layout.

November27 follow-up supersedes the intermediate Presenter top-toolbar design: remove visible Presenter window title and put minimal status/zoom/Pause controls in a floating bottom-right group; preserve useful native window controls and keyboard access.

- November27 evening: Presenter should have no visible title and minimal controls, preferably bottom-right. Keep controls easy to discover/use without a defined toolbar band; preserve the named window/menu/accessibility identity.


## November28 — independent tab history and document destinations

**December9 iPhone supersession:** Ordinary navigation must retain the current tab identity: Go submission/recents, Scripture and Notes searches, search results, note verse/Strong’s links, and other destinations must not implicitly create or select another tab. Only an explicit New Tab/Open in New Tab action creates a tab (apart from initializing an empty workspace). Retain Back/Forward history and viewport within the current identity. This replaces the following fresh-document-reader rule **on iPhone only**; desktop document-link behavior remains unchanged. Explicit Switch Tab/workspace selection remains a separate user action. Test across different tab types, pinned tabs and already-open matching destinations; do not infer intent from legacy `newTab`/`reuseTab` booleans.

Latest direct owner steering supersedes old reuse/cross-tab Back preferences. Back and Forward restore pages and viewports only within the current tab identity; new tabs and explicit tab selection never clear another tab’s Forward stack. Closing the active tab prefers the last used live tab in this workspace, skipping closed/foreign IDs. Document Scripture links (Search, Notes, lexicon occurrences, cross references, tags, history/trail) open a fresh reader even when already open. Explicit Go/Switch Tab may focus an existing destination; CmdL replaces the current identity with its own history. Note-return UI and panel-local lexicon Back are distinct actions.

Presenter follow is ephemeral source-scoped viewport sampling, independent of idle durable saves; never write workspace state at display cadence. Compare columns own their passage navigation, without a confusing duplicate primary picker. Book sections derive from installed corpus membership with stable unique IDs; do not silently expand an edition using another development database. Focused note printing saves the live snapshot and respects the originating key window. Native UI checks remain required before claiming visual acceptance.

## November29 latest direct UI steering

- Presenter bottom-button highlight must match Study Trail/Messages; enlarge glyphs a little without increasing bar height. Shared target/background, not a separate icon-only hover patch.
- Floating-search footer buttons need visible, quiet hover feedback. Retain the existing glass, pleasant keycaps and comfortable height; keep action labels visible.
- Passage-picker books should be3columns on iPhone when they remain readable and2on desktop; apply shared logic where appropriate. Wrap long names and use fewer columns for constrained/large-type layouts rather than shrinking or clipping.

- 2026-11-30: Advanced Search text filtering must feel simpler and look better on both iPhone and Mac. Remove three-dot action buttons from result rows; retain useful actions through the row's native context menu. Improve other related elements thoughtfully and research native patterns; do not reduce scope correctness or hide installed texts to make the interface appear simpler.

December5 reaffirmation: Advanced Search text/book/chapter filters should be easy to navigate and select on both platforms, with obvious current scope and minimal scrolling/steps. Preserve underlying search capabilities; prioritize actual interaction checks.

## December7 — Reachable search and testament selection
Owner requests direct, easy Old Testament, Apocrypha and New Testament filters, with **Old Testament → Apocrypha → New Testament** in every native group ordering. Preserve explicit reverse result sorting and within-group corpus order. Owner endorses exploration of a Mail-like floating bottom glass search capsule, already familiar from the text switcher, on suitable iPhone list screens. Reorganize related controls coherently; do not stack another permanent dock over existing Tabs/Go/More or change the established desktop passage picker into the phone design. Go must replace the current tab even across types or when the destination already exists elsewhere; explicit New Tab is separate.

December7 clarification: every floating search placement must actually **overlay scrolling content** and reclaim layout space, matching the Mail example. Adjust redundant headers/footers rather than merely moving a reserved search row to the bottom. Use scroll-content-only end clearance so the final row remains reachable; individual glass bounds may blur behind them, not a new full-width opaque band.

December7 latest steering: owner explicitly expects floating local search in **Tabs and Notes**, and suitable other areas, with more consistent glass. Reclaim content space and integrate controls; preserve readable content rather than making every content card translucent. Keep local filtering distinct from Go/current-tab navigation.

December7 latest: defer PDF Library work for this pass. iPhone Notes should have compact floating native title/controls and content higher; chapter/history swipes need visible progress and cancel-by-retract before release. Tab previews should feel quiet/native rather than colored-header boxes. Presenter performance acceptance must exercise main-reader scrolling as source, not only local audience scrolling; preserve independent zoom/Pause/local control and measure/observe rather than infer smoothness from compilation.

## December10 — equivalent edition selections and reachable creation

Desktop KJV/LXX switching must map selected verse(s) and preserve the equivalent visible reading position. An untouched flip back restores the exact original selection even where mapping is many-to-one; an explicit selection edit invalidates that shortcut even if later changed back to the projected set. Scroll movement alone does not invalidate selection restoration. Use bundled verified raw identities and prepared rows, not same-number guesses for known structural differences. iPhone New Tab must be reachable without scrolling a long tab list; retain minimal explicit creation rather than encouraging automatic new tabs.
