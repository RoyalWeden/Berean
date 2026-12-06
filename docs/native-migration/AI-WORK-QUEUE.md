# Shared Codex and Claude Code work queue

Current786 refinement: restored/external/history Notes search delay removed while160ms local typing coalescing remains. All3builds/signatures and scoped Mac/phone acceptance PASS. Next Codex: deep offset/layout/Lexicon matrix and Notes complete-read error behavior; ClaudeCC28 still owns committed cache audit, no external dispatch.

Current routing: Codex delivered fd4e5541 Notes initial browse options and viewport leases, all3builds and scoped Mac/phone acceptance. Next: navigation-triggered Notes query latency, deep Notes/Lexicon matrix and broader parity. ClaudeCC28 retains committed cache invalidation audit; CC26/27 physical/VO remain ready, not externally dispatched. Prior784930a0 exact CI47565691358 completed SUCCESS.

Latest routing (prior filter checkpoint): Codex completed53 source role/default-action correction and scoped Mac/iPhone filter acceptance. CC27 retains physical/VoiceOver/individual AX/deep scrolling, not proven broken touch. CC28 remains Notes invalidation/cache audit only. Next Codex checks exact successorCI, Retry/rapid-entry matrix, then safe Notes return work.

December5 active claim: Codex owns7d6128f3 source-label/container fix and native/synthetic acceptance portion ofCC27 after prior4dd builds/tests were complete; Claude retains independent physical touch/VO/large-type filter matrix. No Claude session was externally dispatched.

Claude-ready CC28: Notes Home warm remount audit found3 synchronous list reads and160ms repeat FTS debounce. Folder mutations DO emit note_folder, including DeleteFolderKeepNotes changes to note folder IDs; preserve that invalidation. AppModel schedules notesRevision asynchronously, so a successful write and immediate remount can see an old revision. Before caching, design committed-read validation across local NotesService writes, folder writes, sync/import/direct DB writes and rollbacks. A synchronous mutation clock alone is insufficient until every write route is covered; consider SQLite total_changes/data_version on the owned long-lived connection if appropriate. Never cache failed reads/partial results or editor drafts. Cache only complete revision-qualified list/folder/trash and exact FTS ID sets with bounds; initialize per-tab browse state synchronously and preserve folder/search return anchors. Test save/immediate-return, folder deletion keeping notes, trash restore, failedsave, back/external search while typing. Broad cache implementation does not exist yet; per-tab initial options and viewport ownership are separately delivered in fd4e5541. Begin from HANDOFF/CURRENT and keep all3build readiness/handoff rules.

## December5 current routing

Codex full/compact Lexicon cache is implemented with4dd all3ready/499tests and scoped Mac/phone acceptance. Next Codex owns exact newCI plus remaining deep-phone/large-Greek/Retry/rapid-entry/notes revision matrix, followed by Notes Home remount.

Claude-ready CC27 (not externally dispatched): inspect Lexicon occurrence filter option rows and their accessibility containment/labels/traits on Mac+iPhone. In final synthetic phone, Book disclosure renders AllBooks/Genesis3/Exodus2, but AX exposes no row actions and pointer test did not apply a choice. Establish whether actual touch works and why proxy/VoiceOver action targets are absent; fix native row labels/actions/44pt targets if source confirms a defect. Test edition/book/rendering/sort and cleared filters through warm return, same-enabled replacement rule edit, large type/VO. Do not declare missing touch functionality based only on proxy limitations. Work only isolated fixtures, continuously update HANDOFF/CURRENT, prepare all3 owner builds before handoff.

Codex owns the new [iPhone reader scroll arrival fix and runtime matrix](IOS-READER-SCROLL-2026-12-05.md), followed by nonempty Search/Lexicon warm-return acceptance ([cache scope](WARM-SEARCH-2026-12-05.md)). Source implementation and scoped all3 builds/runtime accepted at ec30; physical/race/VO edges remain as CC26. Codex now owns full Lexicon entry cache implementation/acceptance (LEXICON-WARM-ENTRY-2026-12-05.md). Do not reimplement delivered picker/chrome work.

Claude-ready CC26 (not externally dispatched): after reading HANDOFF/CURRENT, independently verify physical iPhone rapid A→B→A under momentum, background mid-arrival, short-chapter pulls, rotation with selection and active Find, large type and VoiceOver. Test picker explicit chapter and verse, arrows, Search/Notes references, repeated Go, Back/Forward and passive tab resume; log first visible verse plus persisted tab/edition context. Preserve existing note content, use synthetic data first, keep actual physical deployment owner-authorized. Distinguish intentional saved-tab resume from new chapter opening. CC24/CC25 remain open for monitor dragging/control-motion/picker accessibility. Continuously reconcile HANDOFF and CURRENT; before handoff prepare verified owner Mac/device/Simulator artifacts and give both owner commands.

Owner instruction, November 26: continuously prepare and delegate independent tasks for Claude Code and keep separate tasks for Codex. Codex may take a Claude-assigned task only when its current work, verification and handoff are covered and usage is sufficient to finish the task. An active goal is not a reason to silently take over Claude’s files.

## How both AIs use this queue

Start with HANDOFF, CURRENT-STATE, OWNER-PRINCIPLES and AI-CONTINUITY. Verify live Git, dirty work, actual processes and branch before choosing work. Claim exactly one ready task, record worker/session/worktree and start state here, then update after meaningful progress. Keep at least one concrete next Claude task ready; split fresh parity gaps or owner requests into bounded briefs while Codex works. Never call a prepared brief running or complete without actual dispatch/result evidence. A stopped worker label is not a live process.

Use isolated branches/worktrees for parallel code work. Do not edit another worker’s reserved files, stage their changes, reset work, share build output directories or run concurrent UI tests. Codex coordinates integration and final UI verification. Claude must return exact changed files, commit if authorized, commands/results, unverified cases, and a concise handoff. Preserve production stores/sync/identities, canonical source/verse identities and legacy contracts. No merges, retargets, force pushes, physical phone installs, signing/provisioning changes or Apple voices. Only owner reviews/merges the guarded stack.

## Assignment board

