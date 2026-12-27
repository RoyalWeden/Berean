# Berean Native Migration — Live Status

**December 26 · CC74u.** Both Notes browsers use lightweight rows and retain full editor/share fidelity. Neural listening and playback state work are active. [Voice checkpoint](READALOUD-LISTENING-2026-12-26.md). [Evidence](DESIGN-DELIVERY.md).

**December 26 · CC74s.** The catalog, Go and Notes return paths now have real editor and routing checks on both platforms. The search task discards stale IDs and keeps the existing retry state. Keep physical testing separate. [Evidence](DESIGN-DELIVERY.md).

**December 26 · CC74r.** A fixed-width Mac study window, more chances to detect a recently connected phone, and asynchronous note lookups are on the draft. Built and tested in synthetic workspaces. The last hosted native run at `568f9ec9` passed. [Evidence](DESIGN-DELIVERY.md).

**December 26 · CC74q.** My Notes return, formatted titles and long-note search are in the branch through `af4d6e65`. All 666 package tests passed. Check Xcode 26 CI for the explicit iPhone initializer. [Evidence](DESIGN-DELIVERY.md).

**December 26 · CC74p.** Passed the 70-position lifetime check on both apps. Scoped Notes now reads preview bodies by page. The local 663-test run and renderer checks passed. [Evidence](DESIGN-DELIVERY.md).

**December 26 · CC74o.** Compare avoids redundant scroll writes. Mac document switches keep their toolbar and reject events from a detached reader. New mounted tests exercise different scroll offsets even for identical selections. [Evidence](DESIGN-DELIVERY.md).

**December 26 · CC74n.** Short work labels, iPhone contrast and the movement explanation verified on Mac and simulator through `45078afd`. The 500-tab reveal check is now repeatable. The signed checkpoint still needs refreshing. [Evidence](DESIGN-DELIVERY.md).

**December 26 · CC74m.** History motion and large-workspace selection tested at `1b61e982`. Mac reader mounting and first iPhone snapshot still need work. Last signed owner checkout `847b5ca1`. [Evidence](DESIGN-DELIVERY.md).

**December 26 · CC74l.** `cd943662` keeps the complete iPhone document toolbar available when two tabs are paired. Both platforms passed the navigation matrix, including a refused note departure and retry. Mac splits and iPhone pairs each passed all 182 mounted combinations. [Evidence](DESIGN-DELIVERY.md).

**December 26 · CC74k.** Mac drag previews and cancellation passed through all 182 pairs. Physical mouse coverage includes a four-pane layout and repositioning an already displayed tab. Remaining edge cases are listed in CC74k. [Evidence](DESIGN-DELIVERY.md).

**December 26 · CC74j.** Mac large-workspace and split-editor regressions have reproducible tests. The native editor no longer accepts inactive input or hides the top of a short note on return. [Evidence](DESIGN-DELIVERY.md).

**December 26 · CC74i.** Chapter filter recovery and partial-row returns landed on the draft branch. Actual Mac wheel and iPhone filter checks passed. Signed build and device status are tracked separately in HANDOFF. [Evidence](DESIGN-DELIVERY.md).

**December 26 · CC74h.** Both editors passed the mounted exact-draft, failed-update and retry checks. The route matrix is green at 1,080 Mac and 1,006 iPhone checks. Mac Compare now excludes unrelated wheel input. This is isolated QA. [Evidence](DESIGN-DELIVERY.md).

**December 26 · CC74g.** Return paths for iPhone note links, interrupted chapter turns and partial Mac Presenter changes now have running-app checks. No sync, production library, signing or merge changes. [Evidence](DESIGN-DELIVERY.md).

**December 26 · CC74f.** Rich My Notes references and live iPhone Back positions landed on the draft branch. 651 release tests passed. Version on the owner’s devices is separate. [Evidence](DESIGN-DELIVERY.md).

**December 26 · CC74e.** Both hosts passed the note indicator, trim and quick history exercise. Desktop and simulator moves verified through native menus. Recheck hosted Swift status at the next revision. [Evidence](DESIGN-DELIVERY.md).

**December 26 · CC74d.** Live launch and tab shelf landed through `356294e3`. Current tab reveal and search verified on simulator. Next reduce repeated workspace label creation and note retention. [Evidence](DESIGN-DELIVERY.md).

**December 26 · CC74b.** Review `12727d9c` through `4f6d13cb`. Inspector Back and column identity now travel with a visit. Hold and dedicated layouts use a separate preview. Continue Go To split checks and review the next hosted result. [Evidence](DESIGN-DELIVERY.md).

**December 26 · CC73k.** Three signed development products at `245afc3f`. The iPhone install and launch succeeded. Mac Applications replacement waits for the owner to quit Native Dev. The release package passed 634 tests and the selected simulator run passed 62. [Evidence and scope](DESIGN-DELIVERY.md).

**December 26 · CC73j.** Signed 246eab34. Compare study follows the right column, and closing tabs now drops stale caches. KJVA / LXX Psalm notes remain shifted across editions. Applications still running eaf1a17a. [Evidence and scope](DESIGN-DELIVERY.md).

**December 26 · CC73i.** Mac and iPhone returned to the exact study match. Back and Forward work from the iPhone note margin. The audience no longer reports an unavailable passage before Compare finishes. Signed build 82aefc75. [Evidence and scope](DESIGN-DELIVERY.md).

**December 26 · CC73h.** 40/40 iOS Back images after capturing only the applied visit. All Notes no longer stops at 500 entries. 622 release tests, 64 selected simulator tests and 47 offline installer tests passed on the checkpoint. [Evidence and scope](DESIGN-DELIVERY.md).

**December 26 · CC73g.** Signed Mac, simulator and device source 980d3389. Daily calendar return paths and competing sticky edits exercised with isolated data. Release suite and navigation matrix green. Applications is open. Check the hosted jobs. [Evidence and scope](DESIGN-DELIVERY.md).

**December 26 · CC73f.** Verified 2963a721 Mac, simulator and iPhone products. Owner checkout detected a paired phone on Wi-Fi using --check. No install on the handset and no replacement of the running Mac copy. Live selection follow passed in two Mac windows. [Evidence and scope](DESIGN-DELIVERY.md).

**December 26 · CC73e.** Back, Forward, selection and two relaunch positions exercised on the iOS simulator. Mac tested quoted inline search, personal references, note restore and undo. Earlier CI found a toolchain-specific Study Tools failure fixed in cbd58d58. Check bf2454e7 separately. [Evidence and scope](DESIGN-DELIVERY.md).

**December 26 · CC73d.** All three products through 1efca275 verified. The development app in Applications remains open on the earlier build. Fixed a real simulator freeze and measured complete large-entry results. [Evidence and scope](DESIGN-DELIVERY.md).

**December 26 · CC73c.** Both GitHub checks passed for e37bdbac. Measured long history and large entries through 39484033. Keep the cold Strong’s display and large-entry latency issues open. [Evidence and scope](DESIGN-DELIVERY.md).

**December 26 · CC73b.** Reading return, Mac study modes, sources beside writing, availability-aware comparisons and contextual phone selection integrated through e37bdbac. Hosted CI pending after a compiler timeout. [Evidence and scope](DESIGN-DELIVERY.md).

**December 26 · CC73a.** Signed builds at 32b50f11. Installer correctly refused to replace an open development app. Integrated Presenter, Notes and search checks recorded. Navigation and mobile shelf work continues. [Evidence and scope](DESIGN-DELIVERY.md).

**December 26 · CC73.** Deliver the Mac app at `/Applications/Berean Native Dev.app` alongside untouched `/Applications/Berean.app`. After all three signed builds in ~/Berean-native run `npm run native:mac:install -- --built` there, verify the installed app and include the Applications launch path. The standalone rebuild command is `npm run native:mac:install`. Do not force quit any owner process. Phone discovery now uses Xcode JSON. Use `npm run native:ios:device -- --check` without installation or `npm run native:ios:device` for owner installation. These supersede older launch instructions.

**December 26 · CC73.** The owner approved all four recommended design groups without exclusions. See [delivery log](DESIGN-DELIVERY.md). This supersedes the CC72 design hold. Approval is for development, not merging or production rollout.

December 26 · CC72. Signed eaf1a17a, [design review](DESIGN-REVIEW-2026-12-26.md) delivered for owner decision. Shared 604 and simulator 59 passed, plus a 60-case document and space matrix. Owner subsequently approved all four directions. See HANDOFF for build and device limits.

December 22 · Signed 79d1f7c0. Direct simulator input confirmed grouped selection and Notes history. 604 package and 59 simulator tests. See [completion checklist](COMPLETION-CHECKLIST.md). [CC71](READER-STRESS-2026-12-22.md).

December 22 · Signed 1973ee43. Chapter and history preview handoff checked on simulator. End selection checked in Mac QA. 604 package tests and 59 simulator tests passed. [CC70](INTERACTION-AUDIT-2026-12-22.md).

December 22 · Verified signed f4795918. Mac floating stickies, menu and version changes plus iPhone chapter cards, stable selection and history. 604 package and 59 simulator tests. [CC69](INTERACTION-AUDIT-2026-12-22.md).

December 22 · Verified three signed Dev apps at 0782f3f8, 603 package tests and 28 simulator tests. [CC68](INTERACTION-AUDIT-2026-12-22.md).

December 22 · Signed apps verified at `986e798d`. Temporary Mac split canvas and compact iPhone pairs implemented. Real mouse release still open. [CC67](INTERACTION-AUDIT-2026-12-22.md).

December 21 · Verified signed apps at `43e54409`. Native fixture preview and cancellation passed, full-app mouse release remains open. [CC66](INTERACTION-AUDIT-2026-12-21.md).

December 21 · Signed source `7a4f3c21` plus test-only fix `d20270e0`. 599 Release tests across 143 suites and 20 iPhone simulator tests passed. [CC65](INTERACTION-AUDIT-2026-12-21.md).

December 21 · Signed source `5486e7f0` verified on all three targets, simulator note launch checked. [CC64](INTERACTION-AUDIT-2026-12-21.md).

December 21 · Signed source `102d4830` verified on three targets. 592 shared tests and 12 simulator tests passed. [CC63](INTERACTION-AUDIT-2026-12-21.md).

December 21 · Ready source `e7721b35`. Signed Mac, iPhone and simulator builds verified in ~/Berean-native. See [CC62 evidence](INTERACTION-AUDIT-2026-12-21.md) for remaining checks.

December 21 · Ready source `af308269`. Mac, iPhone and simulator Dev builds signed and verified. 589 shared tests in 142 suites and seven targeted iOS tests passed. [Interaction audit](INTERACTION-AUDIT-2026-12-21.md) covers annotation recovery and earlier selected-verse gesture checks.

December 21 · Ready source `1171e3c0`. Signed Mac, iPhone and simulator products passed verification. 587 shared tests and 66 targeted iOS cases passed. See the [interaction audit](INTERACTION-AUDIT-2026-12-21.md) for simulator gesture evidence, Spotlight retest, remaining visual and device coverage, and library checks.

December15 — readyfd194fd0 preserves document-wide reference context across native Notes cards/Print and exact Unicode formatting offsets.581sharedtests/140suites, actual renderer/table checks,18iOSfunctions/19cases across two runs and actual iOSproduction-parser checks/all3signed builds/final hashes PASS. Raw projection/source/card offsets and original QA rows unchanged. c612eb86 is verification-only. UI/IME/Undo/latency breadth remainsCC56; generic split integration separatelyCC57. [Evidence](NOTES-REFERENCE-CONTEXT-2026-12-15.md).

December15 — readye4172932 renders imported single-line reference links/backlinks without source writes and preserves rich link-label emphasis/code.576sharedtests/138suites,7actualiOSruntime cases, actual Mac renderer/table and separate iOSproduction-parser checks, all3signed builds/final hashes PASS. Original QA rows unchanged.0b09c1e3 adds durable iOS verification; actual UI/multiline/split-block breadth remainsCC55. [Evidence](NOTES-REFERENCE-IMPORT-2026-12-15.md).

December15 — Notes complete-read error/Retry follow-up source9b543ccc:569sharedtests/137suites and actual production snapshot harness PASS. All3signed owner builds/final hashes and actualiOSSQLite2functions/4expandedcases PASS; original QA rows unchanged. Ready9b543ccc. Legacy contract and desktop top anchoring preserved; fresh UI acceptance remains open inCC54. [Evidence](NOTES-SEARCH-FAILURE-2026-12-15.md).

December15 — ready a9948be0 fixes cross-form idiom phrase hits and stale canonical-Unicode snapshots.567sharedtests/136suites,3actualiOSSQLite tests and all3signed builds PASS. No persistent source/schema changes or new UI acceptance claim. Rich editor work retained; one owned phoneNoteshost cleanup still pending CUA. [Evidence](IDIOM-PHRASE-SEARCH-2026-12-15.md).

December15 — ready e800a3fe rich idiom editing/creation, unified guarded metadata recovery and complete matching-term copy.564sharedtests/all3signed builds PASS; scoped Mac/iPhone failure/retry and Mac restart/conflict recovery accepted. Phone empty ownedNoteshost cleanup remains pending after CUA loss; originals unchanged. [Evidence](IDIOM-EDITING-2026-12-14.md). MigrationACTIVE.

December14 final verification — both new Unicode Notes regressions PASS on actualiOS27SimulatorSQLite,2passed/0failed/skipped, xcresult confirmed. iPhone keyboard/IME interaction remains open; all3ready products unchanged. [Evidence](NOTES-UNICODE-SEARCH-2026-12-14.md).

December14 — ready8dec1e4c native Unicode Notes search;558tests/134suites, rich excerpts and all3signed builds PASS. Mac Greek/Hebrew lookup/top-anchored matching/empty search accepted. iPhone Unicode entry UI unverified due tool dropping characters; scoped note lifecycle/cleanup passed. [Evidence](NOTES-UNICODE-SEARCH-2026-12-14.md). MigrationACTIVE.

December14 — Ready6f80474e narrows animated Mac selection redraws to visible rounded borders;84pixel regressions and scoped adjacent/disjoint/scroll/Clear/Strong’s reflow acceptance PASS. All3builds/signatures reverified, device refreshed from same source, original QA rows unchanged and input restored. Previousd38hosted native+legacySUCCESS; successor pending. [Evidence](READER-OUTLINE-MOTION-2026-12-13.md). Broader motion/cursor/accessibility/parity remains open.

December13 — Ready source1043a842 fixes desktop Notes search centering (actual no-match/match/Clear passed). Native idiom meaning/term/alias search and query-relevant rich floating previews accepted on Mac/iPhone; default legacy query contract/schema/source preserved.556 shared tests, actual renderer and all3 builds/final signatures/hashes PASS. Owned QA fixtures cleaned, originals unchanged, input restored. [Evidence](IDIOM-SEARCH-2026-12-13.md). CC50/51 ready, not dispatched; broad migration ACTIVE.

