# Berean native completion checklist

**December 26 · CC74u.** A 2,000-note synthetic comparison reduced list memory growth from about 130 MiB to 4.3 MiB. Retain thermal, phone, end-to-end playback, licensing and blind listening checks. [Listening procedure](READALOUD-LISTENING-2026-12-26.md). [Evidence](DESIGN-DELIVERY.md).

**December 26 · CC74s.** Catalog order and all 19 editions, delayed visible search cue and editor return, canceled queries and retry passed focused checks. Keep long marked-up phrases, real phone install, gesture feel, large-library browsing, full share and print checks open. [Evidence](DESIGN-DELIVERY.md).

**December 26 · CC74r.** Tested slow phone discovery against timed arrivals, repeated Mac window returns, exact note titles and the one-tab sticky round trip. Keep physical-device detection, low-memory and long-session checks open. [Evidence](DESIGN-DELIVERY.md).

**December 26 · CC74q.** Cross-reference return and formatted title checks passed on synthetic data. Keep physical phone discovery, large-library response, external keyboards and the signed update open. [Evidence](DESIGN-DELIVERY.md).

**December 26 · CC74p.** Run the reader lifetime route with the visit and history routes whenever changing reader reuse. Check all five weak-reference counters after leaving Scripture. Simulator pressure and desktop probes do not close the device memory item. [Evidence](DESIGN-DELIVERY.md).

**December 26 · CC74o.** Retain `--reader-visits-74` in Mac smoke checks. Recheck Find, picker, Display, Compare, Reading and Focus through switches, then try rapid real clicks, fullscreen and restored window sizes. Measure first draw and CPU separately. [Evidence](DESIGN-DELIVERY.md).

**December 26 · CC74n.** Passed the two-column title and independent movement walkthrough on Mac and simulator and the 500-tab reveal check. Hardware gesture sensitivity, high contrast, large text and rapid-switch isolation still need evidence. [Evidence](DESIGN-DELIVERY.md).

**December 26 · CC74m.** Verified memory-warning cancellation and retry, live and cold history, two note returns, ordered pairs, 500-tab reveal and a real simulator swipe sequence. Hardware memory, first preview and full Mac switch cost remain open. [Evidence](DESIGN-DELIVERY.md).

**December 26 · CC74l.** Completed the mounted 14-document phone pair and Mac split matrices. Checked return, blocked changes and preserving tab order. Physical iPhone and VoiceOver checks remain. [Evidence](DESIGN-DELIVERY.md).

**December 26 · CC73.** The owner approved all four recommended design groups without exclusions. See [delivery log](DESIGN-DELIVERY.md). This supersedes the CC72 design hold. Approval is for development, not merging or production rollout.

## December 26 · CC73g

- [x] Reopen a dated note from the Daily Notes folder and Calendar. Check the month, week and timeline after Back on the simulator and Mac.
- [x] Exercise the same synthetic note in a sticky and regular Mac window, including Trash, Restore and an interruption while typing. Confirm latest checkpoint on disk and no implicit replay after restore.
- [x] Compare the same saved note with a chart and table in the editor and Presenter. Exercise rotated, oversized, invalid and equal-length image fixtures on both platforms.
- [ ] Check Notes inspector results beyond the latest 500 notes. Exercise rapid history reversals before and after the upcoming snapshot changes. Repeat real phone copy and Back, held inspector and split workspace tests.

## December 26 · CC73e

- [x] Verify same-tab route identity in the two isolated application hosts, source holding, rich restore and undo on Mac, and restarting with selected verses at two positions on iOS.
- [x] Measure long-entry initial and full times, inactive cleanup and history image costs. See [reader measurements](READER-STRESS-2026-12-26.md).
- [ ] Recheck hosted compiler, gesture frame time and repeated taps with the keyboard open. Verify dates, iOS marker targets, large type, accessibility, real device copy/back and dual displays.
- [ ] Continue the [surface inventory](DESIGN-SURFACES.md) and [design delivery](DESIGN-DELIVERY.md). Signed development builds and owner review are separate from the release checklist below.

## December 26 · CC72

- [x] [design review](DESIGN-REVIEW-2026-12-26.md) and [surface inventory](DESIGN-SURFACES.md) distinguish live, captured and source-only coverage. No major redesign shipped.
- [x] Branch eviction, overlap, direct swipes, keyboard result activation and inspector note routing. See [gesture and memory evidence](READER-STRESS-2026-12-22.md).
- [x] Recorded approval for all four groups.
- [ ] Repeat the study, writing, search and compare routes on hardware and at accessibility sizes.
- [ ] Complete the uncovered matrix including graph, Trail, draft recovery, active sheet handoffs, Presenter follow near boundaries and mixed pane focus.