| ID | Owner | State | Result / scope |
|---|---|---|---|
| DX-01 | Codex | Partial verified, wider cases open | Mac reader width-aware restoration; prove measured same-verse crop across width changes and same-width exact points. Temporary QA traces must be removed before final builds. |
| DX-02 | Codex | Mac core cases verified; wider matrix open | Committed precise aligned/stacked older visits and cold crops; iPhone aligned olderA/cold row3 crop63 is verified; stacked-iPhone, reflow, interruption, empty and duplicate cases remain. |
| DX-03 | Codex | Implemented Mac slice; wider checks open | Improve verse note/cross-reference/tag indicators, hover preview alignment and fluid native appearance without interrupting reading. Owner reaffirmed Nov26. |
| DX-04 | Codex (proposed by Claude) | Superseded | Audit A2/A3/A8/A28 were fixed by Codex in c3676b9b; A35 (Presenter top offset) fixed by Claude on the audit-fixes branch. |
| DX-05 | Codex (proposed by Claude) | Ready — reserved files | Audit **A40**: Mac windows need per-window active tab/space/layout/scroll (original New Window ⌘N) and a New Standalone Window (⌥⌘N) with its own tabs/sessions; today all native windows mirror one active tab and restored windows accumulate. See CLAUDE-FULL-AUDIT-2026-11-26.md. |
| CC-01 | Claude Code | **Integrated** (Nov26) | Branch `native/claude-search-order-20261126` @ `a90d788c`: four-way Order picker, reverse = groups then verses mirrored; iPhone (E8B) + Mac QA verified, both builds PASS. [Report](CLAUDE-CC-01-REPORT.md) is on that branch. |
| CC-02 | Claude Code | **Integrated** (Nov26) | `native/claude-search-groups-20261126` @ `932f9db3` (on top of CC-01 `a90d788c`): whole-row disclosure headers with counts; per-tab SceneStorage scoped to one query+options fingerprint (survives result round trip, never leaks); pending result return keeps its group open; collapsing the saved row falls back to the header. Both builds PASS; iPhone E8B + Mac QA verified. Integrated after CC-01 through `90171b62`. Report on that branch. |
| CC-03 | Claude Code | **Audit complete; integrated** (Nov26) | [Report](CLAUDE-CC-03-REPORT.md): three issues — Messages folder rename/delete missing (+ silent `try?`), reply quote not a jump to the original, Presenter note does not follow main-window scroll. Side panel left out (already open in U07); "Laser" in U07 looks stale (original has none). |
| CC-04 | Claude Code | **Integrated** (Nov26) | `native/claude-chat-folders-20261126` @ `d778c4b2`: transactional `ChatsService.renameFolder` (+test), Rename/Delete Folder (header menu on Mac; conversation Folder submenu on both), sidebar errors reported instead of `try?`, reply quote jumps to and tints the original. 391 package tests + both builds PASS; iPhone E8B real taps and Mac QA AX verified; fixtures removed. Report `docs/native-migration/CLAUDE-CC-04-REPORT.md` on that branch. |
| CC-05 | Claude → Codex review | Integrated, wider runtime open | Note-follow viewport seeded on open/reopen; final Presenter UI520c7a43 verified for Scripture, Zoom/Pause/Resume/close. Claude earlier note/image/table proofs are historical; new-source rapid-switch/reopen/multi-window matrix remains. See INTEGRATION-REVIEW-2026-11-27.md. |
| CC-06 | Claude → Codex review | Integrated; prior Claude UI evidence | Study Trail inline titles/inset source302b2224/65f674e7; combined builds pass. Wider accessibility/layout remains. |
| CC-07 | Claude → Codex review | Integrated; prior Claude Restore evidence | Visible per-row Restore and no compose in Trash. Combined builds pass; do not empty Trash or purge fixtures. |

## Reserved files during current parallel work

Codex owns apple/BereanMac/ChapterTextView.swift, apple/Shared/AppModel.swift, apple/Shared/CompareView.swift, Packages/BereanKit/Sources/BereanWorkspace/CompareViewport.swift and its tests. Do not edit these from Claude’s tasks. Codex will also own ScriptureView/IOSChapterTextView and shared reader indicator/preview rendering when DX-03 begins. Claude’s Search work owns ScriptureSearchView.swift and, only if necessary, SearchViewport.swift and its tests. Shared checkpoint/queue integration is coordinated by Codex; Claude writes a task-specific report in its worktree.

## CC-01 — Search order directions

Problem: the original desktop Search supports forward/reverse Scripture order and best match first/last; native Search offers only Scripture order and Best match first. References: src/components/bible/ScriptureSearchView.tsx around873–895 and1290–1297; native apple/Shared/ScriptureSearchView.swift order picker and shown/groups. Verify actual code rather than relying on old line numbers.

Implement a minimal native control offering both directions while preserving current defaults, filters, counts, text/book/no grouping and result actions. Use the existing local Search state and compatible fields; do not change schema, sync allowlists, canonical IDs, source data, or introduce settings that leak private configuration. The configuration/render fingerprint must distinguish all order choices so position/history does not reuse the wrong list. Reset Options should restore the existing default. Keep reading hits and copied text unmodified. Preserve scoped book filtering and the fixed scope callback (never read computed model state inside an exclusive app.update mutation).

Ownership: ScriptureSearchView.swift only to start; SearchViewport.swift/tests if a real contract change is necessary. No AppModel, Compare, reader, Notes, Presenter or Messages edits. Use an isolated worktree. Do not alter owner folder or running apps.

Acceptance: compare known multi-text query voice of joy in all order/group combinations; reverse has opposite first/last results and group order where applicable, best match last reverses the available relevance sequence, counts remain identical, changing order does not reuse an incompatible anchor, Back/Forward preserves each visit, Reset restores default. Both platform builds and actual UI remain required; if tools cannot run, report pending explicitly. Do not fabricate test passes or create a mirrored test of private view code.

Deliver a focused patch and docs/native-migration/CLAUDE-CC-01-REPORT.md with changed files, reasoning, checks and remaining cases. No commit/push unless the dispatch explicitly authorizes it; Codex will review and integrate.

## CC-02 — Collapsible result groups

Problem: original Search can collapse result groups while retaining headers/counts; native headings are static. Inspect original ScriptureSearchView.tsx around934–945/1837 and native grouped results. Implement whole-row header disclosure with native hover/tap feedback; preserve counts, text/book grouping, keyboard/result actions, group jump and all editions. Collapse state must be scoped to the right query/options and remain device-local. Do not overwrite opaque filter fields. A saved result inside a collapsed group must restore via an explicit sensible header fallback or expand that group for a deliberate result return; never silently scroll to an unrelated row. Empty and ungrouped results should stay clean.

Run only after CC-01’s files are released/integrated. Acceptance includes collapsing the first group, navigating to another group, result→Back into a collapsed group, manual scroll replacement, order/filter changes and Mac/iPhone accessibility. Create a focused report and keep unverified cases open.

## CC-03 — Presenter and Messages follow-through

Read original Electron Presenter/window and messaging workflows plus current native implementation and focused Presenter/Messages docs. Audit discoverability, text size/spacing, keyboard/focus, rich reference click/selection/copy behavior, accessibility labels and existing sync contracts. No app/data edits in this task. Return at most three source-supported issues with a concrete reproduction, affected files and a bounded implementation/verification packet. Avoid repeating already-fixed or already-owned reader/Compare issues. Promote the strongest independent fix to a new ready Claude implementation task after Codex checks ownership.