December13 final — ready source `5efe2ddc`: Recognitions quick verse ranges accepted on Mac/iPhone; phone Roman-book Go reuses its host. **553 shared tests**, actual Notes renderer and all3 fresh builds/post-UI signatures and hashes PASS. Earlier b472 rich Share/Print composition retains exact source/reference offsets. Original QA rows unchanged; owned hosts closed, input restored. See [quick navigation evidence](OWNER-UX-2026-12-12.md#december13-quick-range-continuation) and [output evidence](NOTES-DOCUMENT-OUTPUT-2026-12-12.md). Broader parity/physical/accessibility/performance checks remain open.

December13 — b472923a delivers coherent idiom Share/Print;552 shared tests, actual-source renderer, all3 owner builds/signatures and scoped Mac/iPhone Print previews PASS. Original QA rows unchanged; input restored. Direct inactive-workspace context/Rename/Icon/Snapshot accepted by actual pointer; older unresolved entries below are historical. [Output evidence](NOTES-DOCUMENT-OUTPUT-2026-12-12.md), [pointer evidence](WORKSPACE-POINTER-2026-12-12.md). Quick-address range extension now in progress; broader migration ACTIVE.

December12 continuation —55a85b72: faithful saved-note duplication and rich idiom browse/peek/list previews,549shared tests/all3owner builds/signatures and scoped Mac/iPhone UI PASS.733 clears held history preview on background/return and respects Reduce Motion in source; enabled-preference runtime open. Direct workspace right-click remains unresolved in automation; ellipsisworks. Original documents preserved,10/9tabs and input restored. [Exact source/failures/limits](NOTES-CARD-PARITY-2026-12-12.md). Migration ACTIVE.

December12 — Source `d8364f23`: all3 signed owner builds and545 shared tests PASS; scoped Mac/iPhone shortcuts, current-tab Search/history and real-page gesture previews accepted. Floating Compare capsules accepted in aligned Mac/narrow iPhone view; reduced observed-state wheel bookkeeping, but measured smoothness open. Inactive-workspace Rename/Duplicate accepted; direct right-click/icon/snapshot breadth open. Ready CC45–48, PDF deferred, goal ACTIVE. [Exact evidence and preservation](OWNER-UX-2026-12-12.md). Prior20e optional-pipe tables passed534tests/all3/scoped UI, [table evidence](NOTES-TABLE-COMPATIBILITY-2026-12-12.md).

December 12 — App `2762f5d7`: all three signed owner builds, 529 shared tests and scoped rich-card Mac/iPhone acceptance passed. Hosted Simulator compilation now passes after a034; complete current-head CI pending. Exact preserved/changed QA fields and cleanup are recorded in [evidence](NOTES-FORMATTED-DICTIONARY-2026-12-12.md).

December 11 — Source `4ac46438`: all three owner builds/signatures passed. Actual iPhone workspace preview/Rename and Mac duplicate-history protection accepted; original QA rows preserved and input restored. Full package regression passed: 525 tests across two runners. See [workspace evidence](WORKSPACE-ORGANIZATION-2026-12-11.md).

December11 appf8ce8afa/buildguard4a2125cf: all3builds/finalstrictsignaturesPASS; actual4panePresenter continuity/Pause/Resume/HideShow/sourcecloseaccepted; standaloneidentity/motion/5coveragegroupsPASS. NormalMac/Simulatorbuildcommands+3signatureguardfixturesPASS. Original6notes/40tabs unchanged,10active,QAquit,keyboardroutingrestored. RemainingCC42/41/37matrixopen; see PRESENTER-CONTINUITY-2026-12-11.md.

FinalDecember11 source7a9f32cf: all3 owner builds/signatures and independent fresh IntelSimulator x86_64 buildPASS, resolving prior5f8 hosted compiler timeout locally. Runtime recovery evidence remainsphone5b/Maca7; latest hosted result pending. Full522/126 tests remain valid for unchanged core.

December11 appa7baeb58: all3 owner builds/strict signaturesPASS; full522tests/126suites and9draft testsPASS. Private Notes recovery implemented with scoped real Mac/phone departure/relaunch/failure/retry and Mac conflict/copy checks. Wider recovery/Presenter/edition/accessibility acceptance remains open. Ready builds, clean ownedfixtures and restored input recorded in NOTES-DRAFT-RECOVERY-2026-12-11.md.

December11 app8bb39f56: all3 owner builds/signatures PASS. iPhone verse-note direct/nested failed-save Back/retry and nested pan/edge blocking accepted; originals unchanged, fixtures recoverably cleaned, keyboard released. General lifecycle recovery and broader parity remain OPEN. See NOTES-SHEET-SAFETY-2026-12-11.md.

**December10 — app727c7c44:** reachable iPhone toolbar NewTab; mapped KJV/LXX selections with exact untouched return and semantic reading alignment; stale edition callback guards; safe fresh-snapshot Notes folder recovery. All3ownerbuilds/signatures and scoped actual Mac/phone tests pass;27focused shared tests pass. Split selections show only the displayed chapter, wider mapping/phone-edition/VO/rapid-race tests remain open. [Exact evidence](EDITION-FLIP-2026-12-10.md).

**December9:** app13a28604 delivers iPhone explicit-only new tabs, independent scope/Options reset on both platforms and Find-protected chapter swipes. Scoped actual Mac/Simulator checks and20focused shared tests pass; all3ownerartifacts/signatures ready. Pinned/deep/VO/physical matrix remains open. Latest owner iPhone policy supersedes old fresh-reader links. [Exact evidence and next checks](IOS-NAVIGATION-AND-SCOPE-2026-12-09.md).

**iPhone swipe reliability — app source `320bca1d`:** actual testing found horizontal chapter pans rejected by zero UIKit velocity;41travel-first direction alone still failed because translation reset at release.320 retains raw total finger travel across recognition/release for chapter AND history pans. Actual D50Genesis20→21→20, short-swipe cancellation, edgeBack→21/Forward→20 in same host, selection-blocked swipe, Clear and vertical reading PASS. All3ownerbuilds/signatures and post-UI hashes/signing SHA PASS30852terminal0. Original9 full active phone tab rows/all3 notes unchanged; ownedhost closed/Alias restored, diagnostic flag removed, Home/portrait/CaptureKeyboardOFF. [Full trace/failures/acceptance](READING-MOTION-2026-12-07.md).

**Short-source Presenter fix — app source `74f7fa88`:** owner’s Recognitions, Book10 chapter44 now accepts main-reader scrolling even though the chapter fits there. A synchronous weak route moves the independently sized audience only; exact active tab/edition/Pause/Hide guards, no saved source-offset changes, long-reader semantic follow retained. Actual native main wheel up/down/end, Pause/Resume/Hide/Show, accessible audience page action and longPsalm119 follow PASS. All3ownerbuilds and post-UI signatures/hashes PASS (40160 terminal0); original10 full active Mac tab rows/all4 note rows unchanged. Phone not touched this pass. PDF deferred; broad migrationACTIVE. [Exact evidence and remaining gates](READING-MOTION-2026-12-07.md).

**December7 motion/chrome checkpoint — app source `401c7e55`:** PDF deferred (e4c782ed parked; cbb5c923 reverts it). iPhone Notes has a compact native inline title; tab cards use quieter previews/in-card close targets. Normal chapter and root history pans now have visible progress/retract/commit cues with visit guards; gesture UI acceptance remains open because CUA coordinate drag reports noWindowsAvailable. Mac Presenter uses continuous verse spans/frame follow and isolated coverage observation. Actual paused200→220/local-scroll220→240 keep the audience passage; Resume/Hide/shortPsalm117 PASS. All3ownerbuilds and post-UI signatures/hashes PASS;10Mac/9phone original tabs and4/3fullnote rows unchanged. No physical install. [Exact source, failures, runtime evidence and next tests](READING-MOTION-2026-12-07.md).

December7 History74010f60: shared iPhone floating local Find/options/navigation replaces reserved inline/root controls, guarded by active workspace/tab/type. Mac layout retained and actual filter/category smoke PASS. Phone filtering/StudyOnly/fresh-reader-close return/final-row clearance PASS; original9phone/10Mac tabs and full note rows unchanged. All3ownerbuilds/signatures PASS.300paging/deep anchors/VO/maxsize/physical remain open. [Exact evidence](BROWSER-SEARCH-DOCK-2026-12-07.md).

December7 follow-up: Workspace Tabs joins shared iPhone search overlay; utility icons bounded to19pt in44pt targets while query text remains dynamic. Largest-size portrait/landscape Tabs and workspace single/ambiguous/no-match Return accepted.6ac9da7f explicit page initializers fix real hosted Swift private-init compile failure; built68b98282 all3 signatures PASS, new hosted compile passes/tests pending. Original9tabs/full3notes unchanged. D50 normal text slider restoration remains open (0% vs original50%); no physical/owner settings touched. [Evidence](BROWSER-SEARCH-DOCK-2026-12-07.md).

December7: iPhone Notes/Lexicon/main Tabs/Workspaces/Archived Tabs use floating glass local search with one bottom region, keyboard-aware controls and retained content space. Notes current-value submenus and Lexicon inline title reduce clutter; iPhone Advanced Search main shell uses glass. Final6d57629a all3ownerbuilds/signatures and scoped portrait UI PASS; original9 tabs/all3fullnotes unchanged after owned fixture cleanup. Desktop layout retained. Physical/large-type/VO/landscape/deep offset and remaining WorkspaceTabsPage rollout open. [Exact source, acceptance and limits](BROWSER-SEARCH-DOCK-2026-12-07.md).

December5 Notes reliability e291b9a2: complete nested-safe browse snapshots, initial failure Retry and refresh failure retaining last good list. Mac injected failure/repair/retry and phone complete-list refresh accepted; iPhone stale Pin/Unpin context/swipe actions fixed and repeated in-place toggles accepted. All3ownerbuilds/signatures and507tests/123suites PASS. Broader physical/VO/offset/parity remains open. [Details](NOTES-READ-RELIABILITY-2026-12-05.md).

December5 follow-up786cdc45: restored/external/history Notes queries run immediately; only local typing waits160ms. Exact request/seed/edit leases reject stale tasks. All3ownerbuilds/signatures and scoped Mac/phone query-return/BackForward acceptance PASS. Deep scroll/layout/physical/VO and original parity remain open.

December5 Notes browse sourcefd4e5541: all3ownerbuilds/signatures PASS; initial per-tab options and exact deferred viewport ownership implemented. Actual Mac query/filter/note return, external-search Back/Forward and folder-search Back; phone query/type-filter tab returns PASS. Original notes unchanged,10/9tabs. Broad committed Notes caches/deep scroll/physical motion/VO remain open. [Details](NOTES-BROWSE-OWNERSHIP-2026-12-05.md).

December5 filter follow-up:53b6709c all3builds/signatures PASS; Mac native role/default activation/Genesis warm-reset and phone book/word/order/clear matrix accepted. Package unchanged from499tests. Real VO/deep scrolling and committed Notes cache remain open. See LEXICON-WARM-ENTRY-2026-12-05.md.

December5 latest:4dd519b7 all3ownerbuilds/signatures PASS;499tests/121suites PASS. Full/compact Lexicon warm caching and scoped runtime acceptance delivered. HANDOFF/CURRENT contain exact tests, untouched-data proof, UI proxy limits and open parity work.

December5: sourceec30d2af all3 owner builds/signatures PASS. iPhone explicit chapter/verse/tab/history arrival fixes and warm Search/Lexicon caches delivered; actual scoped matrix and7focused tests PASS. See [current checkpoint](CURRENT-STATE.md), [scroll matrix](IOS-READER-SCROLL-2026-12-05.md) and [warm Search](WARM-SEARCH-2026-12-05.md). Broad migration ACTIVE; physical momentum/rapid race/VO and full parity open.

December4: final3bee implements picker verse-text/phrase/Strong’s search, prepared-title-safe/stale-result guards, fixed larger regular-glass phone controls, native background/Presenter drag surfaces, opening caption expansion, centered audience follow, trailing Compare toolbar and cached warm edition controls. All3ownerbuilds/signatures and scoped actual Mac/phone checks PASS; data/hashes unchanged. Physical motion/cross-monitor/full timing matrix remains open. [Precise acceptance and recovery evidence](PICKER-CHROME-2026-12-04.md).


December3 continued: **manual Compare retention implemented at74b069c5**, separate local bookmark preserves primary reader/legacy picker and supports mapped chapters, Shift anchor and explicit empty intent. Repeated picker overrides manual data; pin/reorder metadata remaps by stable identity.494tests/120suites, native reader/background/pull/coverage harnesses and all3ownerbuilds/signatures PASS. Actual Mac/phone warm+cold range/empty selection accepted; Mac pin/cold and repeated picker accepted. Pin→independent cold viewport fixed by e20/e1; final e1all3builds/signatures and actual Mac cold top10 in both panes PASS. Final e1 phone pin→cold top71 in both panes also PASS. Published code/checkpoint4328016e draftPR24 exact47282515340 running;74b auto-cancelled when superseded. Documentation successors need their own CI. [Precise evidence and remaining gates](COMPARE-SELECTION-PERSISTENCE-2026-12-03.md).


December3 later: local793 delivers measured Presenter source/Compare outlines, full-row grouped Compare selection and repaired Lexicon wrapping. All3ownerbuilds/signatures and scoped actual Mac/phone checks pass; new source remains unpublished because approval service could not review a network action. [Exact evidence and remaining matrix](PRESENTER-COVERAGE-2026-12-03.md). HANDOFF/CURRENT are authoritative;7dfhostedbothjobsSUCCESS covers only7df.

December3: reachable iPhone reader controls, selection clearance stabilization, actual-tag Strong’s buttons, Presenter scroll deduplication/compact controls/floating label, constrained lexicon definitions and compact Search text catalog implemented. [Exact tested boundaries, build evidence and remaining tasks](READING-UX-2026-12-03.md); HANDOFF/CURRENT govern readiness. Audience outline, physical gestures, normal phone selection and final cosmetic checks remain open.

November30 Search/Notes: source546f grouped scope/presets/result-ellipsis removal and invalid-scope guards; c58c draft-history/table menu safety. Shared485/119 PASS, actual Mac+iPhone filters/context actions PASS, all3builds/signatures PASS; remaining evidence in [focused report](SEARCH-NOTES-REFINEMENT-2026-11-30.md). HANDOFF/CURRENT govern readiness.

November30 current: iPhone More→Presenter now opens a real read-only single-Scripture/saved-Notes snapshot. Selected verses, initial scroll, LXX label, rich saved Notes, local size, background/return and unchanged study data accepted. Mac Presenter gains captured rich reference cards/Notes font/coherent heading zoom and immutable Pause; explicit table containment fixes AX labels/recursion while retaining native text selection. Source3468 all3 owner builds/signatures pass; selected-verse font/rotation restoration passes. Manual-scroll precision, VoiceOver, external displays/live drafts/iPhone Compare remain open. Exact d9 hosted46386473940 and6396 hosted46389815088 SUCCESS; final3468 source/checkpoint needs its own hosted result. [Current evidence](PRESENTER-ACCEPTANCE-2026-11-30.md). Earlier pending/absent labels below are historical.

November29 final accepted source6a9f5863: requested3-column iPhone/2-column Mac book grids, explicit picker APIs, focused Mac sidebar command and guarded live iPhone note links. All3 owner builds/signatures PASS; full484sharedtests/118suites PASS. Exact af4264e5 hosted run46308976198 completed SUCCESS (iPhone build, both platform suites, AppKit regressions, legacy job); hosted Mac build skipped existing Xcode gate, local Mac build PASS. Phone Reader/Compare/SearchScope grids and Mac2-column browser actually checked. Large-type/VoiceOver and phone Presenter remain open. HANDOFF/CURRENT are authoritative; older pending labels below are dated history. [Evidence](NOTES-REFERENCE-PREVIEWS-2026-11-29.md).

Latest86361cfb: complete Compare modifier-chain inference split passes all3 local builds/signatures and actual Mac/iPhone selection/picker/publication checks; exact hosted a2a55eb4/run46306957009 pending after three earlier compiler failures. iPhone Presenter is actually absent (legacy also lacks it); owner mobile capability remains new requirement, readyCC18 in [phone Presenter plan](IOS-PRESENTER-PLAN-2026-11-29.md).

Latest November29 source647d9dc8/a904f054: focused Mac sidebar shortcut fixed and verified across two study windows, Presenter and Messages; actual original note content hashes retained after cleanup. Compare study refreshes now use explicit typed helpers after a second hosted inference timeout. All3 latest local builds/signatures PASS; exact647 hosted46304892986 pending. Wider DX05 and accessibility/physical matrix remain open. [Focused sidebar](FOCUSED-SIDEBAR-2026-11-29.md), [evidence](NOTES-REFERENCE-PREVIEWS-2026-11-29.md).

November29 follow-up b29964c8/1e42309c: live iPhone action ownership guard, composed-input deferred style retry, shared484tests/118suites and all3 local builds/signatures PASS. Actual final iPhone Search Scope Books/retained filters/cold launch/fresh repeated result/MRU close, reader/Compare grouped selection and Compare3columnpicker accepted; Mac formatting/table Undo exact source restoration and rich CmdP preview accepted. Hosted4d5e failed older compiler Compare inference; b299 separates expressions, new exact-head46303634070 pending. Stale UIKit action labels, true VoiceOver/IME and large-type/chapter-grid matrix remain open. [Evidence](NOTES-REFERENCE-PREVIEWS-2026-11-29.md).

November29 rich-preview/UI checkpoint:07331/130e/0c02/2dc3/bdc3/ef1c add dedicated block navigation, verified expanded reference cards, owner-requested utility/footer hover and3phone/2Mac book grids.481tests/117suites and all3finalownerbuilds/signatures PASS. Actual Mac cards/history/settings/hover/2columns, phone3columns and H7225 action checked. QA caught a missing preview environment crash; ef fixed it and repeated phone long presses/Open pass. Wider accessibility/DynamicType/Compare/SearchScope/history/Undo remains open. [Exact evidence](NOTES-REFERENCE-PREVIEWS-2026-11-29.md).

November29 follow-up: fd4f1eb2/877bca6f fixes equivalent passage tag search/dedup and quoted Scripture block verification across BAR6/LJE1, retaining raw records and strict completeness.473tests/114suites and all3ownerbuilds/signatures PASS. Actual Mac+iPhone tag/block rendering and Mac CmdP/Cancel passed. Read-only block cards, independent block-header links and wider rich-editor matrix remain open. iPhone QA flags are Mac-only; dedicated E666 provides isolation. [Evidence and continuation](STUDY-ALIAS-FOLLOWUP-2026-11-29.md).

November29 scope update:69b04e22 combines Advanced Search Texts/Books/Chapter on both platforms. Actual-catalog sections/two-column books, native chapter identity, all search paths and local options/history included; prior unscoped viewport fingerprints retained.464tests/112suites and all3ownerbuilds/signatures PASS. Actual Mac chapter/prologue/cold/BackForward/CmdL and iPhone text/book/clear-chip verified; wider tag/history/invalid scope and iPhone chapter-grid matrix remains OPEN. [Precise evidence and limits](ADVANCED-SEARCH-SCOPE-2026-11-29.md). Earlier ready/missing labels below are historical, not instructions to duplicate this implementation.


November28 current: source204dcb2e contains tab-local navigation, MRU close, fresh Scripture reference destinations, panel-local lexicon history/wrapping/hover, Messages polish, unique two-column picker sections, simplified Compare, focused Notes printing and live Presenter follow. Full443tests/106suites PASS; cd958 all3builds/signatures PASS; final204d Mac/simulator/signed-device builds and strict signatures PASS, development identities/no cloud-group entitlements verified; signing configuration unchanged. Native UI blocked by cgWindowNotFound, so no new-source visual/interaction pass is claimed. Broad migration remains ACTIVE. Start with HANDOFF/CURRENT and OWNER-QUEUE-2026-11-28; older dated receipts below are historical.


Nov27 Codex resumed: reviewed/integrated Claude CC05–09 and audit fixes; final406 package tests/98 suites pass, exit0. Final app source6a54ccef (Mac-only overa6ea72ac mobile inputs): owner-folder Mac, signed iPhone and Simulator builds PASS, strict Mac/device signatures and Dev identities/no cloud/group entitlements verified. Measured Presenter idleCPU~100%→~4% after focused zoom equality; live keyboard/menu/zoomreopen controls pass. Runtime checked title-free bottom-right floating Presenter controls, icon-only launcher, regular search keycaps, desktop KJVA two-column books, Search history/cold options and Strong’s highlighting, safe note metadata/Trash draft preservation, and iPhone in-sheet Add Note without tab growth. Original watched row hashes and exact37Mac/47iPhone active IDs retained; only owned fixtures added to recoverable Trash. Last installed Simulator e589fbe0; no physical phone installation this round. Search received stable lazy rows, idle persistence and bounded snippet caching, but comparable hitch samples show no clear aggregate reduction: smoothness remains OPEN. Exact-head hosted CI not yet verified; see HANDOFF for publication. Broad migration, accessibility, per-window state, generic splits and native neural Read Aloud remain open. [Current evidence](INTEGRATION-REVIEW-2026-11-27.md). Earlier dated sections are historical.

> Initialized 2026-11-07 from verified Git, CI and test evidence. Every claim here was checked in the
> session that wrote it; re-verify against live Git before relying on it after a gap.

## 2026-11-23 Claude audit checkpoint

- The migration remains active. Draft PR #24 targets `native/m6-navigation`. Its three passing checks apply to the published baseline `50732392`. The audit changes are local and uncommitted.
- Local verified-source builds passed for Mac and iPhone Simulator. The verified-source package run passed 366 conformance tests and 4 core tests, all using Swift Testing. Logs are under `build/apple/qa-evidence/20261123/`: `mac-claude-audit-verified-build.log`, `ios-claude-audit-verified-build.log`, and `full-package-verified-tests.log`.
- Recent UI runs verified KJVA Books and its New Testament and Apocrypha navigation through the Sirach prologue, plus direct Study Trail and Messages access from the Mac sidebar and iPhone More without tab creation. Lexicon, Notes, PDF, and mutation and accessibility acceptance remain open. [Audit coverage and evidence](CLAUDE-AUDIT-2026-11-23.md)
- Compare history must still restore each visit’s viewport. Reader scroll, full Presenter behavior, Read Aloud, and the broader original-app parity queue remain active. [Current task queue](TASKS.md)

## Current review branch — 2026-11-12

- Isolated clone: `/Users/roywe/Documents/ChatGPT/Berean/repo`, branch `native/reader-notes`, based on #23 at `670f5b6`. See HANDOFF for latest checks and merge order.
- Implemented: full native Scripture bundles, iPhone continuous chapter reader, Notes search filters on both platforms, Mac and iPhone daily-note Calendar, and iPhone Tabs / Go / More with tab reuse.
- User priority: SHARED-UX-020, reduce accumulation and improve finding unnamed workspaces and tabs on both platforms. See TASKS.
- Supplied specification read from `/Users/roywe/Documents/ChatGPT/Berean/Berean Native Migration Master Specification.docx`.

## 2026-11-13 parity batch

- Draft PR #24 includes Mac workspace tab filtering, a larger Mac verse click area, Strong’s hover glosses and search match marking, shared Hermas edition settings, and sunrise-aware Today.
- Mac runtime verified title filtering and Shift-click range selection. See HANDOFF for the targeted iPhone and settings checks still open.

## 2026-11-14 tab management

- iPhone Tabs, Workspaces, and Archived Tabs expose search on entry. Verified a mixed Scripture reference in all three, including archive and restore with the full selection preserved. See HANDOFF for remaining large-list and cross-workspace checks.

## Initial snapshot
- Updated at: 2026-11-07 18:45 PST
- Master specification: `/Users/roywe/Downloads/Berean Native Migration Master Specification.docx`
  (51,616 bytes, 2026-11-05 14:19, sha256 prefix `be647ccd4c941d69`). Text copy committed as
  `docs/native-migration/MASTER-SPECIFICATION.md` (161 paragraphs, read in full).
- Canonical repo: `/Users/roywe/Berean` (main, clean except the untracked install copy of `docs/native-migration/`)
- `origin/main` at start: `ceaaa73` (CI `success`, 2026-11-05)
- Active worktree / branch: `/Users/roywe/Berean-native` / `native/m0-execution-records` (from `ceaaa73`)
- Legacy suite on this branch: `npx vitest run` → 390 files, 5,771 tests passed (2026-11-07)
- Native Mac boot: VERIFIED — `npm run native:build:mac`, app launched, window "Berean" rendered the core view
  (record hash `c33dc73245`, identical to TypeScript `hashFields` for the same fields)
- Native iPhone: builds and launches in the iOS Simulator (iPhone 17 Pro), shows the core view and a live reference parser
- Active milestone: M2 (pure core + read-only data) — PR #15 open; M1 slice merged (PR #14, `ce37379`)
- Last accepted gate: none formally accepted (G0 evidence below; G1 pending CI)

## Current task
- Task ID: M1-01 … M1-04 (first slice) + M0-02/M0-03 records
- What exists now (verified): `apple/Berean.xcodeproj` (BereanMac, BereanIOS), `Packages/BereanKit`
  (BereanCore, BereanSync), golden exporter `scripts/golden/`, drift guard `tests/unit/goldenCorpus.test.ts`,
  CI job `native` in `.github/workflows/ci.yml`
- Acceptance commands: `npm run native:check` (swift test + both builds + identity check), `npx vitest run`

## Recently verified changes
| Date | Task | Branch / SHA / PR | Evidence | Notes |
|---|---|---|---|---|
| 2026-11-07 | M0-02 cleanup | (no code) | worktrees/branches listed below; backup bundle verified (`SHA256SUMS` 17 OK) | Group A + B removed; agent branch kept (not merged) |
| 2026-11-07 | M1-01 | native/m0-execution-records | Mac + iOS Simulator builds; Mac launch screenshot | identities `com.berean.native.mac.dev` / `.ios.dev` |
| 2026-11-07 | M1-03/04 | native/m0-execution-records | `swift test`: 23 tests (19 conformance over 5 golden files) pass; mutation checks fail as expected | |

## G2 gate — ACCEPTED 2026-11-07 (Claude, engineering gate; evidence below)
- Representative Scripture read/search on both native targets: reader (KJVA, italics/red letter, Strong's, chapter navigation,
  reference jump, FTS search) on Mac (owner-tested 2026-11-07) and iOS Simulator.
- Cross-language data contracts: goldens for references, Strong's, verse text, word replacer, Bible/lexicon/cross-reference services —
  100% on macOS (SQLite 3.54.0) and iOS Simulator (SQLite 3.51.0); deterministic search order (ADR-0008).
- No mutable user-database writes anywhere in native code (BereanSQLite opens read-only only).
- Open follow-ups (do not block M3): iOS 18 physical-device SQLite check; deep links (M6).

## G0 evidence (M0)
- Worktrees now: `/Users/roywe/Berean` (main), `/Users/roywe/Berean-ai-bench` (`eval/ai-benchmark`, removal
  pending the docs PR that archives its REPORT.md), `/Users/roywe/Berean-native`.
- Local branches: `main`, `eval/ai-benchmark`, `feature/octarine-vault-integration` (kept — superseded, see
  DECISIONS F-02), `worktree-agent-a0acb949f0128b5e6` (kept — `git branch -d` refused: not merged),
  `native/m0-execution-records`. Stashes: 2 (kept, also exported as `refs/recovery/2026-11-07/stash-*`).
- Group B unique-change check before removal: chat-rename 54/54 and quick-open 1,076/1,076 added lines present
  in main; ai-upgrade 9,733/9,851 present, remainder are later intentional rewrites (spot-checked).
- Backups kept: `~/Berean-backups/{ai-integration-2026-11-04, cleanup-2026-11-07, old-icloud-backup-2026-09-29,
  old-icloud-backup-2026-09-29-final, stabilization-2026-11-05}`, `~/Berean-userdata-backup-2026-09-22`.
  `cleanup-2026-11-07/berean-refs.bundle` holds every branch, tag and recovery ref; restore from the bundle
  alone was proven before deletion.

## Ready next actions (ordered)
1. Merge PR #13 (REPORT.md archive) and the M1 PR once CI (`check` + `native`) is green; then remove `Berean-ai-bench` (normal
   `git worktree remove` after its untracked files are confirmed archived) and `git branch -d eval/ai-benchmark`.