**December 22, 2026 · Mac and iPhone · migration active.** Start at [HANDOFF](HANDOFF.md). This is the list of conditions for closing the migration. [Full feature parity](FULL-FEATURE-PARITY.md) holds the legacy inventory and feature IDs. Its older statuses and proposed work can be superseded by owner decisions. Keep this checklist current alongside [TASKS](TASKS.md), [STATUS](STATUS.md) and [the work queue](AI-WORK-QUEUE.md).

An open box means evidence or implementation is still needed. It does not imply the feature is missing. Unless a platform is named, check both. For every closure, link a dated record with source revision, platform, OS, device or simulator, fixture, actions, expected and observed result, and remaining limitations. Reopen affected boxes after a regression. Record a deliberate omission separately with its rationale. Never infer a physical phone result from a simulator, a successful build or a direct call into a gesture handler.

## Evidence already available

- [x] [CC71 reader stress tests](READER-STRESS-2026-12-22.md) include direct simulator input in KJVA and LXX, Back and Forward through Notes, two selected verses, pressure recovery, image eviction and memory samples on both platforms. One extreme repeated flick case remains open.
- [x] 6c8841e9 removed the native Ask Berean feature and its entry points. Saved messages remain compatible. Keep the release audit below.

- [x] Baseline source 1973ee43 built and passed signing checks for Mac, iPhone and simulator. 604 package and 59 targeted simulator tests passed. Repeat on the final candidate.
- [x] [CC69–70](INTERACTION-AUDIT-2026-12-22.md) verified constant end offsets in the isolated Mac reader and iPhone simulator, selection grouping, and clean outgoing images when chapter and history previews interrupt each other through app callbacks.
- [x] [CC67–69](TAB-SPLIT-DESIGN.md) implemented live Mac panes and compact fallback. Physical drop, multiwindow and resource checks remain open below.
- [x] [CC69](INTERACTION-AUDIT-2026-12-22.md) exercised floating Mac sticky windows, note history and phone chapter previews. Actual menu, keyboard and pointer behavior still need coverage.

## Scope decisions that override older plans

- **Voice only.** Exclude nonvoice AI, including Ask Berean, generated answers, model settings, semantic embeddings, AI ingestion and remote model calls. Retire older Q08 and G02–G10 implementation plans. Keep deterministic reference parsing, full-text search, dictionaries, user-written Messages, Study Trail and ordinary notes. Preserve existing user records. Do not delete model files on the owner's computer as part of app migration.
- **Deferred.** PDF feature expansion (U17) stays parked. Protect existing documents, links and tab restoration. Interlinear (S06) was deferred in the original. Record any scope change in [decisions](DECISIONS.md).
- **Owner review.** Review the outstanding items in [the older decision brief](OWNER-DECISIONS-BRIEF-2026-11-22.md) excluding its superseded AI proposal. Keep production identities, entitlements, signing, sync, destructive tools and distribution changes separate from feature work.

## First priority · gestures, crashes and resource use

- [ ] **iPhone actual input.** Begin at Genesis 1, swipe centrally to 2 and 3, then edge Back twice and Forward twice. Check the destination, restored position, tab count and history after every release. Repeat rapidly and slowly, both directions, on a cold chapter, across a book boundary, from Notes and from a scrolled search. Repeat the CC71 Notes edge success on hardware. Investigate occasional input loss during identical rapid swipes.
- [ ] **Cancellation.** Test short pulls, crossing then retracting past the threshold, diagonal movement, reversal within 50 ms, touching during completion, interruptions by tab changes, Find, rotation and backgrounding. No phantom visit, duplicate step, stale card, frozen controls or blank flash. Verify the preview tracks the finger and the release label remains readable.
- [ ] **Competing gestures.** A selected verse group permits navigation. Text handles, pinch and normal vertical scroll retain their own gestures. Check edge taps, short and long chapter pulls, overscroll release and momentum with KJV, LXX and other texts. Cover first and last chapter boundaries, Reduce Motion and large type.
- [ ] **Crash regression.** Repeat copy → Back → Forward with selections and native text. Include cold start, restore after termination, clipboard unavailable and a large library. Inspect crash, watchdog and memory termination evidence on a physical phone. Verify no lost edits.
- [ ] **Measure both apps.** Record device, build configuration, corpus, library size, initial resident memory, peak, settled memory and retained objects. On iPhone record physical footprint when available. Separate simulator and hardware figures. Capture time to first readable text and scrolling stalls with Instruments. Compare Release builds under the same conditions.
- [ ] **Repeatable stress run.** Warm once, run three batches of 20 chapter and history round trips, then repeat with selections, Psalm 119, Compare, two panes, Presenter, many tabs, large result lists, note images, version history, messages and media. Record after each batch and again 30 seconds after closing extras. Explain sustained growth, inspect allocations and rerun after fixes. Keep sample counts with the results.
- [ ] **Pressure and recovery.** Check memory warnings, scene background, window closure and reactivation. Confirm image, chapter, query, preview and web caches release inactive resources. Check for retained editors, observers, timers or audio sessions. Keep drafts, position and foreground playback intact. Require bounded steady-state memory and no repeatable hangs or kills.

