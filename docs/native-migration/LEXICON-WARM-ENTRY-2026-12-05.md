# Warm full and compact Lexicon entries — December5

## Work in progress

Source inspection confirms every entry remount clears definition, adjacent/derived entries, occurrences and snippets, then reruns each lookup. The existing Lexicon Search browse cache cannot satisfy this path. Implement a bounded immutable core pool keyed by service-normalized Strong’s ID and exact occurrence scope (full or compact60). Retain only latest snippets per core with exact wordReplacerKey. Bound12entries/40kaggregate rows. Initializer hydrates completed warm data and per-tab options/offset before first body; full tab and compact inspector identities include entry and owning slot/chapter. Scroll/history/options remain per-tab and never enter shared corpus cache.

Strict service snapshot completion distinguishes absent entry from unavailable/canceled/failed data; do not cache partial arrays as complete. Legacy public lookup APIs retain their existing behavior. Failed snapshot displays retry, rather than claiming no occurrences. Rule changes invalidate rendering filters by full revision key, not just enabled flag; notes publish only for matching entry and notes revision. Deferred scroll/options work must still own current active tab and selected entry/inspector slot.

## Verification pending

Shared Swift syntax/diff checks PASS. Service fixture tests being verified; first invocation denied external default Swift cache, approved rerun reached21tests and one fixture mixed Hebrew/Greek neighbor tables incorrectly. Fixture split to mirror actual corpora, repeat pending. No app build or actual new-cache UI acceptance yet. Last all3ready owner source remains ec30d2af; original stores/signing/corpora unchanged. Preserve dirty work and coordinate service-file worker vs Shared parent ownership.

Actual additional ec30 phone checks: ScrollDown in Genesis10 (verse9/10at top), pickerGenesis11, Back restores sameviewport. MissingGenesis10:200 opens top, ScrollDown then passive Letter1:5 tab switch and return retains9/10, proving checkpointing isn't left disabled. Reset invalid destination via explicitGenesis10 and restore H7225Search/9tabs/Home/CaptureKeyboardOFF. These are settled interaction checks, not physical momentum or absent-history-snapshot coverage.

## Integration checkpoint

Service fixtures and existing Lexicon golden checks:21tests/6suites PASS, including5new fixtures. Full native package run completed499tests/121suites PASS (log /private/tmp/berean-lexicon-full-package-20261205.log). Base integration b3dfa19b Mac/device/Simulator builds and strict signatures PASS; owner-ready receipt records b3. Session handles82772/40534 were subsequently missing; authoritative build receipts and terminal499-test log establish completion, not live work. No tests/builds restarted merely because handles were gone.

Follow-up fixes canonicalize entry comparisons, stamp viewport offsets with exact rendering key, prime already-prepared current-revision notes before first render, synchronize options before placement and restore once per entry mount after both notes and snippets are ready. A mounted replacement update retains previous complete rows until the new previews swap atomically, preserving page size rather than collapsing the occurrence list. After-yield placement also rechecks notes readiness and ownership. Final follow-up all3 rebuild and actual cache UI acceptance pending. Helper hit usage availability after its read-only review; no reset/replacement/bypass, parent continued authorized integration.

## Final4dd build/runtime/data acceptance

All3 owner builds/signatures PASS at4dd519b7 (runner60752terminal0). Actual b3 Mac H7225 MyNotes1 warm0.6→0.5997813012575177 across Notes and Reader; Deut26:2→new owned reader→CmdW returns H7225 at0.423728813559322, original10tabs; compactG3439 warm return and BacktoSelectedVerses PASS. Final4dd Mac mounted replacementOFF→ON preserves0.6, while a rule change away discards stale offset (0 on return). Original WordReplacerON restored, Alias active, QA app quit.

Final4dd synthetic phone H7225 contains49passages andMyNotes1; Search round trip retains both with9tabs. Book filter panel opens and shows AllBooks/Genesis3/Exodus2 visually, but option rows are not exposed as AX action targets and pointer attempt did not change filter. Deep occurrence scrolling likewise not accepted through this proxy; do not call filter selection/deep phone scroll tested. No actual touchscreen failure established. Restore H7225Search/KJVA/Genesis3results, portrait/Home/CaptureKeyboardOFF.

