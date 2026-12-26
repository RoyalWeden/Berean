# Native tab-to-page split audit

**December 26 · CC74m.** Keep per-row hit geometry and menu actions separate from the rest of the sidebar. Passed 182 ordered drops, 182 mounted Mac pairs and 182 mounted iPhone pairs. Real operator drags are separate evidence. [Evidence](DESIGN-DELIVERY.md).

**December 26 · CC74l.** On iPhone keep one live document. Place paired tabs above the navigation stack so both navigation and a selected first line remain visible. Re-resolve the target on tap. Ending a pair must preserve the two workspace tabs and their own history. [Evidence](DESIGN-DELIVERY.md).

**December 26 · CC74k.** Supersedes the December 21 provider transport. The active tab drag stays within its window. It never starts an NSItemProvider or exports a tab. Keep the scrolling list as gesture owner, track the pressed row by ID, preview both final rectangles and revalidate on release. Verify the gesture separately from page-handler and direct mount checks. [Evidence](DESIGN-DELIVERY.md).

**December 26 · CC74j.** A removed active pane hands focus to the sibling filling the space. The Mac list realizes visible rows and reuses a validated workspace index while dragging. Cached metadata must expire on tab content or identity changes, including replacing a document in an existing ID. Measure actual editor permissions and origin-relative offsets when checking secondary panes. [Evidence](DESIGN-DELIVERY.md).

December 22 · Recursive sizing preserves preferred ratios through compact fallback. Only the active pane owns editing and navigation. Live Notes lists share a revision snapshot weakly held by AppModel. Verify physical divider and drop interaction separately. [CC68](INTERACTION-AUDIT-2026-12-22.md).

## December 22 · CC67 live panes

This replaces the earlier single-document status. MacStudyPanes belongs to one MacRootView. WindowPanes rebuilds from the current workspace and reconciles selection and duplicate note IDs before rendering. A filtered source can split without reordering hidden rows. PageDrop accepts only the active drag marker. The destination is calculated in page coordinates. Neutral centers cancel, and commit revalidates. The split uses 320 × 235 point minimum leaves and 8 point gaps. Under minimum size it preserves the tree with a focus switcher. The secondary host deliberately isolates toolbars and uses first click to focus. Do not send editor commands to an inactive pane. Do not turn the pane close button into a tab close.

Keep GeometryReader around the split. Letting a stack of offset children feed minimum window sizes back into the split caused a fatal AppKit constraint loop. Validate with two live Scripture views and with two different notes, including a failed save. The phone keeps a compact pair and one mounted host. No persisted schema or sync changes. Recheck navigation across closures, background audio, narrow palettes, stale editors, drag release, workspace restoration and resizing before claiming parity. [Run evidence](INTERACTION-AUDIT-2026-12-22.md).

## December 21 · CC66 sidebar transport

Supersedes earlier descriptions of plain-text Mac row reorder. SidebarTabDrag now has a registered workspace-tab data type and per-drag marker. Only the ephemeral marker bytes are advertised. Keep the current live payload in memory. SwiftUI receives the declared type, validates the marker, scopes to its own window and workspace and stages movement until commit. Filtered rows remain excluded. For page integration move this state to a stable window owner, allow filtered drag sources without hidden-row reordering, discard row previews on exit into a document and consume the same session once. Never commit a pending row move on a page drop. Preserve sidebar pin transitions and the native release gate. The page drop target and real split renderer remain unimplemented.

## December 21 · CC65 live document and drag checks

The iPhone and Mac now each have an explicit tab content host. Both still render one active document. The December 15 notes below describe earlier code.

- Reconstruct PaneDocuments from current workspace tabs before each edit, drop, restore or document conversion. Use PaneLayoutHistory.transition for live commands and validate the candidate with proposed tab states before changing documents. The lower-level tree API still sees IDs alone. Multiple stored tabs for one note are legitimate. Two live leaves for one note are refused even in compact mode. Unrelated lists and Scripture links do not own that editor.
- Retain one PaneDropSession per local drag. Pass viewport coordinates to hover. The closest leaf edge uses a 24% band capped at 120 points and a 12-point maximum tolerance. A neutral center, divider or the source leaf clears the preview. Draw only a returned destination, clear on errors and cancel on exit, window loss, Escape or workspace changes. A drop consumes the session, recomputes live geometry and checks the displayed preview. An existing source leaf moves rather than duplicating.
- Next wire a private, process-local drag type in Sidebar. An isolated AppKit provider probe (build/apple/cc65/tab-provider.swift) round-tripped the private type and rejected verse text, plain IDs and file URLs. No live drag verified. The current .text delegate relies on a remembered ID after a cancelled drag. Protect filtered rows, pin transitions and ordinary reorder. Do not let Compare drags or plain text enter that path. A decoded payload is insufficient to authorize a drop. Keep the same session instance and bind its lifetime to the native drag. No global cursor or input capture.
- The model does not cover a second window or a verse-note sheet opening the same note. Coordinate those editors and native save handoff before simultaneous rendering. Exercise failed draft save, duplicate editor refusal, scoped commands, inspector and find focus, resize and compact switching. No persistence or sync changes.