2. M1-02 remainder: shared schemes, `swift format lint` gate, iOS Simulator launch smoke.
3. M1-03 remainder: golden fixtures for reference parsing (`parseRef`), Strong's ids, tagged tokens, merge/conflicts.
4. M2-01: port `src/lib/parseRef.ts` + `src/lib/research/strongsId.ts` to `BereanReference` against goldens.

## Blockers / owner decisions (batched — none block the next actions)
| ID | Owner needed? | Blocks | Question | Safe work remaining |
|---|---|---|---|---|
| C-2 | Yes | release floor | Trial floor macOS 15 / iOS 18 in use (ADR-0003) — confirm or change | all M1–M4 |
| F-02 | Yes | deleting `feature/octarine-vault-integration` | Branch is superseded; keep its hidden `.berean/` sidecar idea or the shipped vault-root sidecars? | everything |
| ADR-0002 | Yes (at M4) | M4-03/M4-05 | Native Dev apps join `iCloud.com.berean.app.dev` for interop tests? | M1–M3 |
| C-1, C-3…C-17 | Yes | later milestones | See DECISIONS.md | M1–M4 |

## Safety status
- Production database accessed/written during migration development: NO
- Production sync journal accessed/written: NO
- Bundle ID / team / entitlements of production apps changed: NO (native apps use new `com.berean.native.*` dev ids,
  sandboxed, no iCloud, no App Group)
- App Store / notarization / TestFlight submission: NO
- Backups verified: YES (see G0 evidence)

## Rollback / known test exceptions
- Native work is additive (`apple/`, `Packages/`, `scripts/golden`, `scripts/native`); reverting the PR removes it.
- No known test exceptions.

## 2026-11-08 snapshot
- Native Mac:
  - sidebar, sessions and workspaces redesigned against the existing app (ADR-0010);
  - Scripture toolbar parity (history + passage picker);
  - notes export/import working;
  - verse tags working.
- Native iPhone: tab sheet, Sessions and saved workspaces (real-tap verified).
- Open PRs: #22, then #23 (see HANDOFF for merge order).

## 2026-11-17 Notes editor typography

- Both native editors render a grid for complete Markdown tables and use the Notes body font in cells. Format now includes Inline Code. Dev builds, Mac visual and editing QA, and iPhone Simulator insertion and undo/redo passed. See HANDOFF for legacy separator recovery and wide-table checks.

## 2026-11-17 current-location verification

- Both Dev targets build after search replacement and history corrections. Mac scratch QA verified Command-L replacing a filtered Search tab, Back restoring filters, Forward restoring the broad search, and pinned Compare passage replacement with Back. See the latest HANDOFF entry for exact cases and outstanding UI checks.

## 2026-11-17 Notes browse parity

- Notes offers adaptive Gallery and List on Mac and iPhone. Runtime QA covered Mac selection/search/Back and simulator card opening/return. Both apps restored Gallery and All Notes across relaunch after the local-folder persistence fix. Both Dev builds and 148 Swift tests passed. Remaining Notes checks are in the latest HANDOFF entry.

## 2026-11-17 Notes section and history verification

- Both native builds include collapsible Notes sections, selection feedback for hidden cards and the corrected gallery return anchor. Mac runtime verified repeated Back/Forward at the gallery end and persisted disclosure by grouping. Simulator verified heading taps and hidden selection counts. The latest HANDOFF lists remaining touch, custom-folder and accessibility checks.

## 2026-11-17 Notes surface and cursor checkpoint

- Mac Notes folder groups use native glass, and both platforms have larger leading-aligned row targets. Mac and simulator verified opening from blank row space. Shared cursor handling has direct Debug samples for disclosure/toolbar movement and disabled Back. See HANDOFF for remaining coverage.
- Owner requires original-quality Read Aloud voices. M05 remains open with the Kokoro/Berean Voices path.

## 2026-11-17 home return checkpoint

- Both native builds pass after the floating-action cursor hit correction and Notes editor return labels. Mac Notes home retained its lower recent-note viewport across repeated history and tab switches in runtime QA. The home viewport implementation is Mac-only. See HANDOFF for current simulator version and remaining coverage.

## 2026-11-17 iPhone home and native switch checkpoint

Both native builds pass. Mac switch movement retained the hand in live QA. iPhone recent-note return restored the lower Notes home with final-row dock clearance. Stationary enabled-state refresh is implemented but unverified; ordinary touch-scroll saving, missing-recent fallback and inactive-window hover remain open. Notes title autocomplete is the next ready editor parity gap.

## 2026-11-17 cross-type Cmd+L checkpoint