## Scheduling and usage

Codex continuously replenishes the Claude-ready queue and records dispatch outcomes. Do not restart a live worker after a timeout; inspect its exact handle/process. Do not reset limits or switch credentials. If Claude is unavailable, leave the assignment ready and record the actual reason. Codex taking over requires an explicit queue ownership change, a clear usage/readiness judgment and no other worker still editing those files. Before any final handoff, verify install-ready owner-folder Mac and signed iPhone builds and provide the owner’s simple commands.

## November 26 dispatch evidence

CC-01 isolated worktree created at `/Users/roywe/Documents/ChatGPT/Berean/claude-worktrees/search-order`, branch `native/claude-search-order-20261126`, base b4db91b8. Restricted file-tools-only Claude Sonnet launch attempted; session `89306171-0a74-4173-9ed5-f801336db4e9` ended immediately with **Not logged in · Please run /login**, zero model tokens and no file edits. No live Claude task. CC-01 stays assigned to Claude, awaiting its normal login; no reset or credential change attempted. CC-02/03 remain prepared. Codex continues DX-01/02/03.


## November 26 Codex checkpoint

Desktop picker and shared Compare source are committed in `90e2b88b` and `2bb1670d`. The aligned older-visit iPhone cold replay passed at row 3/crop 63. Keep iPhone stacked precision, reflow/interruption/empty/header/duplicate cases and Compare Edit picker open. Revert the Compare accessibility grouping and label experiment because both variants hid individual verse controls in Device Hub. Owner Mac/signed-iPhone/Simulator builds and artifact checks PASS at2bb1670d. CC-01 remains assigned to Claude, blocked at normal sign-in, with no active Claude worker. [Desktop picker evidence](DESKTOP-PASSAGE-PICKER-2026-11-26.md) [Shared Compare evidence](COMPARE-SHARED-PRECISION-2026-11-26.md)

Read Aloud input parity passed 68 cases each on Mac and iPhone Simulator for fixture tokenization and real voice-style bits. Production tokenizer assets, ONNX inference and audible output remain open. [Read Aloud evidence](READALOUD-INPUTS-2026-11-26.md)

## November 26 Claude Code result — CC-01

Claude Code (session fa975be4, normal login) claimed CC-01, fast-forwarded the prepared worktree to 7b7631b8 and committed `a90d788c` on `native/claude-search-order-20261126` (pushed; no PR, no merge). Only `apple/Shared/ScriptureSearchView.swift` changed. Direction is encoded in the native-only `sort` field (`bookOrder|bookOrderReverse|relevance|relevanceLast`) so SearchViewport fingerprints/history snapshots distinguish orders without a contract change. Verified on Claude's simulator E8B01B22 with real taps and on Claude's Mac QA instance via AX: 19 results in every order; exact first/last and group mirrors under By text and By book; Reset restores the default; result→Back keeps the order. Pre-existing finding for Codex: Search tab options (order, grouping, scope, match, testament, books) are not persisted across relaunch because `TabFields.sync[.search]` keeps only `query`. Details and open cases in the branch's `docs/native-migration/CLAUDE-CC-01-REPORT.md`.

## November 26 Claude Code result — CC-04

Implemented CC-03 #1 + #2 on isolated branch `native/claude-chat-folders-20261126` (`d778c4b2`, pushed; not integrated, no PR). Files: ChatsService.swift (+ChatsServiceTests), ChatViews.swift only. Integration order suggestion: CC-01 (`a90d788c`) and CC-04 (`d778c4b2`) touch disjoint files and can land independently; CC-02 must follow CC-01.

## November 26 Claude Code — integration readiness

Dry merges (git merge-tree, nothing committed) onto `native/reader-notes` @ `8e1b116d`: `native/claude-search-groups-20261126` (CC-01 + CC-02) **clean**; `native/claude-chat-folders-20261126` (CC-04) **clean**; both together **clean**. All Claude-assigned work is complete; the next Claude task (CC-05) waits on Codex's ownership/contract rulings recorded above.

## November 26 evening handoff

Claude CC-01, CC-02, CC-03 and CC-04 are complete and integrated through root revision `90171b62`. Earlier branch reports and the signed-out dispatch remain historical evidence. The owner resumes Claude at 8:00 p.m. PST. Codex is scheduled to pause at 7:55 p.m. PST. CC-06 and CC-07 are ready and undispatched. Verify the latest base and file reservations before assigning either task. Root retains ScriptureView, CompareView and chapter TextKit sources. ChatService quality work has a separate owner. [Integration evidence](INTEGRATION-REVIEW-2026-11-26.md)

## CC-06 — Study Trail iPhone title and controls (A32)

Own only `apple/Shared/StudyTrailView.swift` and a focused report. Diagnose the missing or blurred library and detail titles around the navigation stack and top safe-area material. The detail controls already have 12-point padding, so measure actual insets before changing the owning container. Keep the Mac presentation, routes, list/map, search and trail service callbacks. In isolated E8B QA verify title and alignment from library → live or paused trail → Back, with search, scrolling, list/map and larger text. Use an owned synthetic trail if state changes are needed. Preserve existing trails. Build both platforms and report actual checks and limits.

## CC-07 — Visible iPhone Trash Restore (A15)

Own only `apple/Shared/NotesHome.swift` and a focused report. Hide New Note in iPhone Trash and add a visible, named per-note Restore route using the same error-reporting restore action as the existing swipe or contextual command. Keep normal folder compose, Mac presentation, swipe/context actions and the integrated A14 permanent-delete confirmation. Verify populated and empty Trash, visible and accessible Restore, ordinary compose outside Trash, and canceling permanent-delete confirmation. Exercise only an owned synthetic fixture through recoverable UI. Build both platforms and report actual checks and limits. Do not purge a note.

## CC-08 — Add verse notes without accumulating tabs (A12)

Ready for Claude after the handoff; prioritize afterCC06 and beforeCC07. Scope ScriptureView.swift and NotesViews.swift, plus a focused report. The iPhone direct Add Note actions currently dismiss the verse sheet and call newNote, creating a Notes tab whose Back goes to Notes. Route both the verse sheet and selected-range Add Note through the existing Scripture-owned VerseSheetPage.noteEditor. Use the stable ID returned by newNote(openEditor: false), as the existing Verse Notes list already does. Direct-entry Back should flush/save and dismiss the whole sheet back to the mounted reader. Preserve the Verse Notes list→editor Back stack and explicit Open in Notes action. Preserve opened-note History events without creating navigation tabs.

Do not repurpose originTabId: it is synced metadata. Do not use a persistent source link that can later follow a different page in that tab. Guard deferred link actions by current workspace ID and reader tab ID; never recreate a closed source or jump into a switched workspace. Mac Add Note remains unchanged unless a separately verified shared fix requires it. No NotesHome/CC07 edits.