Final original Mac3 titles/content and phone2 full rows unchanged; all3 owner hashes/signatures/signing SHA reverified PASS. Proof `lexicon-final-data-signatures.json`. UI startup race: binding final copy before CLI launch completion spawned extra no-argument copy43870. Lock blocked database open before UserDatabase construction; only memory default shown. Exact pid/path/argv verified and only43870 terminated; properQA43915 and owner63734 untouched. Correct QA entry testing then completed. Always await CLI launch completion before getApp, never rely solely on shared bundle ID.

Current old published ad080279 CI47503177765 completed SUCCESS in both jobs; new source publication needs own exact hosted status. Remaining: large Greek/fullscope eviction acceptance, missing-entry/failure Retry native UI, rapid entry alternation, offscreen replacement-rule edits with individual rule same-enabled changes, note revision while entry visible, physical phone deep scroll and real VoiceOver/filter choice actions. Claude-readyCC27 records the independent filter/accessibility matrix. Continuous HANDOFF/CURRENT/owner-ready build notes remain required.

## Filter action follow-up (7d6128f3, in progress)

Explicit native choice buttons now expose title, passage count and selected state; nested list declares contain semantics. Standard OptionButtonStyle already supplies44pt iOS targets, so no unrelated global size change. Selected state uses the standard quiet active fill plus checkmark. Source parse/diff PASS; all3 build and actual Mac/phone choice/reset/warm-scope action acceptance pending. Do not replace the prior missing-action observation with an unverified success claim.

## Filter follow-up actual7d acceptance and role correction

All3owner7d builds/signatures PASS (runner93164terminal0). Actual phone nested Books list now exposes ScrollDown/Up. With correct physical screenshot coordinates (JPEG2200×1600, rendered at half scale), tap Numbers selects it:4of49passages, clear-book chip, warmSearch→Lexicon preservesNumbers. Translated-word beginning selects18of49, survives warm return, MostMatches order selects, clear-word/clear-sort restore49. Earlier pointer misses used half-scale coordinates, so they were a proxy targeting error rather than evidence that app touch selection failed. Individual choices still absent from DeviceHubAX; real VoiceOver remains open.

Mac7d AX labels/counts/selected state appear, but explicit ignored-children element reports unknown role. Follow-up adds isButton trait and requires rebuilt native-role/choice acceptance before publication. Mac popover closed/Alias active/QA quit; phone H7225Search/Home/9tabs and49unfiltered entry restored. No new launch race; explicit CLI launch was awaited and QAargv verified before getApp.

Mac7a role corrected to Button with value3passages, but AX click Genesis did not change49passages. A labeled grouped element needs explicit default-action forwarding; follow-up wires accessibilityAction to the same native Button closure. Do not claim Mac filter action accepted until rebuilt source passes. Phone7d pointer choices/count/warm-return remain verified.

## Final53 acceptance and preserved evidence

Source53b6709c all3ownerbuilds/deep strict signatures PASS (runner85286terminal0). Mac Button role plus explicit default activation now selectsGenesis3of49; Notes round trip retains it, clear-book restores49. Phone7d Numbers4of49/beginning18of49 warm scopes, MostMatches/clear49 accepted. Exact53 single beginning tap selects1 (not a double toggle), clear succeeds and SearchH7225/Genesis3results/9tabs restored. Individual iPhone AX choices remain unenumerated; real VoiceOver and deep entry scroll are open. Correct physical JPEG2200x1600 coordinates resolve prior half-scale pointer misses.

Final filter-final-data-signatures.json verifies all3ownerbinary hashes/signatures/signing SHA afterQA, originalMac3titles/content andphone2fullrows unchanged,10/9tabs. Package tree2bb1b1245d1378bfc181ca1cd057e0abcc70a8f3 equals499-test source. PR22OPEN/base main,23OPEN/base native/m7-export,24draftOPEN/base native/m6-navigation reverified. d086 exact47563609783 completedSUCCESS; successor needs separate result. Notes cache not implemented; CC28 requires committed invalidation across local/folder/import/sync before caching.