December15 source revalidation (fd194fd0): this remains unfinished user-facing work, now queued as CC57. MacRoot.detail still supplies one active tab to MacTabContentHost. iOSRoot.content still switches on global activeTab; its StudyInspector dismissal and browser dock callbacks also qualify that global identity. PaneLayout commandTarget/accepts/select/history already exist. Reuse them; separate content identity, focused commands/toolbar/inspector and guarded note first-responder handoff before mounting background leaves. Do not mistake this audit or Notes context work for enabled split UI. Current CUA unavailability limits acceptance, not authorization to implement safe prerequisites. All-family/persistence/data gates below remain authoritative.

Checkpoint: 2026-11-19. Status: pure pane model implemented/tested; user-facing split UI not implemented.
User requirement: drag an existing sidebar tab onto a page, see a live split preview, then drop it into a real split. All tab types and combinations must work. This is a generic tab compositor, not another Scripture study-panel preset.

## What the current code actually does

- `apple/BereanMac/MacRootView.swift`: `detail` supplies ONE active tab ID to `MacTabContentHost.swift`. The extracted host switches on that explicit document. Scripture, Notes, Lexicon, Search, Calendar, History and Tags have different roots and toolbar ownership.
- `apple/BereanMac/ScriptureLayouts.swift`: HSplitView/VSplitView presets compose one Scripture tab with StudyPanel views derived from that SAME tab. They cannot host an unrelated Notes or Search tab. Preserve these layouts inside a Scripture leaf; do not overload them as the new generic split tree.
- `apple/BereanMac/Sidebar.swift`: row drag exports plain text tab ID through NSItemProvider. TabDropDelegate uses in-process dragging state to reorder/pin rows. There is no page drop target or pane preview. Filtering currently removes the drag modifier, so filtered tabs cannot yet start this workflow.
- `apple/Shared/AppModel.swift`: activeSpace + one activeTabId per space drive commands, Go/Back/Forward, save, selection and inspectors. These must be routed to the focused pane. Selecting another pane must not silently replace its sibling or rewrite the sidebar ordering.
- `Packages/BereanKit/Sources/BereanWorkspace/Tabs.swift`: persisted tabs have stable IDs and JSObject state preserving unknown tab fields. TabType includes bible, note, lexicon, youtube, search, pdf, tags, history, settings, calendar. Unknown raw types may also exist.
- `Packages/BereanKit/Sources/BereanWorkspace/WorkspaceSnapshot.swift`: parsed tabs preserve their raw objects, but the workspace serializer enumerates top-level fields. Do NOT assume a new top-level layout key survives an old-client parse/save. Prove preservation or keep the first layout persistence device-local.
- `AppModel.legacyDefaultPanelLayout`: native snapshots currently write the old fixed Bible/Notes mosaic default. Replacing this with arbitrary tab IDs without a compatibility contract would corrupt the meaning of an existing field.
- Legacy `src/components/shell/PanelLayout.tsx` is a comparison source, not authority to remove native tab state or production data.

## Interaction contract