Acceptance: direct single-verse, contiguous and noncontiguous Add Note→type→Back creates exactly one correctly attached note and no tab, preserves reader ID/edition/selection/viewport, and saves immediately. Include existing pinned/unpinned Notes and pinned Scripture tabs, repeated note creation, source closure/workspace switch through supported routes, ordinary folder/search Notes Back, Verse Notes Back, explicit Open in Notes and verse/wiki links. Only owned recoverable fixtures; no purge. Reference source audit: ScriptureView direct Add Note/selection actions, existing VerseSheetPage.noteEditor and NotesViews VerseNotesView newNote(openEditor:false).

## CC-09 — Preserve native Search options locally

Ready as a bounded source/design check, then implementation if the existing local bag suffices. Own ScriptureSearchView.swift, SearchViewport.swift and focused tests/report. Search order/group/scope/match/book/tag options currently survive warm navigation but top-level keys are dropped by query-only sync/local splitting on cold launch. Keep TabFields sync and local allowlists, schema and legacy opaque fields unchanged. Investigate a versioned native namespace inside the already-local filters object, alongside the existing native viewport namespace. Preserve unrelated filters and malformed legacy values; do not overwrite them to force persistence. Hydrate effective options consistently for requests, configuration fingerprints, history and UI; explicit clear/reset must remove stale persisted values. Avoid computed model access inside app.update exclusivity, which previously caused a scope-switch crash.

Verify all four orders and groups across quit/relaunch, two tabs and distinct queries, active/older visit Back, reset/defaults, edition/book/tag options and legacy filter round trips. No synced preferences, canonical ID changes or production data changes. If compatibility needs a new storage contract, return evidence rather than changing it silently.

## CC-05 Presenter note-follow ownership after7:55pm

Codex releases a narrowly scoped ephemeral AppModel note-viewport value for this task once the scheduled handoff completes. Own PresenterView.swift, the Mac rich-note scroll observer and that field only. Follow the active note proportionally; Pause must freeze note ID/content/viewport, Resume follows the current document, and fast note switches/resize/image or table reflow must not apply an old note’s offset. No persisted viewport/sync/schema changes, reader/Compare navigation changes or controls that promise an unimplemented action. Verify long formatted note follow, pause/resume, switching and window resizing using isolated owned fixtures and preserve the original Presenter/library state.

### November26 pre8 compatibility guard for CC07
Preserve NotesHome browserContents/browserScaffold opaque computed view boundaries fromc3676b9b. Hosted Xcode26.6 timed out checking the previous combined expression; local27 build and Notes/Trash/Cancel/Back smoke pass after extraction. Avoid recombining the entire view while adding Restore/hiding Trash compose. Run both native builds, and inspect exact-head CI rather than treating older green as current.

## November 26 Claude Code — after the 8pm handoff

Resumed from `/Users/roywe/Berean-native/docs/native-migration/HANDOFF.md`. Branch `native/claude-audit-fixes-20261126` merged up to reader-notes and now @ `ba1f7add` adds, beyond the already-integrated batches: A32 inline titles (c637f9a1), A38 Ask Berean keyboard (39d0bb2e), A31 checklist wrap (e646fa2a), CC-06 inset and CC-07 Trash Restore. Both builds PASS. Codex's A33 "Intentional" resolution accepted; the stash `codex-preserved-owner-audit-before-8pm-20261126` was Claude's uncommitted A33 edit and is now superseded (not dropped). Next ready for Claude: CC-08 (verse-note editor sheet without new tabs), CC-05, CC-09.

| CC-08 | Claude → Codex review | Integrated and iPhone core flow verified | In-sheet Add Note/direct Back/list editor→Trash retains nine tabs and rawMAT.5.12/kjva; only owned fixture trashed. Source520c7a43 with identical iPhonee589fbe0. |

| CC-09 | Claude → Codex review | Integrated and Mac cold ordering verified | Native local options hydrate before initial requests and capture synchronously on create/replace/update; reverse19-result order survived cold launch, Reset restored default.402-test suite and saved-visit regression pass; wider multi-tab/history matrix open. |

## November 27 Claude Code — CC-05 / CC-09 follow-up checks

Branch `native/claude-audit-fixes-20261126` @ `96cfcde9`. **CC-09 on Mac:** two Search tabs ("voice of joy" Revelation→Genesis, "grace" By book) each restored their own options after quit/relaunch; Reset on one cleared only that tab; older-visit Back within a tab showed that visit's options. **CC-05 note switching:** found and fixed a bug — switching notes left the Presenter at the previous note's offset; now resets per note (verified Alpha 60% → Beta top → Beta 30%). Still not run: image/table reflow, multiple main windows. Note for Codex: the Mac app menu is now titled "Berean Native Dev" (A22 appears fixed); QA scripts keyed on "BereanMac" must use the new title.

## November 27 Claude Code — CC-05 reflow/resize check

Mac QA, fixture note with a 320×240 image and a 12-row table above 30 sections: main at 70% (sections 16–21) → Presenter 13–18 (proportional follow; image/table occupy a different share at 160%, views overlap as specified); Presenter resized to 640×420 via AX → re-applied, 15–19; main back to 0 → Presenter shows title + image. Fixture trashed. CC-05 remaining: only per-window behaviour, blocked on DX-05 (A40). If exact section alignment (rather than proportional) is wanted, that is a design change for the owner.

## November27 resumed assignment board

Codex explicitly resumed10:22am. CC05–09 and A13/A31/A32/A35/A37/A38/A39/A42 source from native/claude-audit-fixes-20261126@0e5a8dd4 reviewed and integrated302b2224..e6a39db9, with Codex correctionsdfaeae2a/c36feb36/f904d0ae. Scope of earlier Claude UI evidence remains historical, not proof of the new combined build. Earlier full fresh native402 tests/97 suites passed exit0. Finala6ea72ac owner Mac/device/Simulator builds passed; final full Release406/98 passed (see current checkpoint). Codex owns the new Search smoothness, visible Presenter and two-column desktop KJVA requests; DX05 per-window state stays open. Read INTEGRATION-REVIEW-2026-11-27.md and current checkpoint.

### CC10 — native import acceptance, ready for Claude (not dispatched)

After the current combined source is verified and handed off, test in-app PDF, Markdown and e-Sword imports with demonstrably synthetic fixtures in an isolated Dev library. A system file picker is a tool limitation of the earlier audit, not proof that the feature needs owner action. Use available native UI controls; if not available, preserve the concrete tool limitation and verify the service contract independently. Read existing imports/playbook and original sources. No Files/AirDrop document-type entitlement changes (A41 remains a separate design decision), signing, production files or sync/schema/ID edits. Verify new note/PDF title, rich tables/references, encoding, folder, duplicate behavior, import failures and recoverable fixture cleanup; report exact fixture IDs and untouched original-row evidence. Keep a focused report; no emptying Trash.