Explicit location replacement now retains the current ID/pin/order across types. Live mixed-type Back/Forward, pinned Compare, existing destinations, New Tab override and normal Cmd+K reuse passed; peer records stayed unchanged. Native builds pass and the current working-tree shared suite passed 154 tests. Empty sidebar arrow is verified. See HANDOFF for remaining routing/scroll checks and the pending editor completion checkpoint.

## 2026-11-17 native note completion checkpoint

Both apps build with note-title suggestions after [[. Mac keyboard/pointer insertion and iPhone touch insertion are runtime verified; exact Markdown storage was read-only checked. iPhone Undo/Redo boundaries passed. Mac completion may coalesce with immediately following typing; see HANDOFF. Five focused completion tests pass after the earlier full 154-test suite. N06 remains partial for book/Scripture autocomplete and broader interaction QA.

## 2026-11-17 search context and CI checkpoint

Notes/Lexicon query replacement and history refinements are implemented and live checked on Mac. Simulator verified Lexicon query/language after relaunch. Mac completion Undo/Redo separation now passes. Both apps build; optimized simulator conformance passed all 156 tests in 46 suites. The five-case legacy test implicated in CI also passes after a test-only clock fix. Remote CI remains pending a push/rerun; numeric full-title palette note lookup remains under investigation.

## 2026-11-17 Lexicon result navigation checkpoint

Both Debug app builds and 19 focused Workspace tests pass. Simulator verified deep results restoration via Search and relaunch, plus rapid Return and Clear recovery. Mac runtime, broader history coverage, the full updated simulator suite, and remote native CI remain open. See [HANDOFF](HANDOFF.md) for exact reproduction and current Git state.

### 2026-11-17 — Notes completion preview

Selected-note passage/excerpt preview is implemented on both platforms. iPhone Simulator insertion/Undo and five-row bounds passed; both Debug builds pass. Keep the goal active and continue deeper navigation, original block suggestions, remaining parity and accessibility QA from HANDOFF.

Full shared Swift Release suite now passes157 tests/46 suites; see /tmp/berean-current-shared-release-tests.log. This is a host SwiftPM run, not an updated iOS platform-SQLite run.

Final host Swift Release regression including snapshot fallback passes159 tests/47 suites. Both final app builds pass. Remote CI and optimized platform-SQLite rerun remain pending.

### 2026-11-17 — Note reference and Strong’s block suggestions

Native editors offer previews and literal block insertion for plain Scripture references and Strong’s IDs. Both Debug builds and full host SwiftPM Release (166 tests, 48 suites) pass. Simulator hardware-keyboard verification covered insertion, Undo, LXX, invalid input, formatting guards and dismissal. Mac runtime and iPhone software keyboard checks remain open. See [HANDOFF](HANDOFF.md).

## 2026-11-18 Notes and native controls

Verified iPhone contextual Scripture/daily creation, centered empty folder, nested collapsed-by-default folders and large Notes title. Mac verified unpin/repin, grouped navigation without overflow at tested width and passive-space arrow versus active-row hand after concrete window-bound cursor filtering. Both apps build;173shared Release tests pass. Original-quality Read Aloud, Compare and native character-selection fixes remain active.

### 2026-11-18 — Compare validity and selection rendering
Compare now offers only editions with real mapped chapters and provides repair controls for unavailable saved columns. Mac QA verified repair to an independent LXX chapter, close-last exit and Back/Forward restoration. Mac verse numbers sit beside text with repeated per-verse ellipses removed. Shared reader background drawing is text-only across wrapped lines; Mac native selection and saved partial highlight checked live, plus offscreen AppKit regression. Both platforms build;175 shared Release tests pass. Final tiny all-unavailable removal guard rebuild pending. iPhone selection handles/Compare, physical-device behavior, gesture tuning, tab-switch performance and original-quality Kokoro remain open.

Final Compare removal-guard rebuild passed on both Mac and iOS (/tmp/berean-compare-reader-final-{mac,ios}.log), superseding its pending note above.

### 2026-11-18 — Notes follow-up
Daily-folder month grid/marked days and direct Mac Checklist/Table actions implemented. Mac new-day creation/reuse and iPhone marked-date reuse checked; counts stable. Mac formatting Undo now preserves immediately preceding typing; Undo/Redo and later typing separation checked. Explicit iPhone large heading fixes blank reserved navigation title area. Both native targets build (final logs in HANDOFF). Kokoro synthesis, chapter gestures and measured tab switching still open.

### 2026-11-18 — Chapter pull guard
Fresh-edge intent and release hysteresis implemented for both native readers, deterministic shared-code regressions and both builds pass. iPhone Mark13→12 end and12→13 start checked. Activation from a later Mark13end viewport was not established; settled edge/dock-inset sensitivity, intermediate feedback, real trackpad and physical phone remain open.

### 2026-11-18 — Read Aloud foundation
Shared Kokoro latency/alignment planner now matches48 original TypeScript oracle cases.177sharedRelease tests/51suites pass; TypeScript/scopedlint/drift guard and both native builds pass. This is preparation for M05: no native synthesis/voice loading/playback is delivered, Apple voices excluded. See HANDOFF for next pipeline/engine tasks.

### 2026-11-18 — Spoken preparation parity
Native spoken-only preparation/word alignment implemented and checked against282number/518token/36verse oracle cases. Original plain fallback corrected to return prepared speech with matching spaces/offsets.179sharedRelease tests,104originalTTS tests, both native builds, speech drift/typecheck/explicit scopedlint pass. M05 synthesis/playback stillunfinished; existing legacy iPhone native ONNX bridge located for reuse.

### 2026-11-18 — Reader follow-up
Late Mac Strong’s tooltips update in-place rather than replacing the chapter. Actual-helper regression passes (no character edits, correct repeated/fallback metadata), as do background/gesture checks and both app builds. iPhone pulls also evaluate direct travel/final release; successful211pttop pull traced, repeated zero-input simulator bottom drags remain inconclusive. Detailed Scripture viewport persistence is missing across relaunch (memory-only), now prioritized in TASKS. Native phonemizer probe builds but lacks compiled phoneme data; no new app dependency or playback claim.

### 2026-11-18 — Reading position survives relaunch
Native Scripture now persists bounded validated local per-edition viewport checkpoints. Mac QA and iPhone27 simulator both restored a deep viewport after process relaunch; Mac tab switch also checked.182 shared tests,17 original persistence tests, oracle/lint/typecheck and both builds pass. CI at747aafe0 success for both jobs; newer checkpoint commit requires its own CI. Other tab types, full history/flip matrix and physical-device timing remain open. See latest HANDOFF.


ReadAloud native research18Nov: official eSpeak resource compilation resolved; US/British raw IPA32case comparison passes Mac and iPhone simulator probe. No app dependency or audible engine shipped. iPhone final UI showed one grouped outline for Mark12:37–39; an earlier inconsistent number-tap sequence remains to reproduce.

18Nov note discovery: Mac floating search and iPhone Go now show current-query note matches despite stale cache. Actual rapid replacement and opening passed both platforms; both final builds pass. FTS/helper/schema unchanged. See HANDOFF for QA signing/container distinction and remaining matrices.


18Nov Notes polish: shared editor title wraps (1…5lines), verified full iPhone title and both-platform Return-to-body. Both builds pass. Daily identity and stored title format preserved.


18Nov speech checkpoint:184sharedtests pass, both apps build; native full Kokoro English preprocessing/phonemizer104comparisons per platform pass on Mac/iPhone simulator with original data+trace API. No native playback shipped. New owner priority is smooth Scripture scrolling, no chapter loading flash, and short-chapter pull gestures.

### 2026-11-18 — Reader gesture checkpoint
iPhone short-page pulls now use passive raw touch travel; deliberate chapter turns have explicit start/end arrival. Mac scroll checkpoints reuse one idle timer; short pages allow elasticity. Both builds and intent checks pass; simulator boundary cycle and Mac checkpoint/relaunch verified. Loading flash and physical gesture feel remain open. See HANDOFF latest checkpoint for evidence and continuation.

### 2026-11-18 — Prepared chapter-turn checkpoint
Added16chapter read-only preparation cache, shared in-flight loads, actual-neighbor prefetch, outgoing viewport capture and atomic destination rows/annotations/selection for explicit turns. Both native builds pass; Mac history/selection and iPhone short-page cycle checked. Removed iPhone empty system glass circle when chrome tucks. Other navigation paths can still show loading; global frame pacing remains open. See latest HANDOFF for scope, exact evidence and queued CI status.

### 2026-11-18 — Direct warm Scripture presentation
Cached chapters and revision-scoped annotations now render directly for warm navigation; location-scoped selection/scroll targets prevent stale state. Native view reuse captures outgoing viewport;16entry cache protects visible chapter and coalesced waiters publish before returning. Both final native builds pass; Mac34step boundary/history test, local selection/highlight refresh, phone mapped Psalm return and tab restoration checked. Cold misses/frame pacing remain open. Prior-head CI cancelled before runner assignment due hosted macOS capacity; see HANDOFF for exact evidence and next work.

### 2026-11-18 — Working tabs first on iPhone
Tab overview now opens expanded and shows current tabs before creation/cleanup/archive controls and recent duplicates. Existing actions and optional compact detent remain. Simulator existing119→G5463→119 navigation preserves viewport; nine tabs unchanged. Final iOS build passes. See HANDOFF for exact evidence, remaining large-workspace/accessibility checks and hosted CI capacity cancellation.

### 2026-11-18 — Passage preview prepares the reader
Shared previews now reuse a bounded prepared chapter with separately retained raw rows, warming both Mac palette/CmdL and iPhoneGo destinations without changing excerpts or navigation semantics. Both builds and raw LXXPsalm 3 heading→bodyverse2 UI checks pass; current-tab reuse leaves13MacQA/9phone tabs unchanged. Fast submit before preview is ready can still be cold. See HANDOFF for oracle/evidence and remaining selection/performance work.


### 2026-11-18 — Reader selection gesture checkpoint
iPhone rapid cross-verse body taps now arbitrate against native word double-tap; numbers remain controls. Native intentional word selection clears whole-verse mode while retaining handles/menu. Both apps build; final iOS marker refinement also builds and runtime rapid2–4/body,2+3/number,single-toggle,Strong's and normal scrolling pass on isolated simulator. Hardware/VoiceOver/full timing matrix remain open. See latest HANDOFF; no migration-completion claim.


### 2026-11-18 — Reader release and sidebar restoration
Both apps build after independent annotation revision reuse. Final-source simulator short-page backward/forward pulls now arrive at the correct edge after UIKit releases tracking; Mac sidebar navigation restored to its original sidebar placement and history/selection cycle checked. Pin resting at the far right verified; physical hover animation remains open. See latest HANDOFF for exact logs, synthetic cleanup and runner-capacity CI failures.

### 2026-11-18 checkpoint
Published68f70642 CI passed native+legacy. Current uncommitted reader/menu/pull/LXXbadge/Brenton body-first numbering changes are undergoing final builds/tests; see HANDOFF latest override and /tmp/berean-body-first-psalms-* logs. Earlier separately numbered title UI is superseded by user's explicit request. Generic all-tab splitting and native cursor-policy replacement remain audit/design only. No merges or production data changes.

Latest verification: full Swift suite192tests/55suites PASS; focused Psalm suite8 PASS; slow-pull harness PASS. Both final ancillary-label builds PASS (/tmp/berean-psalm-label-consistency-{mac,ios}.log). Mac/simulator reader UI checks described in HANDOFF. Scope is body-first Brenton presentation with unchanged storage IDs, plus LXXbadge/native-menu/pull refinements; generic splits/cursor replacement and notes-generated reference-link semantics audit remain open.


## 2026-11-18 — location input, native cursor ownership and iPhone verse taps

- Mac ⌘L now owns keyboard focus before its field mounts, preserves early keys/paste, selects the current destination once, and replaces the current tab across Scripture, Search, Lexicon and Notes. QA verified the original tab identity, 13-tab count and unchanged note content/update time. Explicit Shift-Return creates a tab; closing it currently selects its neighbor, not necessarily its origin.
- Removed global cursor swizzles/private toolbar hooks and forced hands. Native controls, text, links and dividers own their cursors. Source audit and builds passed; physical pointer-motion/flicker coverage remains open.
- iPhone body taps use a passive touch observer: rapid verse1/2/5 accumulation, targeted deselection, native word double-tap, 400ms taps, 900ms long-press, scroll cancellation, chapter pull and inline Strong’s were exercised in the Simulator. The new pure reader-taps harness joins CI. Physical iPhone/VoiceOver and handle dragging remain unverified.
- Added a 44pt accessible Close Study Panel control; final fresh-launch Simulator check dismissed the G2962 inspector. Restored Psalm 3 LXX, Strong’s OFF, no verse selection, 9 tabs. Both final local builds PASS: `/tmp/berean-study-close-final-mac.log` and `/tmp/berean-study-close-final-ios.log`.
- Online rendering verified again: [Brenton Psalm 3](https://biblehub.com/sep/psalms/3.htm) combines the title and first body line as verse1. [Brenton Psalm51 / LXX50](https://biblehub.com/sep/psalms/51.htm) does the same for its longer title. Preserve Septuagint chapter numbering and raw stored IDs; display/copy/accessibility numbering follows the reader. Do not reinterpret persisted links or rewrite production data.
- Next: per-edition Compare selection and whole-block dragging; generic all-tab split previews; physical cursor motion and Mac scroll/pull feel; note reference formatting/preferences; M05 Kokoro playback. These remain unfinished. Owner-only merge order #22 → #23 → draft #24 remains unchanged.


## 2026-11-18 — corpus-wide Brenton rendering and combined verse compatibility

The actual 151-Psalm corpus check found that stored LXX 115:4 contains both the cup and vows sentences, with no stored verse 5. The reader now labels that record 4–5, preserves all its words/annotation identity, resolves human-entered verse 5 to stored4, and maps KJV 116:14 to that existing record in Compare/flip. Verse6 and following keep their numbers. Labels, selected references, chapter export, partial copy and accessibility use the range. Raw persisted links, tag spans and note/highlight keys are not rewritten.

Online witnesses: [Bible Hub Psalm 3](https://biblehub.com/sep/psalms/3.htm) and [MT51/LXX50](https://biblehub.com/sep/psalms/51.htm) combine superscription and first body as verse1. [eBible Brenton115](https://ebible.org/eng-Brenton/PSA115.htm) calls the second sentence4a; [Bible Hub MT116](https://biblehub.com/sep/psalms/116.htm) separates the two sentences at13–14. Reader 4–5 is the numeric presentation of that combined record, consistent with the chosen body-first convention, rather than a claim that every online edition uses identical labels. Keep actual LXX chapter numbering; do not substitute a site's MT chapter headings.

Verification: all 195 shared tests/57 suites PASS in139.323 s from a temporary native-build source snapshot; all 120 package source/test/fixture SHA256 values were checked against the repository with zero mismatches. Log `/tmp/berean-online-brenton-final-suite.log`; manifest `/tmp/berean-online-psalter-source/source-sha256.json`. Initial corpus test correctly failed on115's gap and motivated the range fix. Direct checkout test attempts were interrupted only after diagnosing cloud-backed Git/build database waits; no caches or usage were reset.

First range builds BOTH PASS: `/tmp/berean-brenton-range-final-{mac,ios}.log`. Fresh iPhone PID32126 verified Go 115:5→115:4–5, readable gutter label, both sentences selected, verse 6 unchanged and9 tabs. Selecting6 then exposed separate outlines at the missing stored5. Final source fixes drawing/reveal grouping by actual row order while still breaking at unselected rows or real rows without layout; persistence stays unchanged. Reader tap + adjacency harness PASS with immutable inputs `/tmp/berean-final-range-selection-checks` (explicit temporary module-cache path after a sandbox cache-write failure). Final grouping builds and Mac/iPhone UI checks subsequently PASS; see verified publication checkpoint below. Reference labels also coalesce adjacent displayed ranges without changing saved raw groups.

The single4–6 outline, copy/reference labels and fixture restoration are now verified on both apps. Publish only the tested source and its checkpoint. Audit combined-record cross-reference aggregation and newly generated Markdown/link display vs raw IDs; original legacy links must keep their meaning. Generic all-tab split previews, per-edition Compare selection/whole-block drag, physical pointer/flicker, Mac scroll/pull feel and M05 playback remain open.


### Verified publication checkpoint — source `8492a161`

Both final grouping builds PASS (`/tmp/berean-brenton-group-final-mac.log`, `/tmp/berean-brenton-group-final-ios.log`). iPhone fresh PID33697 showed one outline around 4–5 + 6, correct targeted deselect/reselect and native Copy→Paste containing `Psalms 115:4-6 LXX`, range label4–5 and verse 6, without extra text/rows. Restored Psalm 3 LXX, no selection, Strong’s OFF, inspector closed,9 tabs. Mac fresh QA launch verified ⌘L115:5→115:4–5, Shift-click 6→one4–6 outline, Copy Reference→immediate ⌘L paste exactly `Psalms 115:4-6 LXX`, then restored Psalm 50:1 LXX (raw 3),13 tabs. Readonly DB confirms original tabID0456641d-da15-49d2-8620-cdf2b9d1f0bd/typeBible retained and GalleryQA07 content SHA256 AND updated_at unchanged.

Full 195 shared tests/57 suites passed; after adding corpus-version coherence assertions, the 3 focused tests passed again (`/tmp/berean-brenton-corpus-coherence-final.log`). All120 package snapshot hashes matched repo. Tap + visual-adjacency harness passed. No application code changed after final builds/UI checks. Physical iPhone/VoiceOver, physical cursor-motion/flicker, full Mac scrolling performance and combined-record cross-reference aggregation remain open.

Commits: faf8589d location focus/input;3c38eb5c native cursor ownership;819f9954 iPhone body taps/CI;59bbd436 accessible inspector close;8492a161 combined Brenton records/visual adjacency. The next docs commit records this checkpoint. Publish the complete checkpoint to **github**/native/reader-notes, existing draft24; compare remote head with local HEAD and read CI for that exact PR head. Prior74aeb6c5/CI44391471644 is historical evidence only. PR22/23/24 were rechecked OPEN,24draft/base native/m6-navigation; owner-only merge order unchanged. Do not merge or inherit old green checks.


## 2026-11-19 — Psalm openings and quiet edition metadata

Source739c5e41 implements one numbered superscription/body group in both native readers and short LXX/KJV metadata with on-demand native explanations. Both final app builds pass; actual Mac and Simulator title/group selection verified. All197 shared tests pass (4+193 in separate native test bundles);13 focused tests pass after the final Joel metadata addition. See HANDOFF for exact logs, distinct QA fixture paths, restored state and verification limits. Online witnesses/editorial conventions are recorded in ONLINE-BRENTON.md. No merge or production writes. Native cross-reference source numbering is the next confirmed correctness issue; Compare selection/dragging and the broader migration remain unfinished.


## 2026-11-19 — native references, toolbar responsiveness and Strong’s continuity

- 42d34bbe: additive native cross-reference APIs map verified stored LXX rows to canonical sources; correct chapter grouping and combined-record aggregation. Legacy service entry points/goldens remain intact. Classic/TSKe selected and chapter UI checked on both apps; structural unverified alignments remain open.
- fce2b88e: native navigation ControlGroup replaces fixed-size HStack; measured Mac toolbar CPU loop resolved while retaining sidebar titlebar placement. Baseline99.5% CPU/AX20–40s → idle0–3.3%/AX0.1–0.4s. This supersedes prior automation-latency diagnosis; broader physical interaction checks remain.
- 3bbecdea: native readers retain the visible body line when Strong’s toggles, preferring a visible selected verse and excluding inline metadata from anchor offsets. Mac selected/unselected and iPhone mid-chapter on/off verified; physical phone and full edge/width matrix pending.
- Validation: full202 shared tests; final6 focused cross-reference checks include all151 Psalms source bounds. Fresh reader intent/reflow harness passes Unicode/metadata mapping and prior tap/adjacency checks. Both final native builds pass. See current HANDOFF for exact logs, QA restoration and remaining tasks; source corpus/production/sync/identities unchanged.


## 2026-11-19 — Compare selection and floating actions (d6f7cced)

Each edition now owns its selectable verse numbers and action target. Additive taps/Mac Shift use actual stored row order; selection itself does not change the anchor passage or history. Adjacent visible selected rows share one faint/dashed outline; stacked interleaved editions remain outside each other’s outlines. Reduced Motion pauses animation. The adaptive glass action bar reuses reader control styling and supports copy/highlight/tag/note/reference/reader/share/clear operations. iPhone dock safe-area clearance was verified after an initial hidden-bar failure. Mac Command-C was verified after fixing a focus-routing failure. Clearing and exiting Compare does not restore an old selection. Shared title rendering uses the Scripture font and folds source title newlines.

Both local Dev builds and the expanded native reader harness pass. Mac LXX50/KJV51 copy and action destinations, Mac Shift group/Escape, and iPhone stacked selection/copy feedback/reader transfer/final dock gap/clear-exit passed. See HANDOFF for exact logs and QA restoration. No note contents/timestamps changed;4 Mac/9 iPhone tabs preserved. Prior baselinecce95bf0 CI44493859591 is green, including203 shared tests; this is not evidence for the new source’s pending CI.

Remaining before full Compare parity: view-state retention across tabs/relaunch, independent/pinned/cross-chapter/duplicate/4-column/width/accessibility matrix, actual mutation-and-undo action checks, native word-copy precedence, body-tap selection, selected-line reveal, and whole-block drag previews/grab-anywhere. Generic arbitrary-tab splitting and Kokoro playback remain separate open work.


## 2026-11-19 — Compare tab return and explicit location intent (3090db5c)

A bounded local snapshot per open tab now restores the selected Compare column/edition/chapter, selected stored rows, focus and original Shift anchor across tab switches. Close/explicit Compare arrival clear the cache. It is observation-ignored memory, with no new persisted/synced fields; restart retention remains open. Incoming explicit references override old local selection, including same-chapter and repeated identical commands. A fresh jump revision also restores the requested scroll position. Ordinary Go deduplication still uses the original one-argument isShown match, which excludes Compare.

Final Mac/iOS builds pass (`/tmp/berean-compare-intent-complete-{mac,ios}.log`), and expanded native harness passes retained-anchor and unavailable-row cases. Mac UI verified LXXGenesis12 → Notes → return retaining selection; new/repeated Go to KJVGenesis11 replaces it, and repeat Go moves from near-end offset back to verse11. iPhone verified KJVPsalm3v1 → existing G5463 → return retaining that edition/selection.4 Mac/9 iPhone tabs preserved; original QA passages restored and all7 Mac QA note contents/timestamps unchanged. Earlier repeated-command failure and intermediate method-reference compile errors were corrected, not counted as passes. Full independent/pinned/history/restart/4-column/accessibility coverage, native word-copy precedence and whole-block dragging remain open.


## 2026-11-19 — Compare passage lift and selection-preserving reorder (7d365304)

Mac Compare now offers native dragging from headers and verse-cell whitespace, plus the independent-pane surface. The source fades while lifted; valid destinations receive a subtle wash. The native rounded glass preview contains a readable passage excerpt beginning at the recorded reading anchor (up to18 rows), with edition/font/Strong’s/highlights. It is a reconstructed excerpt, not a pixel-identical full-column snapshot. Native drag-session lifecycle clears the source on completion/cancellation; payload validation remains scoped to this view and current column destinations. Reordering remaps the selected column’s local snapshot and scroll caches to the new index. Removing the selected column clears that snapshot; opening the selected surviving column transfers its selection to Reader. No new persisted fields/schema/sync behavior.

Verified on the final Mac implementation: aligned Genesis1 KJVA/LXX reordered in both directions, selected KJV1 remained with KJV, mid-chapter scroll bar stayed exactly0.3813155386081983 after reorder, and Escape cancellation restored full source opacity without moving columns. Native double-click/Command-C → Go paste returned a word (`And`) rather than the whole selected verse. Earlier native text-range drag/copy also worked, but that range check preceded the final Transferable lifecycle change and should be repeated. Mac build `/tmp/berean-compare-column-lift-lifecycle-mac.log` PASS; iOS active source build `/tmp/berean-compare-column-lift-final-ios.log` PASS (later lifecycle edits are Mac-only). Final QA: original Untitled note selected; readerGenesis1:1KJVA selected1/Strong’sOFF/CompareOFF;4 tabs; all7 note content SHA256 and updated_at values unchanged. Default column order restored. Pin/follow test metadata was restored; the explicit default column records remain stored after the successful reorder, using existing legacy format.

Important verification correction: CUA drag() returned while the native drag session was still active. A final click at the destination completed the actual drop; Escape cancelled it. The earlier apparently stuck drag is not a confirmed app failure. App screenshots showed source fade and target wash but omitted the system-owned floating drag image, so preview pixels/physical drag feel remain unverified. Attempts in pinned independent layout did not demonstrate a successful drop and once opened the passage picker; no independent drag pass is claimed. Full pinned/independent/4-column/duplicate/narrow/VoiceOver/hardware matrix and remaining selected-column removal/action mutation-and-undo checks remain open. Generic arbitrary-tab split previews are still only planned in TAB-SPLIT-DESIGN.md.

Published ec27ff5f CI44500763894 completed SUCCESS for both jobs: legacy checks/build/launch and native conformance/reader harness/iOS simulator build; hosted Mac build skipped for absentSDK27, localSDK27.2 passed. This green result predates7d365304 and must not be inherited for its new CI. Owner-only #22→#23→draft#24 merge guard unchanged. Strong’s visible-word continuity from3bbecdea remains implemented and runtime-checked on Mac and Simulator; physical edge/width/long-verse matrix remains open.


## 2026-11-19 — Compare Strong’s reflow continuity (f0b8752e)

Compare’s aligned/stacked shared scroll previously retained a pixel offset through Strong’s reflow. Native Compare now captures the visible verse before reflow and restores that row after layout; aligned view prefers the selected focus only when it was visible, otherwise the first visible row. The chapter-start guard avoids replacing the shared view’s top position. Independent panes each retain their visible verse, while stacked independent passages use the first visible column/verse target. This is verse-level continuity; the main native reader separately retains a more precise body-word/line anchor. No persisted/synced fields were added. Deferred restoration checks Compare mode, current tab/passage, current Strong’s state and the captured explicit-jump revision so a newer location command wins.

Mac QA: aligned Genesis1 KJVA/LXX scrolled to verse8 (scrollbar0.3813155386081983), Strong’sON retained verse8 as the first visible row instead of following the previous pixel offset. Selecting visibleKJV11 then Strong’sOFF made verse11 first visible with selection retained (the earlier selectedKJV1 also remained in the nonconsecutive selection, as expected). These runtime checks used `/tmp/berean-compare-strongs-continuity-mac.log` build; subsequent navigation guards compile in final `/tmp/berean-compare-strongs-guarded-{mac,ios}.log`, both PASS. Final guarded race behavior, independent/stacked/native iPhone runtime, long rows/rapid toggles/narrow widths/hardware remain unverified. Current Mac process is the pre-guard runtime; the on-disk Dev bundle is the final guarded build for the next launch.

Pinned-drag investigation: removing nested drag modifiers compiled but did not demonstrate a successful pinned drop through CUA. The experiment was fully reverted; no drag-handler simplification is retained or claimed as a fix. Pinned native drag remains open. Published7d365304 passage-preview/reorder behavior remains intact. CUA tests restored KJVGenesis1:1 selected1/CompareOFF/Strong’sOFF and original Untitled note active. All7 QA content hashes and timestamps unchanged;4 tabs retained. iPhone runtime unchanged (9tabs), physical phone and production untouched. CUA completion summary emitted. CI44504274656 for previous published614e26d0 was in_progress when checked; recheck it and the new pushed-head run, do not inherit earlier green results. Owner-only #22→#23→draft#24 guard unchanged; goal active.


## 2026-11-19 — Source-preserving table formatting and compact note actions

**347cf74a** adds BereanNotes.NoteInlineFormat and routes the existing shared noteFormatEdit adapter through it, so Mac shortcuts and iPhone inline commands use the same edit. Confirmed table rows are formatted within selected cell text; pipes, alignment rules, padding, escaped pipes and line endings stay outside the mark. Mixed cells become uniformly formatted and the selected source region survives for a second toggle; one edit supports native undo. Whole-row, cross-cell, multiple-table and prose/table selections are supported, and separator-only/empty-cell structural selections do not create malformed rows. Existing code, links, images and other marks keep their own source/rendering while surrounding plain segments are formatted. This preserves those constructs; it does not implement arbitrary nested marks inside them. Negative/out-of-bounds ranges are rejected. Normal prose typing/wrapping keeps its existing path. No note migration, automatic repair, database/schema/sync changes.

Nine focused Swift tests PASS `/tmp/berean-table-format-tests.log`; full actual-repo package suite PASS **212 tests** (4 core plus208 conformance/60 suites), `/tmp/berean-note-table-full-suite.log`, conformance128.785s. Initial manifest build could not write the default module cache; explicit temporary cache paths plus --disable-sandbox allowed the real source to compile. A stronger readable-text invariant then exposed literal underline tags around code; protected inline runs fixed this and the final9 tests pass. Cases cover exact table round trips, mixed marks, partial cells, CRLF/multiple tables, Unicode/RTL, escaped pipes/code, link destinations and invalid selections. No golden JSON changed. Both native builds PASS `/tmp/berean-note-table-format-{mac,ios}.log`.

Mac --qa-library UI: created synthetic note5d336e95-9848-49a6-b96b-d9e3e015676d, pasted Topic/Verse table, selected all and Command-B. Read-only DB confirmed exact per-cell bold Markdown with the alignment rule untouched; screenshot retained a grid, not exposed delimiters. Undo restored the exact original table, Redo restored bold, a second whole-selection Command-B removed it. Synthetic note moved to recoverable Trash through UI. Original note d29d2127-6b3c-46ad-ab56-deabf74061ab restored in original note tab ba9073bf-c44d-40c4-bee5-de08d805dddd; all7 original hashes/updated_at unchanged, workspace still4 tabs. QA settings explicitly contain notesFontFamily=mono, explaining the monospaced QA screenshot; default remains System and no preference was overwritten. AX text includes Markdown generated from attributed font runs, so do not infer the saved source solely from its added asterisks.

**04079bdf** reduces the fixed iPhone long-press preview from360 to240points and groups Share/Print/Export into one Share submenu (same grouped actions on Mac). Previous simulator context menu clipped Move to Trash below the screen; rebuilt iPhone screenshot shows the complete primary menu including Trash, and Trash was successfully invoked. Final both-platform builds PASS `/tmp/berean-note-menu-compact-{mac,ios}.log`. Long titles/Dynamic Type/landscape/physical devices and Mac context-menu interaction remain open; the preview still has a fixed cap, not content-derived sizing.

Simulator D0CC2F4C-AC47-4648-AC5C-0DC128CFCE7D dev build PID26804. Native Topic/Verse table grid rendered after clipboard transfer, but hardware-keyboard Select All/type/paste through Device Hub changed text unexpectedly; **iPhone formatting/undo is not passed**. No app root cause was established. CUA connection expired during a TextEdit discovery call; reconnected via getState, no usage reset. Known fixture was copied through an unsaved TextEdit document, then saved only to `/private/tmp/berean-table-clipboard-qa.rtf`; no user document changed. Device Hub Edit→Send Clipboard helped transfer the fixture; capture-keyboard and asynchronous remote UI remain unreliable. A multiline Mac Go staging attempt executed a temporary Search tab; that tab was closed immediately and original4-tab state restored. Always obtain a separate settled screenshot for remote sheets: first animation frames had different card positions; dismiss note editing before tapping the dock. Do not label those input failures as confirmed app regressions.

Synthetic simulator note0df6fe56-4c60-4f8a-82b2-2b1fd32ee0cc is in recoverable Trash. All17 original note hashes/updated_at unchanged; active notes17; all47 original active tab identities retained, current Study workspace9tabs. Restored Psalm3LXX unselected/Strong’sOFF/inspectorclosed, Capture KeyboardOFF. Baselines `/tmp/berean-table-format-ios-{note,tab}-baseline.json`. Reinstall changes the simulator data-container UUID: latest962896DE-DD49-4222-BFC8-01BD2867BE7F (rediscover with simctl get_app_container next time). Final Mac baseline7 unchanged/active7, synthetic test only in Trash. All CUA parts complete/summaries emitted. Other Dev process/production/physical phone untouched.

Published e55cd3c4 CI44505678015 completed SUCCESS while this work ran;614e26d0 run44504274656 was cancelled by workflow concurrency, not a failing test. New source needs its own pushed-head checks. Draft24 remains owner-merge-only, #22→#23→#24, no retarget/merge. Remaining Notes work: reliable iPhone full-table formatting/undo, colored multi-cell highlight behavior (separate old adapter), nested/mixed rich marks, responsive/multiline tables, font/accessibility/toolbar polish. Compare pinned dragging and guarded Strong’s independent/stacked/runtime matrix remain open; general tab-to-page splits and Kokoro playback remain unfinished. Goal active.


## 2026-11-19 — Shared multi-cell/multiline note highlights (8adef50b)

Both native note adapters now use BereanNotes.NoteInlineFormat.highlightEdit for Default/color/Remove Highlight. The old line-only wrapper and separate removal regex are replaced by one source edit. Confirmed table cells and each paragraph receive their own marks; table pipes, alignment rules, line endings, heading/list/quote prefixes and code/link/other inline constructs are preserved. Existing code/links/other marks remain protected, not newly combined with the chosen color; arbitrary nested rich marks remain open. Applying a color is idempotent, mixed colors recolor without nested wrappers, default yellow toggles across eligible text, and explicit Remove handles many cells/paragraphs at once. Partial recolor/removal splits existing runs, retains outside colors/visible words and maps the selected body offsets. Removing at a caret inside a mark clears that run; caret attempts inside code/links/other marks do nothing. Invalid ranges and malformed color identifiers are rejected. No saved-note migration, automatic repair or schema/sync changes.

An escaped-pipe regression initially failed the readable-text invariant: treating its hidden backslash as unrelated markup split it from the pipe and could create a column. Fixed by keeping the escape atom together, including partial boundary selections. The same boundary correction applies to ordinary inline table formatting. Final20 focused tests (10inline+10highlight) PASS `/tmp/berean-note-highlight-tests.log`; includes table/paragraph round trips, partial recolor, mixed colors, idempotence, Unicode/RTL, CRLF, structural prefixes, code/link preservation, invalid ranges and escaped-pipe partial selections. Full actual-repo package suite PASS **223 tests** (4core +219conformance/61suites), `/tmp/berean-note-highlight-full-suite.log`,140.220s. No golden JSON changed. Both actual-repo Dev builds PASS `/tmp/berean-note-highlight-{mac,ios}.log`.

Mac --qa-library runtime: synthetic notef7424120-da38-4748-bf09-c97c70aea366 (`QA multi-cell highlight 2026-11-19`) had a Topic/Verse table and two following paragraphs. SelectAll→Format→Highlight→Blue applied6 marks while keeping the grid/rule; one Undo restored the original text and Redo restored blue. Green recolored all6 without nesting (read-only DB confirmed exact complete markup despite transient stale AX Value). Remove Highlight restored and persisted the **exact original table/prose source**; screenshot showed the retained grid. Idempotence/partial/escape/other-marker cases are pure-test evidence, not full UI passes. CUA twice reported a changed app state; refreshed AX and observed before retrying, no source/identity changes inferred. Synthetic note recoverably trashed; original d29d2127 note restored in ba9073bf tab. All7 original note SHA256 and updated_at values unchanged;4workspace tabs. CUA part complete/summary emitted. Other Dev process and production untouched.

No iPhone runtime claimed for8adef50b; simulator remains on the prior compact-menu buildPID26804 with Psalm3LXX/9workspace tabs, Capture KeyboardOFF. Its previous remote keyboard reliability problem remains unresolved. Check the new color commands through actual touch after a verified input path; physical devices, partial selection/native undo matrix, arbitrary nested styles and responsive multiline table layout remain open. Published prior6f080f02 CI44552525386 was still in_progress at the last check. New pushed head requires its own CI; do not inherit e55green. Owner-only #22→#23→draft#24 merge guard unchanged, goal active.


## 2026-11-19 — Combined note styles, bounded parsing and visible-only backgrounds

**09eb7d84** uses Foundation Markdown source-position attributes for strong/emphasis ranges in the original UTF-16 storage. It handles shared/partial delimiter boundaries (`***word***`, `***word** rest*`, `**rest *word***`), while Berean keeps underline/highlight/wiki/image syntax and raw link destinations. Extended outer marks may enclose parsed code/links/other styles without reusing their delimiters; literal code remains literal. A legacy fallback preserves the native writer’s punctuation-only marks such as `A**\|**B`, which strict CommonMark leaves literal. No serialization or saved content is changed by rendering. Design source: [Apple Markdown source positions](https://developer.apple.com/documentation/foundation/attributescopes/foundationattributes/markdownsourceposition). Installed SDK interfaces and `/tmp/berean-markdown-source-position-probe.swift` confirmed exact source ranges for emoji/combining/Hebrew, code and links.

Parsing-only release benchmark, 100-line mixed note parsed100times: old0.157235s; initial uncached implementation0.719633s; bounded cached implementation0.156760s (160000spans versus old150000). These are local synthetic parser measurements, not whole-editor typing latency. Cache is process-only, lock-protected, at most512bodies/65536UTF16 units, bypasses individual bodies>4096units and reapplies local offsets for each block. No disk/settings/sync state. Concurrent-note and body-reuse/offset tests pass. Benchmark sources/executables under `/tmp/berean-note-combined-benchmark-{old,new}`; final `/tmp/berean-note-combined-benchmark-cached.log`.

The initial6 new renderer tests failed31 assertions, demonstrating the gap. The first implementation then failed a partial escaped-pipe compatibility invariant; preserving the native punctuation-mark fallback fixed it. Another test fixture put an unescaped wiki-alias pipe into a GFM table, making its body column count invalid; corrected that fixture by testing the alias in a separate paragraph. **Do not count that invalid fixture as an app regression.** Separately queue actual legacy GFM escaped-alias metadata normalization: serializer escapes table-cell pipes and the native wiki regex may retain the escape in the target. Verify actual exported fixtures and literal-backslash titles before changing identity resolution.

Partial highlight recolor/removal through nested code/link/other style syntax could insert tags inside literal markup. Guarded those edits: a complete visible highlighted run includes its hidden delimiters and can be cleared safely; unsupported partial protected runs remain unchanged. This is not arbitrary nested rich-mark editing parity. Ordinary partial plain-highlight edits remain supported.9new combined-style/cache/safety tests; final46 focused tests/5suites PASS `/tmp/berean-note-combined-tests.log`. Full actual-repo package suite PASS **232 tests** (4core +228conformance/62suites), `/tmp/berean-note-combined-full-suite.log`,110.292s. No golden JSON changed. Both actual-repo builds PASS `/tmp/berean-note-combined-{mac,ios}.log`.

**6555fd0e** removes background-color attributes from hidden markup/destinations/table padding after styling on both native editors. Null glyphs still contributed to TextKit background geometry: real Mac fixture had a full-width blue empty strip above highlighted bold/italic text. Same saved note after rebuild paints blue behind visible words only. Final both-platform builds PASS `/tmp/berean-note-visible-background-{mac,ios}.log`. No font preference or note content rewritten. Mac QA still explicitly uses Monospace; default remains System.

Mac --qa-library fixture31e7ffac-63f1-4329-8f4d-1453c9ecf818 (`QA combined styles 2026-11-19`): screenshot shows bold+italic, trailing partial emphasis, bold+underline, highlighted bold+italic, styled link, literal code with outer bold and a retained formatted table. AX exposes the Styled link destination example.com; no external link opened. Selected first phrase→Copy as Plain Text→Go paste gave exactly `Bold and italic together`, no markers; Escape without executing. Command-B twice over that phrase removed/restored bold within italic; read-only DB confirms the entire exact original synthetic source after round trip. Background strip disappeared on the same saved source after6555 rebuild. Synthetic note recoverably trashed; original d29d2127 note in ba9073bf tab restored, workspace4tabs. All7 original note SHA/updated_at unchanged. CUA complete/summary emitted. iPhone new-source runtime not exercised; still priorPID26804/compact-menu build with Psalm3LXX/9workspace tabs and Capture KeyboardOFF. Physical/VoiceOver/large-note/editor-latency/cross-device rendering and arbitrary nested editing remain open.

Prior published9eef1630 CI44554790507 completed SUCCESS;6f080f02 run44552525386 cancelled by workflow concurrency. New source needs its own exact-head CI. Owner-only #22→#23→draft#24 merge guard unchanged, production/sync/schema/identities untouched, goal active.

## 2026-11-19 — iPhone formatting target survives Undo/Redo

All iPhone programmatic note formatting uses the existing literal-source undo path with validated text/selection bounds. This fixes Redo collapsing selection and a subsequent format button inserting empty marks at the caret. Real simulator touch Bold→Undo→Redo→Bold and Highlight→Undo→Redo→Highlight restore the exact whole original table fixture; selected Prayer retains visible handles. iOS build passes (`/tmp/berean-note-selection-undo-ios.log`). Original17 notes unchanged,47active tabs retained, synthetic notes recoverably trashed. Mac/package unchanged; previous232tests/Mac build are baseline, not fresh checks. Broader multi-cell/combined-style/color/typing/IME/accessibility parity remains open. See HANDOFF for IDs and clipboard method.

## 2026-11-19 — Combined formatting of visible note text

Shared native formatting now adds styles to existing styled text and toggles exact marked runs independently, including bold+italic shared boundaries. It verifies plain text and prior style coverage before accepting the source edit. Mac and iPhone actual UI passed a selected table word through Bold→Italic, independent Bold removal, Undo and independent Italic removal; exact saved source confirmed.236tests and both SDK27.2 builds pass (HANDOFF has logs). Partial removal inside a larger mark, whole-table combined editing and broader rich-editor parity remain open. Table wiki-link normalization is deferred because actual legacy serialization proves an identity collision; see NOTE-TABLE-LINK-COMPATIBILITY.md.

## 2026-11-19 — Remove note styles from part of a passage

Native Notes now removes a style only from selected visible text while retaining surrounding formatting, including nested emphasis. Global visible-character/semantic validation protects neighbouring styles and link/code identities. Mac and iPhone live checks passed sequential Bold/Italic removal from Bravo inside a formatted table phrase, plus exact Undo/Redo and selection retention.240tests and both final SDK27.2 builds pass; HANDOFF contains logs, initial failures and cleanup evidence. Whole-cell/table mixed hidden-syntax edits and broader rich-editor parity remain open.

## 2026-11-19 — Generic tab-split model groundwork

Added process-local pane-tree edits/geometry, atomic layout undo and scoped/versioned tab-drag payload validation.8focused tests include484ordered tab-family/edge cases. Full248tests and both SDK27.2 builds pass (`/tmp/berean-pane-layout-*` logs). No split UI, drag target/type, app command routing or persistence is enabled; TAB-SPLIT-DESIGN.md specifies the next extraction and remaining gates. Separately, actual Mac Compare independent KJV10/LXX5 reading positions survived Strong’sON/OFF; exact intra-row position and broader matrices remain open. Original notes unchanged; HANDOFF has precise evidence.

## 2026-11-19 — Explicit Mac tab content host

MacRootView now delegates its current single document to MacTabContentHost(tabID:), preserving identity/toolbar/inspector behavior and handling a stale tab explicitly. Mac build and real Scripture/Notes/Calendar/History/Tags/Lexicon/Search checks pass; exact37original tabs and7original notes preserved. Shared248tests/iOS model-build baseline unchanged. Background-pane command/focus/toolbar/editor coordination and actual drag previews/splits remain unfinished; see TAB-SPLIT-DESIGN/HANDOFF.

## 2026-11-19 — Pane selection and compact command-scope model

Added focused-document replacement, visible-tab reuse, scoped/stale command-target checks and compact focused projection retaining the full split tree.13focused model tests pass (including484family/edge cases); full253tests and both SDK27.2 builds pass (`/tmp/berean-pane-focus-*` logs). Minimums now key on TAB ID so replacements use their own document constraints. AppModel command routing, pane environment, compact picker and visible splits remain unimplemented; this is model groundwork only. HANDOFF/TAB-SPLIT-DESIGN record the exact next bridge and validation.

## 2026-11-19 — Reader annotation workflow

Calmer reader annotations implemented and live-checked on Mac/iPhone: neutral verse study dots, chapter-tag count, Tags/Chapter Tags/Notes sections; Compare tag rows removed. Both builds pass; no package changes since253-test checkpoint. Personal-note citation markers and accessibility/width matrices remain open. See READER-ANNOTATION-DESIGN.md and HANDOFF.

## 2026-11-19 — Personal references and follow-up queue

Unified personal references now implemented: ordinary-note verse index, one margin marker, Related Passages→My Notes scoped routing, chapter study entry and Compare reference-only markers.254tests and both builds pass; Mac/iPhone UI routes verified. Current shared Mac QA is used concurrently; preserve newer note/tab changes and isolate subsequent tests. New user queue: FOLLOWUP-2026-11-19.md.

## 2026-11-19 — Automation QA isolation

Debug-only named QA library/preferences now implemented; regular behavior/identities unchanged. Live named-suite writes and parser safety checked; full255tests/both builds pass. Use only the separate app path/profile in QA-PROFILES.md; preserve concurrent shared-QA user edits. Notes controls/viewport follow-up is validated in the worktree.

## 2026-11-19 — Study controls and viewport lifecycle

Notes search-inline options, flat menu and Notes-first hierarchy implemented; key study/filter/ellipsis/compact Lexicon controls gain hover feedback. Mac zero-size restoration bug fixed and exact Notes/Search tab return verified. Release eager saves removed, but physical trackpad feel unverified. Final255tests/both builds and Mac/iPhone checks pass. Remaining full user queue in FOLLOWUP-2026-11-19.md.

### 2026-11-19 Notes preview/table follow-up

Study-note rows now use semantic readable previews (iPhone wiki-bracket regression verified). Both editors publish retained-selection table context; Table menu adapts between insertion and row/column/delete operations. Mac contextual insertion, original-source undo and prose reset verified; iPhone context interactions/full Markdown edge cases remain open. Both builds pass. See HANDOFF dated entry for logs, disposable fixture cleanup and unchanged original note/tab/tag invariants. Remaining share/version/RTL/match/auto-reference audits are not marked complete.

### 2026-11-19 sharing, BDB and navigation increment

Mac Notes sharing now uses a stable native toolbar anchor (repeated open/cancel verified); ordinary editor/list/bulk note sharing uses readable text, explicit Markdown copy/export retained. Version history spacing/preview polished (Mac preview verified). Native BDB selectable prose uses an explicit English paragraph base; Mac mixed Hebrew/English logical copy and iPhone word handles verified. Search substring marks and Lexicon bold+faint match backgrounds verified. Found/fixed iPhone New Tab sheet intent loss: explicit H1 created a separate tab, ordinary Go reused G5463; cleanup restored exact47IDs. Final builds pass; detailed limits/paths in HANDOFF and SHARING-AUDIT.md. New Compare→Reader viewport shift is OPEN; no all-scroll/no-Markdown/all-share/all-parity completion claim.

Final validation for this increment:255tests (4core Swift Testing+251conformance/64suites),127.356s conformance, PASS; bothSDK27.2 builds PASS. Source commits d143a8b4,2db51379,3022880e. Published preceding0c78c205 CI44633851335 succeeded; recheck new head after push.

### 2026-11-19 reader layout and reference tracking

8f680362 fixes repeated Compare→Reader width-reflow shifts by retaining the immediate restoration intent through initial layout changes, yielding to input. Final no-trace UI roundtrips retain0.5418427726120034; physical smoothness/full races still open.03697661 restores original Strong’s detection preference on both apps; Mac explicit-link independence and iPhone OFF persistence/ON restoration verified. c8fbfe2e removes canonical-name/80-result loss of ordinary-note citations; real Jn3:17 MyNotes UI and90+note/edit/Trash/restore tests pass. Full256tests/both builds pass, original13/17notes/38/47IDs/tags unchanged. HANDOFF and NOTES-REFERENCE-PARITY.md provide precise remaining matrices; broader goal remains active.

## 2026-11-19 — Personal lexicon Notes and simpler iPhone commands

Implemented shared Lexicon My Notes backlinks using normalized bare IDs and actual lexicon destinations, preserving note-title wiki identities and excluding code/images/comments/unrelated URLs. Ephemeral off-main, revision-aware index has no result cap or schema change. Mac normalized/explicit-link/edit invalidation and iPhone existing-note/open/top-Back return verified. iPhone More now groups reading/chapter/tab/study commands with Settings directly reachable; tab previews use readable excerpts. Full 258 tests and both return-fix builds passed; final disclosure polish build logs and full evidence/limits are in HANDOFF. Physical scroll/hover, compact/history/performance/reference grammar, rich tables/all sharing/live panes/Kokoro remain open. Production data/identities untouched; review guard and active goal unchanged.

## 2026-11-19 — Search/study/Compare/window follow-through

Seven focused source commits now deliver the Mac chapter share anchor (actual open/cancel twice), aligned inline search controls and grouped Options (Exact phrase/reset checked), grouped Notes inspector with compact desktop chapter scope, searchable Shortcuts (action/modifier/no-results/clear checked), iPhone Compare body selection (LXX/KJVA/number-clear checked), persistent window inspector with settled native width retention and explicit sidebar240/panel320/window1000 minimums, and local cursor-region yielding at native dividers. Both apps build; latest Mac-only limits/cursor builds pass. Physical cursor/drag/first constrained Compare reflow/all-tab history/toolbar matrices remain open. See latest HANDOFF for exact evidence, failed width experiments, source commits and safe NEW controls QA profile. All16 fresh Mac notes/37IDs and17 iPhone notes/47IDs/tags unchanged. Do not restore the now-stale prior study QA baseline.

## 2026-11-19 — Native Compare lift and divider follow-through

5658bcfe adds narrow stable divider cursor ownership with native glass-underlay geometry; standalone AppKit geometry fixtures pass.6c351503 snapshots rendered Compare columns into native offset-preserving move sessions; actual independent reorder/cancel/passage-click/verse-actions checks pass. Both app builds pass. Sustained key-window cursor hover/right resize,2x and remaining Compare modes remain unverified. No full package rerun; previous258 baseline retained. Full checkpoint/limits in HANDOFF and NATIVE-COMPARE-DRAG.md; migration remains active.

## 2026-11-19 — Repeated Compare drag correctness

Source bbca520f fixes stale recognizer source identity after reorder, finishes the native gesture lifetime and masks stacked drag images to the actual source fragments. Real aligned/pinned consecutive moves, invalid-drop recovery, rendered Strong’s link and temporary three-column stacked reorder/return verified; both builds pass. Temporary column removed and reading states restored;16notes/37IDs/alltags unchanged. Blue verse-control image fidelity,2x/selected/text-selection/4column/race/physical cursor matrices remain open. Exact evidence in HANDOFF/NATIVE-COMPARE-DRAG.md. Previous718d9e2e CI44665586360 is green; new head’s checks are separate.

## 2026-11-19 — Table-safe Notes and minimal iPhone keyboard controls

713bd02e protects real note tables from paragraph/list/callout/nested-table edits and disables corresponding native controls.1b9a4074 groups the iPhone accessory into6prose/5table controls, keeps formatting in a native menu, provides contextual table operations/live cell navigation, direct keyboard dismissal, Undo/Redo availability and haptics preference support. Both final builds and265tests pass. Actual Mac shortcut/table/prose/Undo and iPhone row/column/format/Undo/Redo/navigation/heading checks passed. Original16Mac/17iPhone notes,37/47IDs/tags unchanged; disposable notes trashed/tabs closed. See HANDOFF/NOTES-KEYBOARD-AND-TABLES.md for exact scopes and open device/rich-edit matrices. d6422697 adds opt-in raw Compare diagnostics; direct pixels supersede the earlier missing-number preview interpretation. Latest owner marker/hover/replacer/auto-block requests remain OPEN in FOLLOWUP.

## 2026-11-19 — Study markers and automatic dictionary blocks

Native study/Notes checkpoint567b9861/52516683/66d37947: automatic dictionary cards on both editors, table-safe expansion, fixed LXX Psalm note expansion, clearer study markers/chapter icon, filter hover ownership and searchable Settings rule browser. Full274tests/both builds pass; actual Mac and simulator checks/cleanup in HANDOFF. Canonical Scripture cards, full custom/per-rule replacement and physical hover remain open.

## 2026-11-19 — Aligned cited-passage previews

Source1f4e7361 corrects marker preview alignment/content and chapter symbol semantics. Final both builds and actual Mac preview/scroll/routing checks pass; all existing test-library notes/IDs/tags preserved. Previous de4c37f4 exact CI44678258734 SUCCESS both jobs. Physical hover remains open; see HANDOFF/STUDY-PREVIEW-ALIGNMENT.md. Goal active.

## 2026-11-19 — Owner-required continuous AI handover documentation

Owner explicitly requires durable notes for Codex, Claude Code and any successor throughout work, with HANDOFF as the one entry point. Added AI-CONTINUITY (startup/checkpoint/coordination/safety), OWNER-PRINCIPLES (current decisions and supersessions), CURRENT-STATE (verified source/runtime/evidence/next steps) and DOCUMENTATION-MAP (task-oriented links). Root AGENTS.md and CLAUDE.md route native work to HANDOFF. Replaced the mixed current block with one concise checkpoint; archived the former block verbatim with SHA256 and retained the entire committed historical log. Continuous updates are an ongoing requirement, not a one-time completed migration feature. Preserve dirty work, identities, original data, review guards, actual test scope and the distinction between prototypes/QA entries and delivered parity. Latest snapshot preparation UTC2026-11-20T05:57:54+00:00.

## 2026-11-19 — Verified Scripture blocks and iPhone Settings (7e8142f9)

Both native editors now canonically verify and style copied Scripture without changing source, with original false/0.9 settings, cancellable/debounced bounded verification and complete LXX/range selection. iPhone Settings gains six native category routes. Full290sharedtests/finalMac+iOSbuilds PASS; actual Mac/Simulator source/Undo/settings/table/duplicate/rejection checks PASS. All owned fixtures trashed/extra tabs closed; existing19/24note-row hashes,37/47activeIDs/alltags preserved. See SCRIPTURE-BLOCKS-2026-11-19 and CURRENT-STATE for precise proof, runtime and limits. Full rich-import/read-only/index parity remainsOPEN. Next fix LXX attachment display, iPhone dock after editor removal and Mac viewport drift; no Apple voices/merge action. Broad migration remainsACTIVE.


## 2026-11-20 — Reader-aligned note labels and iPhone editor removal

Source334eafbb: native LXX Psalm attachments use reader labels/ranges while raw IDs/legacy golden formatter remain unchanged. Owner-scoped editor teardown fixes tested iPhone focused-note Trash/dock recovery without restart. Six new regressions;296shared tests/both builds PASS; real Mac+iPhone label/link checks and iPhone accessory-keyboard workflow PASS. All20/25prior notes,37/47active IDs/alltags preserved, owned fixtures recoverablytrashed. Physical/software-keyboard/multiple-editor UI matrix and Mac right-divider return drift remainOPEN. See [evidence](NOTE-LABELS-EDITOR-LIFECYCLE-2026-11-20.md) and CURRENT-STATE for live review/CI/runtime. Owner completed final Ollama shortcut removal; verified absent. Broad migrationACTIVE.


## 2026-11-20 — Presenter, Messages and iPhone polish

Focused source ebd7f913/b816ec41/1c8004b1/e5816a96 follows Claude5f9b0c45. Delivered real paused Presenter snapshots/rich note presentation, calmer native controls, safer Messages identities/drafts/search/destinations and glass layout, scene-scoped Mac commands, full-height iPhone reading, a roomier all-text picker, glass Go and richer/pinned-first tab cards. Full339 shared tests and both visual-pass builds pass; real Mac and simulator interactions are recorded in [focused evidence](PRESENTER-MESSAGES-POLISH-2026-11-20.md). Exact committed build/check status is in CURRENT-STATE. Original21/26 notes, tags/folders and37/47 active IDs preserved; owned note trashed and temporary tabs closed; clearly identified local Chat fixtures remain.

Inspector width restoration passed the custom380pt case twice and settled Notes/Search/Compare/hide-show returns. First constrained geometry and physical/manual resize remain open. Likewise physical phone, accessibility/rotation, failure injection, larger Presenter keyboard shortcut and wider rich-message/reference matrices remain open. This does not complete migration parity. **Owner requires pausing by16:50Pacific today for Claude's handover.**


## 2026-11-20 15:25 Pacific — Messages reference and composing follow-up

Commit **1ec16c13** restores plain Scripture/Strong’s internal links without rewriting saved messages, uses normal destination navigation and reveals the main document. Stable declarative targets plus an initial-only bottom anchor fix reopening at older content. The iPhone native multiline composer grows to eight lines, preserves Markdown punctuation, and sends with Send/Command-Return. Actual Mac+iPhone reference, rich table/list/code, search, reopen and iPhone draft-return checks pass. Both Dev builds and344 shared tests pass. Original notes/tags/folders and exact37/47 active tab IDs unchanged. Rejected input/layout/focus attempts and remaining physical/accessibility/failure gates remain explicit in [focused evidence](PRESENTER-MESSAGES-POLISH-2026-11-20.md). No production/sync/schema/raw identity changes or merges. Publication of this follow-up is next; prior b8882e06 CI44831691582 is green.


## 2026-11-21 — Presenter and Claude follow-through

Local sourcea4fcc429/16067d57/da8aecce/81938ff0 improves Presenter typography/appearance/focus, image preview preservation, custom print fractions/theme accessibility and clean Messages excerpts/replies.346shared tests pass; both integrated builds pass. Actual Mac follow/pause/theme/font/numbers/image/reply/search and iPhone named-theme/fraction controls checked; scoped limitations remain in PRESENTER-REFINEMENT-2026-11-21.md. Original QA records preserved, effective print defaults restored, exact active-ID recheck pending final publication. Broad goal ACTIVE after owner resumed; previous Nov20 cutoff superseded. Draft24 remains open; publication/exact-head checks in CURRENT-STATE. No production/sync/identity/merge changes.


### Nov21 Presenter follow-up — source1e9eeed7+6a50adc6
Settled reopen now uses the retained reader viewport; live observation remains subscribed and grouped zoom controls expose distinct names/actions. Mac build and actual reopened13→19/livefollow/zoom actions pass. Cold startup with restored audience still starts at top before reader settles: explicitly OPEN; source seeding alone did not fix it. Compare active-secondary projection and explicit same-chapter jump matrix remainOPEN. Detailed next implementation packet in PRESENTER-REFINEMENT-2026-11-21.md. Original QA rows and exact37/47activeIDs preserved. Broad goalACTIVE.


### Nov21 startup correction — ada385b1
Supersedes reproduced startup selection-overwrite above: transient highlight snapshots no longer request focus; deliberate verse selection/clear/destination still does. Both builds PASS; actual fresh startup stays at savedverse7/selected1, explicitverse8 focuses8; original state restored. No persisted format/schema changes. Wider multi-window/paused/edition/history matrix remainsOPEN. Focused evidence has exact scope and next steps.

## 2026-11-21 — Native reader and diagnostics

Local source through `7118fff8` includes Scripture history viewport restoration, complete local crash diagnostics and save timing, iPhone reader insets and a clear top edge, and immediate Mac floating search. Both final Dev builds passed and 349 shared tests passed. Same-chapter history passed live on Mac and iPhone Simulator. Mac cross-chapter and Scripture–Lexicon Back/Forward pass after the initial-layout correction. Final iPhone body-tap selection and Mac palette immediate typing/Actions/outside dismissal pass within the focused scope. Missing-viewport, broader width/type matrices and instrumented first-frame timing remain open. Physical iPhone watchdog cause remains open. CI 44894290052 passed at the prior published `ec6138cd`. See [CURRENT-STATE](CURRENT-STATE.md).


2026-11-21 follow-up — `7118fff8`: rebuilt Mac actual Scripture → G5485 → Back, then Forward/Back, restores the exact 446-point viewport through first native layout. User scrolling remains free. Cross-chapter Back also passed. See the focused history record for scope; missing-viewport/rapid/edition and first-frame matrices remain open. No desktop margin change.


### 2026-11-21 — Compare focused-column audience (8ae5e4a6)

Mac Presenter now uses a validated, atomic transient projection of the selected comparison column, including its actual edition/chapter, highlights and reading focus. Both platforms build; actual LXX Exodus 32:2 audience wording and pause → switch tab → resume pass. Shared layout/anchor decisions are consistent across available columns and widths. No persistence/schema changes. Mapped/availability/reorder/removal/clear/scroll matrices and full multi-column mirroring remain open. A separate tab-switch/pane-reflow drift remains open; do not claim all tab transitions preserve first-frame geometry. See PRESENTER-REFINEMENT-2026-11-21.md and CURRENT-STATE for exact QA state/evidence.


### 2026-11-21 — Inspector lifetime and final history settling

8252c91c validates the live inspector target across same-ID tab replacement and updates only its open state. Mac actual Lexicon/Search replacements retain the UUID and contain no leaked Scripture fields; inspector toggle works. 852a4767 corrects the final AppKit origin-only shift during newly mounted history restoration: repeated actual Search round trips preserve446 points, immediate user scrolling wins, and its new position survives history. Final Mac build passes; temporary diagnostics removed. Later changes are Mac-only; shared package unchanged since349-test pass. See TAB-LIFECYCLE-2026-11-21.md for trace, bounded evidence, current QA geometry and remaining accessibility/first-frame/history/Compare matrix. Earlier geometry readings were affected by AX divider adjustment; controlled no-write tab switching was stable. Do not close the broad reflow requirement from that narrow check.


## 2026-11-21 — Passage picker and Mac toolbar

Local source `d9da6c36` includes the iPhone prepared-row verse grid and Mac active-reader toolbar ownership. Both final Dev builds passed. Simulator verified four irregular LXX chapter grids and the expanded dismiss target. Mac verified the Compare → Genesis and Scripture → Strong’s → Back toolbar routes, plus bounded pinned and mapped Presenter behavior. Software-keyboard dismissal, Mac mouse row activation, and the wider Compare matrix remain open. Previous published `f6865f54` passed all three checks in CI 44940784658. Publication and CI for the new source are pending. [Picker and toolbar evidence](PICKER-CHROME-2026-11-21.md)


## 2026-11-21 — Compare selection history

Local source `50f00c76` preserves Compare selections per Back/Forward visit during the current session. Both Dev builds and the actual reader selection regression passed. Mac and iPhone Simulator verified the targeted routes. The narrow-layout viewport mismatch remains audited and open, alongside persisted Compare viewport and broader interaction coverage. All three checks passed at the previous published `e39b48a0` in CI 44943410767. Publication and CI for the new source are pending. [Compare history evidence](COMPARE-HISTORY-2026-11-21.md)


## 2026-11-21 — Paused Compare columns checkpoint

Local source6fbba670 keeps iPhone Compare side by side with horizontal overflow, compact matching headers/cells, tighter inline verse numbers, no per-verse ellipsis, and complete compact-row selection bounds. Global Close Column is e31b8d87. Shared layout arrivals preserve verified raw verse/source-grid identity instead of stale incompatible offsets. Final Mac+iOS builds pass. Actual iPhone horizontal/vertical scrolling, Sync off/on near10, close3→2, survivor retention and joined text-tap selection verified in bounded scope; final compact selection includes its first number. Mac final runtime, pinned→following and explicit-jump/rapid/accessibility checks remain open. Owner requested pause; not pushed. Next design request is Compare grouped naturally with passage picker. [Precise checkpoint](COMPARE-VIEWPORT-2026-11-21.md).


## 2026-11-21 — Discoverable iPhone reading controls

Source0819f846 adds direct Strong’s left of passage picker and Compare/Manage in the existing top row, removing the extra44pt Compare band. Both chapter arrows always remain; long names wrap in two lines, LXX appears on the edition-switch button. Actual Simulator Song of Solomon1LXX full-title/Strong’s on-off/lexicon lookup/CompareExit passes; build scopes and remaining375pt/VoiceOver/physical checks are in [focused evidence](IOS-READER-CONTROLS-2026-11-21.md). The ordinary changing foreground gap remains OPEN (measured AEL case stable; no inset hack). Source3bb05740 further widens iPhone-only text with6/10/22pt insets; desktop widths unchanged. Rejected arrow-hiding and separate-LXX-row candidates were not committed. Broad migration active.

## 2026-11-21 — Native verse-copy checkpoint

Both final Dev builds and six focused conformance tests passed for the local verse-copy changes. Actual clipboard reads passed for Mac and Simulator reader single/range/gapped selection, Mac Compare single/range and Scripture search, and Simulator LXX Psalm 3 title/body single/range. Individual native menu and partial-selection gesture checks remain open. The copy changes are outside published draft head `fe00494e` at this checkpoint. Broad migration remains active. [Verse-copy evidence](VERSE-COPY-PARITY-2026-11-21.md).

## 2026-11-22 — Compare follows closed-reader navigation

Shared CompareColumn now updates following saved columns on real reader passage changes even while Compare is closed. Pins, independent legacy columns, explicit replacements and history snapshots retain their behavior. Both builds, red-before/green-after isolated state probe, Mac close/navigation/reentry with Back/Forward, and iPhone mixed follower/independent reentry pass. Already-stranded ambiguous records remain preserved; use explicit Follow Main Passage. Physical/relaunch/expanded UI matrix and durable viewport work remain open. [Evidence and compatibility](COMPARE-REENTRY-2026-11-22.md).

## 2026-11-22 — Rich note previews on both platforms

Source7ccbc3ca replaces flat snippets with rich attributed rows and bounded document thumbnails for gallery/iPhone tabs. Valid Markdown stays hidden; headings, links, wiki aliases, underlines, highlights, lists/callouts and table grids render; code remains literal. No note storage/editor rewrite. Final both builds and10focused parser checks pass. Actual Mac gallery/history and iPhone peek/table-tab/tap verified; final iPhone thumbnail retains button role. Original row hashes/37+47IDs/22+26notes pass. Physical/VoiceOver/large-type/imported-dialect/performance matrix remains open. [Detailed evidence](NOTE-PREVIEWS-2026-11-22.md).

Final rich-thumbnail refinement26dfced7: both builds pass; actual iPhone table card retains button role and reads Item/Value/Testrow/42 rather than repeated generic Table labels. Native VoiceOver remains unverified. See rich-preview evidence.

## 2026-11-22 (Claude Code)

- Branch `native/reader-notes` at `13e25712` (draft PR #24). Builds green on both platforms; 357 BereanKit tests pass.
- Delivered today: see CHANGELOG 2026-11-22 23:30 entry (Study Trail tools, Notes Board + slash menu + wide tables + checklist fix, PDF bookmark labels, Spotlight sessions, lexicon/chat accessibility and fixes, owner's iPhone requests).
- Remaining parity is owner-gated: OWNER-DECISIONS-BRIEF-2026-11-22.md (Share Extension, widget, Dev-container iCloud sync, Ask Berean model modes, vault sync, Danger delete) plus a 15-minute device checklist. Read Aloud = Codex.


Nov23 final follow-up: owner rejected excerpts with too little context. Final source `6fc04d7e` keeps bounded surrounding phrases; actual rebuilt Mac H776 confirms readable context and visible matches. Final Mac/iOS context builds and372package tests passed. iPhone snippet and broader interaction checks remain open; see CLAUDE-AUDIT-2026-11-23.md.


## Nov23 — per-visit Compare reading positions

Source `d349bf41` records immutable passage-scoped viewport maps in in-tab history, reruns same-mounted restoration and protects saved bookmarks from early/stale callbacks. Both native builds and extracted snapshot probe pass. Actual Mac independent Compare→lexicon→Back retains logical verses; two separate visits to the same Exodus32 comparison remain distinct through Back/Forward. Exact independent intra-row pixels, durable restart storage, iPhone history runtime and aligned/stacked/rapid/selection matrices remain OPEN. See COMPARE-VIEWPORT-2026-11-21.md and COMPARE-PERSISTENCE-NEXT-2026-11-23.md. No sync/schema/identity changes; original QA rows and37/47active tab IDs preserved. Broad migration ACTIVE.


## Nov23 — durable semantic Compare bookmarks

`5f83fd65`/`ccab93fc` add bounded device-local anchors keyed by stable column identity and passage, preserving exact per-visit history priority. `e17c1762` keeps column metadata in legacy Compare and persists identical-destination reorders. Both native builds,377sharedtests,5802legacytests, typecheck and lint pass. Actual Mac independent/aligned cold and swapped-column cold; iPhone aligned cold and distinct-visit Back/Forward pass. Exact independent intra-row positions, Mac stacked/iPhone independent and wider jump/reflow/accessibility matrices remain OPEN. No schema/signing/corpus/production writes; watched QA original content and37/47activeIDs retained. [Architecture, failures and exact evidence](COMPARE-DURABLE-2026-11-23.md). Broad migration ACTIVE.

## 2026-11-23 — Active precision and owner build readiness
Source b3b60497/e61ebfaa/ecec1418 adds mandatory install-ready continuity, readable lexicon excerpts and independent Compare rowcrop restoration. Actual two-platform runtime checks documented in COMPARE-PRECISION-2026-11-23.md, LEXICON-EXCERPTS-2026-11-23.md and NOTES-SLASH-RUNTIME-2026-11-23.md. Fullnative378tests/95suites PASS. Owner-folder Mac and signed physical-device builds PASS; final simulator check PASS; documentation/publication being finalized. No physical install or production/sync change. Broad migration ACTIVE; cold-afterolderBack and wider parity remain executable engineering. Start current HANDOFF/CURRENT rather than this dated evidence.

## Nov23 continuation — focused native improvements
Picker labels, rich-reference Mac cursors, search-row feedback and independent Compare active-history persistence are implemented through 7b694f3c. Full native suite381/95 and focused Compare11 pass; both native platforms compile. Actual Mac/iPhone picker and Mac rich-link interactions pass. Mac independent cold replay is within one display pixel. Physical hover, iPhone active-history and aligned/stacked restoration remain open; see CURRENT-STATE for the live install/build receipt and HANDOFF for the next work.

### Nov23 — Native reference preview and Compare interaction follow-through
12d2e360 adds a350ms read-only Strong’s preview in the Mac Notes editor, using actual link glyphs and cancellable Lexicon lookup. Actual isolated AppKit lifecycle tests pass; physical pointer dwell remains unverified.09e34b1d gives linked Compare verses native cursor regions, correct first-baseline alignment, and whole-column lift before native text capture. Actual independent Compare drag/drop, normal Strong’s/number clicks, word selection and context menus pass. See NOTES-HOVER-COMPARE-2026-11-23.md for exact evidence, environment failures and remaining cases. No production/sync/schema or note-source change.


## November 23 — Search viewport and picker/Compare follow-through

Committed source `c5074a08` follows `81292f65`. Mac Search and iPhone Simulator passed the scoped cold and return paths. Final iPhone inline title and keyboard dismissal passed. Owner-folder Mac, signed iPhone and Simulator builds are verified at c5074a08; strict Mac/device signatures and Dev identity/no-cloud-group checks passed. Search first-frame flash and aligned/stacked cold history remain open. [Search viewport evidence](SEARCH-VIEWPORT-2026-11-23.md) [Compare active-visit evidence](COMPARE-ACTIVE-VISIT-2026-11-23.md)

## Nov23 Search and picker build receipt
Fresh owner-folder Mac, signed physical-iPhone and Simulator builds from **c5074a08** all PASS. Strict Mac/device signatures PASS; Dev identities and absence of iCloud/App Group entitlements verified. Artifacts remain under `build/apple/DerivedData/Build/Products`, ready for the owner’s usual commands. Evidence: `owner-search-ready-artifacts.json` and `owner-search-{mac,iphone,simulator}-ready.log` in ignored Nov23 QA evidence. Independent source review and 16 Search/Compare focused tests PASS (`owner-search-source-review-tests.log`). The running owner Mac app was left untouched. No additional physical install, launch or provisioning update. Later documentation-only commits do not change these binaries.


## November 23 — Find visibility and Search book groups

Source `0fe0b88a` follows `4141ad1a`. iPhone Simulator chapter Find and Mac/iPhone Search book-filter routes passed. Source is published to draft #24. Final data checks passed, and new owner builds are pending. Search continuous first paint and the wider Find matrix remain open. [iPhone Find evidence](IOS-FIND-VISIBILITY-2026-11-23.md) [Search book filters](SEARCH-BOOK-FILTERS-2026-11-23.md)

## November 24 — final Find install-ready checkpoint
Fresh owner-folder Mac, signed physical-iPhone and Simulator builds from **b496e3bf** all PASS. Strict Mac/device signatures PASS; all three Dev platform identities and absence of iCloud/App Group entitlements verified. The two new Find drawing isolation warnings are absent; older TextKit drawGlyphs warnings remain. Receipt `owner-find-ready-artifacts.json` and `owner-find-{mac,iphone,simulator}-ready.log` are under ignored Nov23 QA evidence; earlier0fe logs are retained separately. No additional physical installation, launch, provisioning or signing change. Later documentation-only commits do not alter these binaries.


## November 26 — Desktop picker and shared Compare precision

Committed source through `2bb1670d`. Mac picker and aligned/stacked cold restore, iPhone compact picker, and original data checks passed as scoped. Full shared tests passed 390 across 96 suites. Final owner Mac/signed-iPhone/Simulator builds and signatures PASS; iPhone precise shared restore remains pending. [Desktop picker evidence](DESKTOP-PASSAGE-PICKER-2026-11-26.md) [Shared Compare evidence](COMPARE-SHARED-PRECISION-2026-11-26.md)


## November 26 — Integrated reader and menu follow-through

Mac localized app menu, Search disclosure and Compare Edit picker passed. iPhone verified Compare spacing, long passage title and picker labels, selection actions, highlight choice, Lexicon segment and current Find. Mac repeated settled opening stayed clear of the toolbar. A10 inactive matches, small opening residual, Study Tools History and fresh owner builds remain pending. [Integration review](INTEGRATION-REVIEW-2026-11-26.md)

## November26 pre8pm final build and compatibility checkpoint

App sourcec3676b9b. Hosted Xcode26.6 NotesHome type-check timeout at3fd644d8 fixed with opaque browserContents/browserScaffold boundaries, retaining behavior/state/modals. All three owner-folder Xcode27 builds PASS; c367 Simulator Notes17/Trash10/confirmation Cancel/Back checked without deletion. Preserve these boundaries in CC07.

Final Mac/device refresh exited0 each at7:46pm. Strict signature verification then caught regenerated AppIntents extract.actionsdata/nlu.lzfse with a stale incremental device signature despite BUILD SUCCEEDED. Removed only the generated bundle’s _CodeSignature/CodeResources output and rebuilt through normal Xcode CodeSign (exit0); all three strict signatures/DevIDs/no cloud-or-group entitlements now PASS, Signing.xcconfig unchanged. Do not assume BUILD SUCCEEDED alone proves valid signed resources. Logs /private/tmp/berean-owner-pre8-refresh-{mac,device}-20261126.log and berean-owner-pre8-device-resign-20261126.log; ignored owner-pre8-ready-artifacts.json.

Read-only final QA audit after c367 smoke retained all watched original row hashes and exact37Mac/47iPhone active tab IDs; no new note content. D0CC current containerC42052F5-E274-4DA1-A006-1F2BFCDD9EB4, backgroundedMatthew5:12/nine tabs/StrongOFF/panelclosed/Findclosed. Original owner Mac2506 untouched. Exact-head hosted run45935344052 remains in progress at7:47; previous45933415044 failed iOS compilation, not a green receipt. Physical iPhone unavailable at7:47, so no installation yet; final outcome follows in current checkpoints.


November27 final Presenter verification:6a54ccef stops focused zoom payload layout churn; idle isolated CPU~100%→~4%, title-free bottom-right controls, menu zoom/keyboard decrease-reset afterreopen and Pause/Resume pass. Mac final ownerbuildPASS; unchangedmobilea6device/SimulatorbuildsPASS; strictsignaturesall3PASS. Hosted642c2992 native+legacySUCCESS; laterMac6a/finaldocsrequire new exact-head checks. Search smoothness staysOPEN. Canonical current source/evidence/nexttasks are in HANDOFF and CURRENT-STATE.


### November27,12:23pm PST — Shared Search context and Full verse
Source e23eac7a/aaa6c517 restores original Compact/Full/±1/±2 behavior, reader-aligned numeric neighbors, complete Strong’s matches and settings/cancellation-safe previews.16-entry shared raw chapter cache bounds pending reads.418 native tests/100 suites, all3 owner builds/strict signatures and actual Mac+iPhone Simulator UI passed. Original watched records and exact37/47 activeIDs retained; physical phone untouched. Main raw title-only hit composition and physical smoothness remain open. Publication/final docs synchronization await approval-service usage-limit recovery; do not bypass or reset. Prior64a3852f hosted native+legacy passed, new code not published. See SEARCH-CONTEXT-2026-11-27 and the current checkpoints.


### November27 evening — Complete Psalm opening Search presentation
Sourcebab93109 composes separately stored LXX headings+openingbody without concatenating Strong’s offsets or changing raw actions/anchors/counts. Validated fallback for incomplete/mismatched data; ordinary rows add no async task. Matched long headings remain visible in Compact.424tests/101suites, all3ownerbuilds/strictsignatures and actualMac+iPhone title/body/Strong/context/navigation checks PASS. FreshSimulator originals and47activeIDs retained; physicalphone untouchedbyCodex. Prior5da8a373 hostednative+legacyPASS; latestsource needs own publication/check. See PSALM-SEARCH-OPENING-2026-11-27 and current checkpoints.

November27 evening: Mac Presenter simplified to two bottom-right floating groups with larger zoom targets and no redundant title/status chrome. Real Mac control/reopen checks and all3 owner builds/signatures passed0928d530; reflow/accessibility speech remain open. [Evidence](PRESENTER-MINIMAL-CONTROLS-2026-11-27.md).

## November27 — Workspace persistence and lifecycle
Source d2f96dae: canonical workspace persistence and lifecycle fixes verified430tests/103suites/all3ownerbuilds/signatures, actual Mac route/history/workspace/cold/failed-save retry and iPhone Search/background/cold/cleanup. DX05 not complete: peers and standalone still share global UI model until further ownership integration. [Checkpoint](WORKSPACE-WRITER-2026-11-27.md).

## December7, 2026 checkpoint

Current appsource10546f0b is install-ready on all three owner targets, with scoped floating-search/filter/Go runtime acceptance. Main Notes/Lexicon dock integration and full original parity remain active; this is a checkpoint, not migration completion. Start with HANDOFF/CURRENT and FLOATING-SEARCH-2026-12-07.

December7 later PDF follow-up supersedes105 ready source: **0cd3c916**, all3ownerbuilds/signatures PASS. PDF document-visit ownership and live page capture protect same-tab Go/Back and archive; actual Mac library/cross-type Back, ArchiveUndo and coldPage3 acceptance PASS. Original10Mac sync rows/3note contents unchanged; copyquit, owned PDF retained, phone9 unchanged. Precise race injection/iPhone PDF runtime remain open. See PDF-VISIT-OWNERSHIP-2026-12-07; full migration remains active.