1. A tab is a document identity. Dragging it into a split reuses that tab, without creating a tab or workspace. No duplication on drag enter or hover.
2. At a valid page edge, show a translucent preview of the destination rectangle and a restrained separator. Keep the existing page readable. An unsupported/invalid drop has no preview and no mutation.
3. Preview left/right/top/bottom relative to the target LEAF, not the whole window when a nested leaf is targeted. Neutral center cancels the split preview; center replacement/merge must be a separate explicit interaction.
4. Hysteresis around edge boundaries prevents a preview alternating while the pointer trembles. Pointer movement updates preview only; commit exactly once on accepted drop. Escape, drag exit, stale payload, window loss or workspace switch clears it.
5. Use a rich snapshot preview of the entire dragged document/pane with a lifted glass/shadow treatment. A source tab may remain listed; do not leave a duplicate live pane under the lifted pane preview. Drop target remains visible during animation.
6. Split proportions must respect each leaf's minimum size. If an edge cannot accommodate both leaves, show the proposed arrangement only if it can be committed without clipping controls; otherwise refuse that edge. Do not create inaccessible zero-width leaves.
7. Closing a pane removes that VIEW from the split; it does not close or trash its tab. Removing the last split branch collapses to a normal single leaf. Close Tab is a separate existing command, with a deterministic surviving pane if its tab is visible.
8. Dragging the same tab onto itself is a no-op. Initially prohibit duplicate live views of the same tab in one tree; this avoids two editors racing to save one note. A future explicit mirrored-view feature needs its own state/focus design.
9. Split resize, moving panes and removing a pane are reversible through layout undo; they must not alter document undo/history or pin/order/identity.
10. Compact iPhone widths need a deliberate stacked/focused presentation with accessible pane switching, not squeezed desktop columns. External keyboard/pointer and iPad widths need their own check. Never silently discard a split when rotating.

## Required architecture

- A typed, app-local drag payload containing a version, source window/workspace and stable tab ID. Validate against live tabs and permissions at DROP as well as preview. Plain reference text, verse selections, Compare-column payloads and files must never be interpreted as a tab drag.
- A pure pane-tree model with stable pane IDs: leaf(tabID), split(axis, fraction, first, second). Operations insert, move, remove, collapse and resize must reject cycles, duplicates, missing IDs and illegal sizes. Preserve node identity while dragging/resizing so native readers/editors do not remount every frame.
- A generic TabContentHost extracted from MacRootView.detail. It renders a supplied tab ID without reading global activeTab as the document source. Keep Scripture internal layout/Compare, Notes lists/editors, Lexicon search/detail, and every other type inside that leaf.
- Pane focus is explicit and observable. Window menu commands, toolbar, Cmd+L, Cmd+K, Find, copy, Back/Forward and inspectors operate on the focused leaf. Background pane scroll/selection updates cannot steal command focus.
- Native first-responder handoff must flush a note's pending edit before navigation or destruction. Two different Notes tabs for one note must share edit coordination or be refused as simultaneous editors. Read-only views of the same note need an explicit policy.
- Independent per-pane viewport, find, selection, popup and scroll-sync ownership. Reuse existing per-tab history/scroll records; use pane-local view state only when the same tab genuinely has multiple presentations. Never store another pane's viewport in activeTab merely because it scrolled last.
- A window-level preview coordinator that observes geometry and a pane-local drop target. It should not place a giant opaque hit area above the reader when no tab drag is active.
- Persistence decision gate: prove old/new app read-save-read behavior, workspace duplicate/remapping, archive/restore, missing-tab recovery and same-note editing before syncing any pane layout. Do not repurpose legacy mosaic identifiers.

## Full tab-pair coverage

Rows below are required leaf families. Every ordered pair of two families is in scope, including the same family. Testing only Scripture + Notes does not establish support.

| Leaf family | Specific states to include |
|---|---|
| Scripture | KJV, LXX titles/prologues, verse range, native text selection, Strong's, Compare, every internal study layout |
| Notes | Notes root, nested folder, Daily calendar folder, Verse Notes, editor, table, checklist, unsaved text, two tabs referencing one note |
| Lexicon | search empty/results/no results, Hebrew/Greek detail, occurrences filters and scrolled results |
| Scripture Search | empty, advanced filters, results/no results, active result and return scroll |
| Calendar | month navigation, selected day, existing/new daily note |
| History | filters, nonzero scroll, opening a historical destination |
| Tags | tag list/detail, filtering and tag mutations |
| PDF | existing placeholder/recovery; eventual actual page/selection/zoom when implemented |
| YouTube | existing placeholder/recovery; eventual web/player state when implemented |
| Settings/unknown | explicit unsupported-tab presentation retaining raw state; never omit or delete the leaf |

For each ordered pair: left/right and top/bottom; then nested split, swap/move, resize, close one pane, close one TAB, Back/Forward, Cmd+L changing type, Find/copy, hide/show sidebar, window resize, app background/foreground, restart/restore. Include pinned and filtered source tabs, same/different workspace, two windows, deleted/archived source during drag, canceled drag, invalid file/text payload, noncontiguous verse selection and active note IME composition.