### CC11 — per-window parity design, ready read-only Claude packet (not dispatched)

DX05/A40 implementation remains Codex-owned. Inventory the original normal/standalone Mac window behavior and native global mutable state, including active tab/space, command routing, Presenter source, viewport/editor ownership and workspace persistence. Return at most3 staged implementation boundaries plus concrete two-window acceptance scenarios. No source edits, migrations, preference resets, window cleanup or changes to model ownership; coordinate architecture with Codex before implementation.

### November27 final verification
Earlier native full402 tests/97 suites terminal exit0. Finala6ea72ac install-ready Mac/signed iPhone/Simulator builds PASS; strict Mac/device signatures/identities/no-cloud-groups verified. Six snippet-focused tests PASS; final full Release suite passed406tests/98suites, exit0, recorded in HANDOFF/current review. Mac Presenter final controls and Strong’s paint checked, quick draft metadata/Trash check retained both edits. Original24Mac note hashes and exact37active IDs retained; latest iPhone runtime remains e589fbe0 with original27note hashes/47activeIDs. CC10/11 remain ready, not dispatched. Codex owns Search measured smoothness/viewport matrix and DX05; Search hitch samples do not yet prove a smoothness improvement.


### Codex next: Presenter layout cost, evidence-led
Finala6 long-note following/reopen/Pause/Resume runtime passed. During these interactions QA app showed highCPU and slowAX; sample is dominated by SwiftUI flush/native toolbar layout, not a captured note-follow callback or remoteAX call. Before modifying code, compare idle main-thread samples with Presenter closed/open for Scripture and synthetic long note. Keep root focused-scene command routing under review. Child-owned note viewport/one changed-target scroll is a candidate, not a proved fix. Keep existing note/pause/reopen behavior and exact fixture cleanup evidence; see latest integration review.

November27 follow-up supersedes the speculative note-child task: idleScripture A/B established Presenter focus-value churn;6a54ccef explicitscaleequality reducedCPU~100%→~4%, zoomafterreopenandPause/Resumeverified. Do not implement the speculative notechildrefactor as a required fix. Continue remaining note reflow/rapid-switch/multiwindow acceptance.


### Current Codex Search context correction
Shared context task identity lacks replacement settings and raw neighboring LXX Psalm labels disagree with the reader. Actual Mac reproduction and current QA ownership are in SEARCH-CONTEXT-2026-11-27. Implementation/tests/build/UI checks in progress; retain search hit and storage identities. No new match-range performance cache until measured benefit justifies it.


### November27 Search continuation — verified, publication pending
Codex source e23eac7a/aaa6c517: reader-aligned numeric context, shared bounded chapter reads and Full verse mode.418tests/100suites/all3builds/signatures/actualMac+iPhoneUI pass. Existing records/37+47activeIDs retained. Root docs are latest; owner binaries/source are ready but final owner docs/push need approval service, which rejected the last final-check request because of a usage limit. No bypass/reset. Next Codex: title-only match composition, measured scrolling/history, DX05. Claude CC10/11 remain ready/not dispatched, with original scope and independent ownership preserved. See SEARCH-CONTEXT-2026-11-27.


### November27 evening continuation
Approval service recovered normally; prior context/Full source published5da8a373 with green native+legacy46098092725 and owner docs synchronized. Codex completed title-only Psalm opening composition inbab93109;424tests/all3builds/signatures/actualMac+iPhoneUI passed. New exact-head publication/check next. Raw records/counts/annotations remain unchanged. Currentcode work is committed and no assisting source tasks/builds remain. Continue measured scrolling/history and DX05/pane bridge; ClaudeCC10/11 packets stay ready/notdispatched rather than silently taking over their scope.

## November27 evening ownership update
CC11 read-only window inventory explicitly claimed/completed by Codex helper; [evidence and acceptance](DX05-WINDOW-PARITY-EVIDENCE-2026-11-27.md). DX05 implementation remains OPEN/Codex-owned; no window-state source changes. CC10 remains ready for Claude. Owner Presenter steering handled first: source0928d530, title-free two-group bottom-right controls and larger targets; actual Mac zoom/reset/Pause/Resume/close-reopen passed. iPhone/shared UI unchanged.

### CC12 — fast Quit draft acceptance, ready Claude packet
In a fresh isolated Mac Dev profile with synthetic notes only, type immediately before CmdQ and verify note body/title survive cold launch; repeat metadata/selection/workspace switch and compare history. Scripture has a scene-phase flush, Notes has a background-only local flush, and the new MacRoot willTerminate hook flushes workspace state. Verify actual ordering before changing note lifecycle behavior. Preserve compare-and-swap conflict handling/editor finalization and stored IDs. Do not reuse owner production content or run a second app against the same QA library. Root owns current WorkspaceStore/MacRoot work; claim a separate note-lifecycle scope after coordination. Report exact source, fixture IDs and cold evidence; no duplicated tasks or blanket read-only recovery claim.

## November27 — Workspace persistence and lifecycle
Codex integrated canonical WorkspaceStore and atomic local-selection commit, bootstrap fallback guard, Mac retained lifecycle flush/failure-cancels-Quit and iPhone background flush. Source d2f96dae;430tests/103suites, all3builds/signatures and actual Mac/iPhone core checks passed. Temporary own QA trigger removed and retry/cold pass. DX05 peers/standalone/pane bridge remain OPEN; next shared service owner, canonical mutations and scheduling before scene facades. CC10 imports and CC12 note-draft Quit checks ready, not dispatched; CC11 inventory completed. CC12 must use the retained App delegate, not the superseded view hook. [Verified checkpoint](WORKSPACE-WRITER-2026-11-27.md).

### Next Codex — iPhone save failure visibility/retry (ready, higher priority than DX05 continuation)
Independent review found IOSRootView has no libraryError alert and iPhone background flush has no foreground retry after failure. Implement pending workspace-save status, visible Library/Retry, foreground retry with correct stale-error clearing, test in a wholly synthetic isolated Simulator. Preserve unrelated bootstrap errors, live edits, IDs/schema, owner data and CC12 note-draft ownership. See WORKSPACE-WRITER-2026-11-27.md. Mac no-study-window error presentation and late teardown failures remain separate acceptance gaps.

## November28 — latest owner steering and division