## Scripture and study · S01–S16, H01–H06

- [ ] Verify all 19 bundled texts offline, every installed book, prologues, single chapters, missing-data states and endpoints. Exercise “Jude 5”, “rec 7 6”, Hermas shortcuts, Elijah and Baruch 6 / Letter of Jeremiah aliases everywhere references resolve.
- [ ] Compare LXX numbering, superscriptions, omitted and combined verses against the source edition. Verify KJV ↔ LXX keeps the viewed verse, maps selections, restores untouched selections and respects edits. Check nonmatching passages in Compare, notes, copy and Presenter.
- [ ] Check reader preferences, Strong’s availability and reflow, translator words, red letters, chapter labels, custom themes and word replacement rules. Preserve source text and references. Verify long titles and full-height iPhone content without a blurred top strip.
- [ ] Exercise taps on verse and number, Shift ranges, gaps, dashed groups and native text selection. Exclude line padding and verse numbers from text highlights. Verify floating actions, Find above keyboard, dock, selection and the last line remain reachable together.
- [ ] Run [verse copy cases](VERSE-COPY-PARITY-2026-11-21.md) from reader, Compare, search, cross references, lexicon and notes wherever available. Check one verse on one line and multiple verses below a range heading, disjoint groups and LXX labels. Test rich and plain paste targets.
- [ ] Verify highlight offsets across font changes, Unicode and edition switches, colors, tags and annotation removal. Check unobtrusive markers, aligned hover previews, rich content and cited verses. A failed read must remain distinguishable from no annotations.
- [ ] Verify TSKe, Classic and My Notes sources, whole-row disclosure, source filters, scope and back navigation. Check automatic verse and Strong’s tracking, settings opt-outs and stale links after edits, trash and restore.
- [ ] Test Compare columns on both platforms, independent passages, unavailable books, floating pickers, smooth drag and reorder, per-column selection, scroll restoration and closing the final split. Verify Presenter shows all columns and distinct coverage outlines.

## Search, lexicon and navigation · Q01–Q07, Q09–Q10, U01–U10

- [ ] Check all-text search, phrase, substring, multiword, Strong’s, replacements, ranking, counts and filter reset. Verify Old Testament → Apocrypha → New Testament order, clear book and chapter scope, keyboard dismissal, no clipped controls and top-aligned empty results. Stress rapid query changes and large lists.
- [ ] Verify passage picker and Go across all texts. Start KJVA at books, single-book works at chapters. Check two Mac columns and three phone columns where readable, long titles, verse search and keyboard access.
- [ ] Verify lexicon occurrence context, highlighted match visibility, edition and book filters, wrapping in narrow panels, Greek and Hebrew selection, BDB links and nested Back. Track shared Hebrew article mapping DATA-01 separately from view fixes.
- [ ] Verify Mac ⌘T new tab and ⌘L replace current with selected location across tab types. Check instant focus, hover, nested Tab previews, rich note preview, Back, full search, outside dismissal and shortcut hints. Phone Go and ordinary results stay in the current tab. Desktop Advanced Search replaces the current tab even for an already-open passage.
- [ ] Test history through mixed tab types, deep links and search result return at the previous scroll position. Check last-used focus on close, reopen, pin, archive, cleanup, workspace switching and restart. Keep panel state and toolbars immediate without replaying entry animations.
- [ ] Exercise workspace rename, duplicate, delete, snapshots and context actions on inactive rows without switching. Check unnamed workspaces, large tab sets, filters, grouped pins, LXX badges, quick creation on iPhone and no accidental tab growth.
- [ ] Run the [split matrix](TAB-SPLIT-DESIGN.md) over every supported pair and direction. Check drag previews, invalid targets, cancellation, divider limits, compact rotation, keyboard focus, duplicate documents, separate windows, draft failure and persistence. Test sidebar window drag separately from row reorder.