## Verification gates and next implementation order

1. Pure pane-tree + payload tests: all pair identities survive insertion/removal/collapse; no cycles/duplicates; invalid/stale drop is a no-op; undo restores exact tree; old tab/state bytes remain intact.
2. Extract generic host with no visible behavior change. Build both apps. Prove each type still renders and its existing commands target the right tab.
3. Read-only preview coordinator first: drag enter/move/exit/Escape across edges; no tab/layout/store writes. Check keyboard/accessibility alternative to dragging.
4. Commit a two-leaf split with focus routing, first-responder handoff and deterministic collapse. Verify real UI for all families, not only a model test.
5. Nested trees, resize, pane movement, layout undo, restoration and compatibility gates.
6. Fluid whole-block lift/drop animation, Reduced Motion/Transparency, screen reader descriptions and compact-device behavior.

Gate1 now has a tested pure-model implementation in `Packages/BereanKit/Sources/BereanWorkspace/PaneLayout.swift`. Eight test cases include484 ordered family/edge combinations, nested movement/collapse, viewport minima, atomic failed edits/undo, stale/foreign/versioned payloads and depth/identity guards. This proves model operations only. Real drag content-type discrimination, current host permissions, same-note multi-editor prevention, live source deletion and old/new persistence compatibility have not passed. Gates2–6 remain unfinished; no visible split preview or split command has shipped.

## Implementation checkpoint — 2026-11-19

- `PaneLayout` owns only an optional value tree and focused leaf ID. Leaves reference existing tab IDs; neither tab data nor legacy workspace serializers are imported into layout operations.
- `applying` returns a validated candidate for insert/move/remove/resize/focus. Validate current live tab IDs, every identity/fraction and all leaf minimum sizes. Preview must be pure; revalidate CURRENT tabs/minima/viewport when accepting a real drop. Allocate candidate pane/split IDs once per drag transaction, not per pointer frame.
- `frames` uses top-left origins on both platforms and reserves divider width before applying the first child's fraction. Every displayed document must have explicit positive minimum dimensions keyed by TAB ID (superseding the first model draft's pane-ID keys); missing/illegal/insufficient sizes fail. Recompute from current tab types at preview and commit, including Cmd+L conversions. Do not squeeze a compact iPhone split through this geometry function; compact pane switching is still a required presentation decision.
- `reconciling` prunes views for closed/archived tabs without deleting documents, collapses empty branches and chooses a surviving focus. Run this when live tabs change before preview/drop/commands; ordinary edits intentionally reject an already-stale tree.
- `PaneLayoutHistory` provides layout-only undo/redo with current live-tab/geometry validation. Failed operations preserve both stacks; focus changes do not create undo entries or clear redo. This is not wired into any app UndoManager.
- `PaneTabDragPayload` encodes version/window/workspace/tab identities and rejects unknown versions, foreign windows/workspaces and stale tabs. It is NOT registered as a drag type or connected to Sidebar. JSON decoding alone is not permission to accept arbitrary text/files.
- No layout Codable/storage/sync changes. The first UI integration must stay process-local until the compatibility gate is proven. Same note via different tab IDs is NOT rejected by this ID-only model; the content host must coordinate/refuse duplicate editors before accepting a drop.

## Next executable extraction

The first extraction is implemented: MacRootView.detail now passes the active ID to MacTabContentHost, which resolves it with AppModel.findTab. The host retains per-type identity, toolbar and Scripture inspector ownership/dismissal guard, and handles a stale ID explicitly. Root still shows exactly one host. Mac build and ordinary live interactions for Scripture/Notes/Calendar/History/Tags/Lexicon/Search pass; unsupported PDF/YouTube/Settings/unknown branches are unchanged placeholders and not runtime-verified. Audit every hosted view for hidden global-active dependencies before allowing a background leaf: NoteDetailView, TagManagerView, LexiconTabHost and commands/navigation need focused-pane context. AppModel's activeTab/history/Go/Find currently route globally; do not enable two live editors or stack multiple toolbars as an apparent split solution. Prove ordinary single-tab interactions for every family after extraction, then add read-only previews and focus routing as separate gates.

## Host extraction verification — 2026-11-19