The previous “Next Codex — iPhone save failure” packet is delivered at ad2f8ea2; its wider acceptance limits remain in IOS-SAVE-RECOVERY-2026-11-27.md. Current work starts with OWNER-QUEUE-2026-11-28.md, not that older ready label. Codex integrated tab-local history/MRU close/fresh Scripture reference destinations, lexicon panel controls, Messages, picker grouping, focused print and live Presenter follow. Full package443/106 PASS; final builds and UI status are in HANDOFF/CURRENT.

November30 continuation: source546f delivers simpler grouped scope/presets and rejects malformed/unavailable/conflicting chapter scopes without widening queries. Actual Mac+iPhone text filtering and context actions accepted; package485/119 PASS, all3builds/signatures PASS. CC13 retains invalid saved-scope/history/cold UI acceptance. CC15 retains failed-save History gating/version retry fault injection and mobile table delete/Undo/RTL. See [current evidence](SEARCH-NOTES-REFINEMENT-2026-11-30.md). No external dispatch; keep these Claude packets current.

### CC13 — combined Advanced Search scope implemented by Codex; wider acceptance ready for Claude

Codex implemented69b04e22; read ADVANCED-SEARCH-SCOPE-2026-11-29.md and PICKER-INVENTORY-2026-11-28.md before editing. Shared464/112 and all3ownerbuilds/signatures PASS; final Mac chapter/prologue/cold/history/CmdL and iPhone text/book/chip checks passed. Tagged/alias dedup and whole-chapter Any/All now pass shared/Mac+iPhone checks in fd4f1eb2/877bca6f (STUDY-ALIAS-FOLLOWUP-2026-11-29.md). Remaining invalid-scope/saved-history/iPhone chapter interaction matrix is a ready Claude packet, not externally dispatched. Do not reimplement the combined picker. Further scope work must preserve these results. Claim ScriptureSearchView, SearchViewport option/fingerprint code and the search backend with Codex before editing AppModel history. Preserve existing multiselect, tags, Strong’s bridge, no-results layout and legacy state. Derive section availability from installed scoped catalog; do not offer empty LXX NT. Chapter scope must constrain every result path before result limits, persist natively, survive Back/Forward/relaunch and have clear reset/stale-selection recovery. Verify both platforms and the query/tag/Strong’s matrix. No schema/corpus/ID changes. This is implementation, not a redesign-only audit.

### CC14 — rich Notes reference blocks, ready for Claude, not dispatched

First read STUDY-ALIAS-FOLLOWUP-2026-11-29.md: strict alias quoted-block verification is fixed877 with473shared tests and Mac+iPhone rendering checks. Remaining concrete gaps: (1) verified Scripture/Strong’s cards in read-only palette/history previews, opt-in with cancellable exact-snapshot verification; (2) dedicated verified block-header navigation independent of ordinary reference-detection settings, preserving explicit links and literal code. Compare original staticRender.ts/refDecorations.ts, NOTES-PRINT-BLOCKS-2026-11-28.md and NOTES-REFERENCE-PARITY.md. Claim NotesViews and rich editor source after integration. Preserve plain legacy note storage and automatic Scripture/Strong’s tracking and settings. Resolve concrete missing visual card/block behavior without displaying raw Markdown, false-positive ranges or stale Scripture proof. Print now has focused CmdP and verified blocks; do not regress key-window isolation or silently print unverified passages. Verify tables, highlights, mixed Hebrew/Greek, previews, automatic references and editing/undo, then update parity with actual evidence.

### DX15 — Codex next native interaction acceptance

Superseded: native UI access is restored and the focused Mac/iPhone matrix is partially verified in VISUAL-VERIFICATION-2026-11-28.md. For remaining cases, use wholly synthetic QA data and the exact matrix in TAB-NAVIGATION, LEXICON-POLISH, MESSAGES-POLISH, PRESENTER-AUDIT and NOTES-PRINT-BLOCKS dated November28. Test fresh identities on repeated existing Scripture opens, local histories and source Forward, MRU close, reflow/source-specific Presenter/freeze, hovering/narrow panes, LXX corpus coverage, focus-safe CmdP and rich preview. Do not call builds or package tests UI verification. Regular owner process/data remain out of scope. Codex owns root navigation/shared model; helpers have relinquished code.

### DX16 — Codex floating search and passage alias integration (ACTIVE)

See [palette implementation](FLOATING-SEARCH-IMPLEMENTATION-2026-11-28.md) and [Baruch/Letter](BARUCH-LETTER-ALIAS-2026-11-28.md). Shared459tests/110suitesPASS. Mac palette and alias UI plus synthetic iPhone alias/Compare verified. Visible shortcuts, rapid input and rich Notes improved; final table-cell measurement verified on Mac. Final owner7b all3builds/signatures/Dev identities PASS. Exact-head publication/CI remains; wider acceptance and migration continue. CC13 is implemented at69b04e22 with remaining acceptance ready; CC14/CC15 remain ready for Claude, not externally dispatched. Prior13484a98 hosted checks passed; new source needs its own checks. Do not duplicate active integration edits. Continuously maintain HANDOFF+CURRENT and focused evidence, including any failed checks and unfinished edges.

### CC15 — rich Notes polish acceptance, ready for Claude after Codex publishes

Read NOTES-RICH-DESIGN-2026-11-29 and current evidence first; do not revert the separate compact/document density or measured table-cell layout. Claim NotesViews/native editors before editing. Verify mixed Hebrew/Greek and RTL tables, wide/long cells, horizontal scrolling, keyboard table actions, Dynamic Type, block quotations/code and copy/undo/print. Keep selected Notes font, literal code, automatic references outside code and legacy storage intact. Extend CC14 for actual missing rich blocks and collapsible headings after evidence, without exposing Markdown. No production notes or identity migrations. This is a ready task packet, not a message sent to Claude.

### November29 — CC14 implemented, remaining acceptance/delegation

07331/2dc3/bdc3/ef1c implement dedicated verified block links and expanded rich reference cards in palette/history/peek.481/117shared, all3ownerbuilds/signatures, Mac cards/settings/navigation/history and phone repaired peek/link activation pass. Do not reimplement those earlier CC14 packets. Read NOTES-REFERENCE-PREVIEWS-2026-11-29.md. CC15 remains ready for Claude: large/wide tables, RTL/Hebrew/Greek, DynamicType, keyboard/copy/Undo and actual phone version history/print. Maintain plain legacy note storage and exact proof/offset/owner identity rules.

### CC16 — iPhone live accessibility link refresh (ready for Claude, not dispatched)

Use dedicated synthetic E666 and owned Alias note; no production/owner library. Ordinary inline reference togglesOFF and block formatON should leave3verified Scripture headers+H7225; ordinary John3:17/H430 must not be actionable. Mac passed. Phone exposed stale ordinary action names after in-place toggles but fresh ef launch/note exposed only4correct block actions. Determine UIKit accessibility cache vs current storage/navigation before changing code. Inspect RichNoteEditorIOS.updateUIView/restyle (resets attributes) and primaryActionFor. Preserve explicit Markdown links, verified block independence, selection/Undo and focus. Do not add per-keystroke VoiceOver announcements. Test live toggles, fresh presentation, active editing/marked text and VoiceOver; restore refsON/blockOFF. Record exactly what failed/passed.