## Notes and personal study · N01–N15, U14–U16, U18

- [ ] Verify Notes home, pinned and recent order, nested collapsed folders, empty states, tags, status, list and gallery, search and filters. Test general, verse and daily creation, calendar, sunrise boundary, time zones, duplicates, idioms and reference books.
- [ ] Check native fonts, Markdown shortcuts and rich previews across lists, hover, messages, search and versions. Round-trip untouched Markdown, tables, images, captions, lists, links, headings, callouts, highlights, code and automatic Scripture and Strong’s blocks. Test selection, undo and redo across edits.
- [ ] Test autosave, interrupted writes, concurrent editors, recovery, version comparison and restore, trash and undo. Verify title and body behavior separately. Test Mac ⌘P, rich print layout, anchored share sheets, Files, Markdown export and reimport and e-Sword review. Resolve Mac vault and BibleGateway import scope before claiming parity.
- [ ] Verify sticky creation from menu bar, ⌘T, ⌘L and Notes. Check window focus, pin above windows, distinct library pins, deletion, reopening and edits in another window. Check the iPhone sticky section.
- [ ] Exercise Study Trail recording, branches, search, tag graph, rename, merge and deletion. Test Messages folders, Unfiled, replies, pins, edit with another draft pending, Shift+Return, links and restore. Ensure no automated assistant behavior.

## Presentation, media and voice · U07, M01–M09

- [ ] Run the [Presenter audit](PRESENTER-AUDIT-2026-11-28.md) in both scroll directions, including short source with long audience view, chapter end, resize, second display, pin, title transitions, text selection, compact controls, multi-column sync and disconnect.
- [ ] Test video browse, playback, PiP, transcript search, timestamp links, offline handling, account isolation and cleanup after closing a tab. Document platform limits on automatic PiP.
- [ ] Finish Berean Voices playback beyond text preparation. Test download, integrity, removal, cache size, offline playback, pronunciation and cancellation. No Apple voice fallback. Play from the first selected verse in reading order, including reverse and noncontiguous selection.
- [ ] Check seeking, queue, speed, follow highlighting, interruptions, background, lock-screen controls, audio route changes and phone sleep timer. Verify no overlapping players after changing chapters, workspaces or panes.
- [ ] Audit both shipped targets for nonvoice AI UI, command aliases, tips, shortcuts, settings, deep links, linked libraries, network traffic and background model tasks. Verify old saved routes fail safely and user-authored data survives.

## System integration and release · U11–U13, U15, A01–A15

- [ ] Verify onboarding, first steps, tips, shortcut search, settings persistence, menus, resize cursors, hover, focus, light and dark icons, launch sharpness and window restoration. Test keyboard-only use, VoiceOver, Dynamic Type, contrast, reduced transparency and motion on both platforms.
- [ ] Verify Dev-only deep links, Shortcuts, Spotlight indexing and deletion, notifications, file permissions and sharing. Resolve widget and Share Extension scope before any entitlement changes.
- [ ] Rehearse migration with disposable legacy copies. Compare row identities, timestamps, attachments, annotations, settings and workspace order. Test older-client reopen, interrupted migration, backups, recovery and rollback. Never test against the owner's live library.
- [ ] Validate the compatible journal offline and, only with authorization, in isolated Dev sync. Test concurrent edits, conflicts, tombstones, retries, offline replay, device clocks and mixed client versions. Document recovery. Keep production writes disabled pending separate owner approval.
- [ ] Review sandbox, privacy, secrets, log redaction, crash reporting, licenses, store disclosures and accessibility. Test clean installation and upgrade, Mac signing, notarization and update path, iPhone provisioning and release distribution. Record owner decisions for any deliberately omitted integration.
- [ ] Run current CI, package and native interaction tests and signed builds against the same source. Review unresolved parity entries and regressions. Attach evidence and known limitations. Owner controls merges for 22 → retarget and verify 23 → 24. Recheck live PR state before acting.
- [ ] Follow [install-ready handoff](INSTALL-READY-HANDOFF.md). Update HANDOFF, CURRENT-STATE, work queue, decisions, changelog and evidence. Leave the signed Dev builds in ~/Berean-native, restore any changed input access and include launch and installation commands. Never declare production cutover based on a Dev build.