MacTabContentHost is now the single-tab root content adapter. Mac build PASS `/tmp/berean-tab-content-host-mac.log`; the248-test package/iOS model build baseline is unchanged because this extraction touches only the Mac app. Live Mac checks: Scripture→Notes toolbar/inspector switching; Calendar previous-month navigation; History Genesis filter; Tags list; Lexicon G26 search→entry→Back restoring query; Search no-results with visible input/options; Notes editor→list→original editor. Five temporary content tabs were opened explicitly through New Tab and closed individually; exact37original active tab IDs retained, original7note hashes/updated_at unchanged. Original note restored. No content edits or tag/history deletion performed.

Next: define a pane environment/command target and inventory global-active calls before a background host is allowed. The new host alone does not resolve `AppModel.activeTab`, back/forward, Go/Find, note list active-tab guards, TagManager search navigation, inspector/title/toolbar focus ownership, or same-note editing through distinct tabs. Separate focused toolbar/inspector presentation from background leaf content. Keep keyboard and native first-responder/save handoff correct. PDF/YouTube/Settings/unknown placeholder coverage and iPhone content-host extraction remain open. Only after these gates add typed Sidebar payload registration, read-only edge previews and a two-leaf commit. No split UI is enabled by this refactor.

## Selection, command scope and compact model — 2026-11-19

The pure model now supports `.replace(paneID:tabID:)`, `selecting` and `PaneLayoutHistory.select`. Selecting a tab already in the tree focuses that leaf; selecting a different existing tab replaces only the focused leaf while preserving its pane ID and every sibling. Empty layouts take a supplied new pane ID. No tab is created, cloned or deleted. History records document replacement, while focus-only changes preserve undo/redo stacks. The new document's minimum is looked up by TAB ID; a larger replacement cannot inherit the old leaf's smaller size requirement.

`commandTarget(windowID:workspaceID:liveTabIDs:)` captures window/live-workspace/pane/tab identities. `accepts` rejects foreign scope, removed/replaced/closed tabs and changed command focus; `requiringFocus:false` is specifically for a still-visible pane's OWN viewport updates. This token is a document/focus scope, not an intent revision, permission grant or a guarantee against close/reopen with reused IDs. Use unique pane IDs for each lifetime and retain operation-specific request/cancellation revisions. The workspace ID is the live workspace/session identity, not the separate saved-snapshot identity. These helpers are NOT wired into AppModel commands yet.

`Presentation.focused` projects only the focused leaf to the viewport without rewriting/collapsing the tree. Selection and layout undo can validate in that presentation on compact widths; returning to tiled presentation restores the original tree and fractions. The focused document still needs a valid minimum. Default `.tiled` remains unchanged. The app must explicitly choose/implement compact pane switching; this is not a rendered iPhone split UI. Original full split geometry remains available while focused presentation is active.

Focused tests cover replacement, visible-tab reuse, empty layout, document-specific minima, scope/staleness rejection, replacement undo and a390-point compact→wide projection. Initial test compile required `try` inside SwiftTesting's `#require` for a throwing capture call. Existing484family/edge model cases still run. Full/build results and current logs are in HANDOFF.

Next integration: a per-window/workspace coordinator owns history and supplies these targets to a pane environment/FocusedSceneValue. Resolve the focused target before keyboard/menu/Go/Find/Back/Forward actions; do not let a background viewport save change focus. Use the same source context for links, note save/first-responder handoff, inspectors and toolbars. Background title/toolbar declarations must not override the focused document. MacTabContentHost still renders only the current active tab; generic live splits remain disabled.

## Window inspector ownership checkpoint — 2026-11-19

Single-active-host MacRootView now owns the native inspector, outside per-tab IDs; MacTabContentHost supplies document content/toolbars. This avoids per-reader inspector destruction and retains settled native width. It is not the future multi-pane focus/command ownership bridge: root still targets the single active tab. New live pane hosts must explicitly route focus/window/inspector ownership and duplicate-note editors before being mounted in parallel. See HANDOFF for exact return checks and unresolved constrained-Compare reflow.

## Nov23 host inventory correction
Read-only current source audit: MacTabContentHost and IOSRootView now host actual PdfTabView and YouTubeTabView (withOSavailabilityfallback). Older Nov19 PDF/YouTubeplaceholder wording above is dated and superseded for those branches. Settings remains under the defaultunsupported-tab branch on both hosts, while native settings already exists separately as Macwindow/iPhonesheet. Before supporting importedSettings tabs, design embeddedSettings sizing/navigation and test existing nativewindow/sheet unaffected. No multi-pane toolbar/focus/editor coordination proof is established by these newer leaf views. Nextsplitgate still explicitpane environment/routing, not merely stacking currentglobal-active hosts.