### CC17 — shared book-grid acceptance (ready for Claude, not dispatched)

Owner requested3columns iPhone if readable,2Mac.0c02 uses actual width+ScaledMetric104min with2/1fallback and46pt wrapping tiles; actual LXX/KJVA Reader phone3andMac2checked. Verify Compare column picker and Search Scope Books/Chapter book stage at standard/narrow/accessibility sizes, Recognitions/Hermas, long names, touch/VoiceOver, selection/history and no emptyLXXNT. Preserve existing short labels and desktop browser structure. Do not introduce tiny text or truncate full accessible names. Actual code in PassagePicker/ScriptureSearchView; no schema/corpus/navigation changes needed.

### CC16 follow-up — storage/action diagnosis supersedes speculative restyling

November29 source1e42309c proves `updateUIView` receives both toggle changes with marked=false and storage links change6→2→1→4 correctly. UIKit/DeviceHub's exposed action list stays cached; layoutChanged(nil) did not fix it and was removed. Do not add a full attributedText reassignment, recreate editor identity, or repeatedly announce VoiceOver layout changes as a guessed workaround: protect selection/Undo/focus. Current guard prevents stale action navigation at creation and invocation, accepted actual staleJohn3:17(no navigation) vs validH7225(correctLexicon). Deferred style updates now remain pending across marked input. Shared484tests pass. Remaining: genuine VoiceOver/direct-touch matrix and composed-input settings/font changes; cached labels still open. Count-only gated DEBUG Simulator diagnostics: launch dedicatedE666 with --qa-note-style-trace and read current container's Library/Application Support/BereanNative/note-style-trace.txt. Re-resolve container after installs. No note content is logged. Restore refsON/blockOFF, leave syntheticHome/CaptureKeyboardOFF and retain originalHi hash.

### DX05 narrow completed slice — focused sidebar command

Source a904f054 fixes verified ControlCommandS broadcast with focused scene sidebar binding. Actual two distinct study windows, collapse/restore independently and disabled Presenter/Messages command accepted. See FOCUSED-SIDEBAR-2026-11-29.md. Do not reimplement global counter. Wider active-tab/pane ownership still requires design/verification; this small fix is not whole DX05 completion.

### November29 acceptance deltas — do not redo completed matrix cells

- CC13: actual owner1e iPhone H7225→KJVA/Genesis filters49→3, switching away/back and cold launch retain query/filter/3results. Same-hit opening twice makesfreshreaders; closingactive returnsMRUfilteredSearch. Still test invalid/saved chapter scopes, source-history scroll and Chapter grid.
- CC15: actual ownerb299 Mac Bold and table AddRowBelow undo exactly; all3QA note content hashes match baseline after quit. Cell selection exposes row/column controls; CmdP native one-page preview visibly retains headings/highlight/list/table/code, canceled without output. Still mobileUndo/history, RTL/wide-table/fullprint matrix.
- CC17: actual ownerb299 phone Compare picker threecolumns/longLXXnames accepted in addition to Reader; SearchScope Books threecolumns accepted at1e. Compare body-text tap selects72with73inoneLXX-only dashedgroup. Large-type runtime still unverified: UI slider writes did not change original50%/accessibilityOFF; coordinate clicks noWindowsAvailable. Leave settings unchanged, never bypass UI control policy. Main/Compare/Notes/SearchScope source wiring reviewed.

### CC18 — iPhone Presenter preview and direct launch (implemented first slice; residual acceptance)

November30 d9/38a/9418/6396 implements a real first-level More→Presenter read-only single-Scripture/saved-Notes preview, guarded local cover/source identity, rich rendering, selected verses, theme and44pt controls. Actual disabled Search/Compare, rich note/repeat, LXX label, selection initial scroll, background/return and study no-write checks passed. Do not implement another launch row. Phone selected-verse rotation/resize passes with captured-anchor3468 after b51 binding-only failed. Manual-scroll-away/near-end precision remains unverified; read current checkpoint before editing. External audience display, live unsaved draft, iPhone Compare projection and genuine accessibility remain open. Mac selected-column Compare is intentional. [Current evidence](PRESENTER-ACCEPTANCE-2026-11-30.md), [original plan](IOS-PRESENTER-PLAN-2026-11-29.md). Ready residual packet, not externally dispatched.

### Final November29 continuation — source accepted, no repeat builds for docs

Exact af4264e5 hosted46308976198 finished SUCCESS (iPhone app, both native suites/AppKit regressions, legacy job). All3 local owner6a builds/signatures pass; docs successors do not change app inputs. CC17 requested phone3/Mac2 remains delivered; large type/VoiceOver/Chapter segment matrix stays open. CC18 plan now includes exact local cover/snapshot integration and saved-note debounce boundary. Original Electron fresh-profile startup passed, but interface tool expired before interaction; processes stopped, no shared dependency rebuild. See ELECTRON-QA-2026-11-29.md before another original-app parity test. Verify tool availability before launching more QA. Keep adding notes continuously and update HANDOFF/CURRENT together; do not revive terminal watchers or mark mobile Presenter/physical smoothness done.

### November30 — ready bounded Claude acceptance packets

- CC13: claim Search paths only if a defect is reproduced; exercise invalid/stale saved chapter scope, Books→Chapter and search-result history anchor on E666. Preserve already verified H7225/KJVA/Genesis49→3, MRU and cold behavior.
- CC15: claim shared rich editor/renderer after ownership release; exercise synthetic wide/RTL Hebrew/Greek tables, mobile row/column actions, exact-hash Undo, version history and font/DynamicType. Preserve Markdown storage/canonical proof guards and no forced saves.
- CC16: claim iPhone rich editor only; genuine VoiceOver/marked-input settings changes, stale labels versus callback validity separately. Never recreate the editor or reset selection/Undo merely to clear cached labels; retain original Hi note hash.

Presenter legacy-source scan now exposes ShowOutput, LiveSync, LaserPointer, SelectionMirror and Re-sync controls in src/components/shell/PresenterControls.tsx. This supersedes an older source-audit suspicion that Laser was absent, but behavior still needs real original UI acceptance (Electron selection tooling stalls). Native output/laser/partial-selection/full-multicolumn parity remains queued; don't add clutter to the minimal launcher.

### CC19 — Compare gesture ownership and selection-reveal matrix (ready, not dispatched)

Read SEARCH-NOTES-REFINEMENT-2026-11-30.md and latest HANDOFF/CURRENT. Source828a adds measured endpoint reveal; actual Mac aligned end73 and stationary visible70/group70–73 accepted, phone acceptance pending. Do not reimplement overlay/reveal. First reproduce (1) ordinary single-click text drag vs whole-column reorder: CompareColumnDrag claims movement after5pt while content advertises text selection; design deliberate arbitration retaining whole-block drag and real selection, not global cursors; (2) iPhone Strong’s link taps inside simultaneous body-tap selection: determine whether link opens AND verse toggles, then fix hit ownership only if reproduced. Follow with independent/stacked, long endpoint/range, rapid additions/deselection, history/reorder and tab-change cancellation. Claim CompareView/CompareColumnDrag with Codex before edits. No AppModel/data/signing changes; preserve actual native cursor policy and source-specific state/viewport ownership. Return real Mac/phone evidence, source commit, all3build results and explicit remaining cases.

## December3 ready follow-up packets (not externally dispatched)

- Presenter: chapter capsule/control cluster delivered and visually accepted at a5343764; do not reimplement. Measured source/Compare audience outline delivered locally793 (see focused coverage report); next packet is duplicate-edition/stacked/drag/zoom acceptance, then original laser/sidebar parity. Preserve Pause/follow/source identity, clipped coverage and manual audience scrolling; no production data.
- Short-chapter pull: reproduce both edges in native Mac/phone, inspect actual event boundaries, add meaningful pure-intent cases only when behavior changes.
- Reading acceptance: exact source and ordered matrix in READING-UX-2026-12-03.md; keep Compare cold crop/clip and saved picker history visible.

## Ready packets after local793 (not externally dispatched)

- **CC22: coverage acceptance.** Read PRESENTER-COVERAGE-2026-12-03.md. Do not reimplement delivered normal/aligned/independent outline. Test duplicate editions with different stable UUIDs, actual drag reorder while paused, stacked mixed texts and independent zoom/window widths, clipping, hidden output/source change and no source scroll/history churn. Preserve per-column identity and coalescing; no schema/sync/signing work.
- **CC23: Compare selection lifetime — core implementation complete, wider acceptance ready for Claude.** Codex74b delivers nativeCompareSelection independent of primary/legacy intent.494package tests and actual Mac/phone warm/cold range+empty tests pass. Do not repeat the original diagnosis or revert to shared nativeSelectedVerses. Next actual matrix: mapped Jonah/Malachi/prologues, duplicate-edition pending picker+reorder, Shift anchor across cold, retarget/remove/collapse/Back and unavailable saved rows. Own focused regression/report; coordinate CompareView edits first. Read COMPARE-SELECTION-PERSISTENCE-2026-12-03.md.
- **Publication/owner checkpoint:** local793 code and newer root docs need permitted owner fast-forward/receipt copy and github push once approval review is available. Review failed due its usage limit, not safety. Do not bypass/reset/replace workers.7dfCIbothjobsSUCCESS is historical baseline only. Root HANDOFF is newer than owner HANDOFF until synchronization.

## Historical CC23 preparatory packet — superseded by December3/4 checkpoints

Read COMPARE-SELECTION-PERSISTENCE-2026-12-03.md before implementation. Strict version1-compatible/version2-mapped codec and five pure test groups are prepared, NOT wired to the app. Standard SwiftPM test execution is host-blocked; no sandbox protections disabled. Next work is guarded manual saves/last-deselect, exact local-intent acknowledgment, strict seed decoding including mapped chapters, history/reorder/pin/collapse audit, full builds and actual Mac/phone matrix. Do not redo the source diagnosis, claim the cold-selection bug is fixed, or overwrite verified793 apps with unbuilt code. Approval-service block still prevents publishing/owner staging.

## December3 final delegation checkpoint

- **Codex:** integrated manual Compare retention, stable pin/reorder/picker handling, and complete same-origin pin→independent viewport staging. Local app builds/UI evidence lives in COMPARE-SELECTION-PERSISTENCE-2026-12-03.md; verify latest source there before editing. No worker is currently dispatched to Claude by this text.
- **Claude CC24 ready — physical reading motion and controls:** exercise short/long KJVA/LXX/noncanonical chapters on Mac and an authorized real iPhone. Test both-edge pull hysteresis, short content, releasing slowly, momentum interruption, repeated selection near bottom, switching tabs with/without inspector and controls staying reachable. Do not call DeviceHub-proxy scroll failure a product pass. Confirm actual Strong’s control only on tagged chapters and adequate button targets with long chapter labels; distinguish genuine punctuation from Hermas/Recognitions display labels. Profile before changing shared reader layout; avoid replacing overlays with layout-consuming insets. Record source/runtime, exact cases and failures continuously in HANDOFF/CURRENT and focused report. No Apple voices, production/canonical/sync/signing changes or physical install without current owner authorization.
- **Claude CC22 remains ready — Presenter coverage and controls:** follow existing packet; mixed stacked texts/duplicate editions/resize/external display/Notes images/table follow/unsaved drafts and iPhone Compare presentation remain unaccepted. Retain existing measured audience outline, Pause/Hide cleanup and independently owned Presenter viewport.
- **Codex next:** exact hosted final-source tracking and remaining CC23 runtime matrix before widening UI work. Shared fulltests currently494/120. Preserve owned fixtures and owner-ready build conventions; do not use stale November blocked labels as current state.

## December4 next-owner packets

- **Codex active:** final3bee build/QA/checkpoint/publish exact CI; then full tab-type timing/inspector/multiple source-state matrix. Preserve immutable reader settings/notes and all prior selection retention. Read PICKER-CHROME-2026-12-04.md before editing. Do not reintroduce scroll-hiding reader dock or count old green as current.
- **Claude CC25 ready — picker search and accessibility:** shared picker now searches verses with AllTexts/current-text scope, straight/smart phrases and Strong’s,24-result cap and guarded prepared-row opening. Exercise rapid query/scope changes, clear/dismiss/pick races, stale chapter preview, LXX folded titles/prologues/combined records/alias references, selected-text scope, Return vs pointer/touch, large type and true VO. Mac Return and phone tap are accepted; one old AX row click dismissed without action, so verify genuine Mac pointer separately. Keep onPick ownership, raw IDs and normal/Compare history; no new-tab side effect or corpus rewrite. Own focused tests/report; coordinate source edits first. Not dispatched externally.
- **Claude CC24 physical motion/drag acceptance remains ready:** now verify fixed dock and overlay inset invariant across long/short chapter ends, keyboard, rotation, red letters/dark/ReduceTransparency; don't restore old hiding behavior. Actual cross-monitor main/Presenter dragging, blank sidebar dragging vs row reorder/text selection, instant tab/inspector/toolbar transitions and physical scroll release remain open. No production fixtures or physical installation without owner scope.
