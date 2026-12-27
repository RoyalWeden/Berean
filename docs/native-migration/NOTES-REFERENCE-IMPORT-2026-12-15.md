# Imported Notes reference links — December15

Follow-upfd194fd0 delivers document-wide fragment context and exact Unicode formatting-cache ownership; it supersedes the earlier split-context implementation gap below. [Current evidence and remaining UI breadth](NOTES-REFERENCE-CONTEXT-2026-12-15.md). Do not reimplement the completed context fix.

Source **e4172932** committed. All576sharedtests/138suites and the final actual rich excerpt/Share/Print renderer PASS. All3owner builds/final signatures and actualiOS27runtime tests PASS; primary ready receipt now e4172932. Verification-only0b09c1e3 adds the production parser check to regular iOS tests. Migration ACTIVE.

## Source-audited gap

`MarkdownLiveSpans` renders inline links but does not resolve full, collapsed or shortcut reference links against document definitions. `NoteStrongsLinks` deliberately protects their source from accidental automatic matches, so explicit imported reference-style lexicon citations also disappear from My Notes backlinks. This is presentation/source-derived indexing work; saved note bytes, identities, schema and sync must remain unchanged.

## Rules and bounded plan

Use the [CommonMark reference-link rules](https://spec.commonmark.org/current/#reference-link): case-folded/whitespace-normalized labels, first matching definition, adjacent label brackets, full/collapsed/shortcut forms. Support ordinary single-line definitions and labels initially; do not claim a full Markdown parser. Preserve UTF16 ranges and existing formatting/code/fence/comment/image/wiki exclusions. Resolve only actual uses, so an unused lexicon definition cannot create a backlink. Unknown/malformed references stay literal. Reuse the production spans in both rich editors and derived Strong’s backlinks; no separate backlink-only interpretation.

Seven tests cover forms/UTF16 offsets, first-definition/dedup, protected content, formatted labels, Unicode label folding, adjacent shortcuts, valid angled/escaped parentheses, invalid destinations and inline code vs whole-code boundaries. Initial four tests reproduced ten failures before implementation; final full suite passes. No new UI acceptance claimed. Native CUA remains unavailable. Keep the explicitly owned phone emptyNoteshost and original QA/input state from current HANDOFF.

## Next acceptance

Actual spans/backlink tests, full shared suite, renderer/table harnesses, all3signed builds, actualiOSruntime and exact original QA row/signature checks are complete. When native UI returns, inspect imported rich editor/list/hover/Share/Print, click Scripture/Strong’s/external links, focus/Undo and source-preserving edit paths on Mac/iPhone; cover multiline definitions/titles/nested labels/entities separately. Update paired HANDOFF/CURRENT and CC55. PDF deferred, no Apple voices, production/sync/identities untouched.

Before-fix four tests reproduced ten issues: missing rendered links/backlinks/hidden definitions. Production spans now receive a conservative single-line reference resolver after ordinary block/inline spans, so code/image/wiki/comment protections and formatted label styles remain owned by the existing parser. Final seven tests and full576/138 suite PASS; all3ready apps now e4172932.

Initial four-function after-fix run PASS. A later run was invalidated by a test-file edit during compilation (compiler explicitly refused changed input); it is not acceptance evidence. Final unchanged-file suite/renderer rerun follows. No live job was restarted because of a timeout.


## Renderer follow-up and bounded acceptance

The expanded actual-source renderer reproduced Foundation dropping bold/italic/code within link labels; a standalone Foundation fixture also proved its source-position range omits a closing code backtick. Preview parsing now uses the production label range, reparses only that label, retains the original target and outer intent, and replaces only byte-identical visible text in a disposable attributed preview. Actual rich excerpt, Share, table excerpt, Print, nested link emphasis/code, existing HTML safety and exact reference offsets PASS. Table editing/preview harness PASS. All576tests/138suites pass on final committed source after the code-in-reference-label boundary test (the preceding575-test suite also passed). No UI acceptance inferred.

The preview copy resolves links before block-by-block parsing and removes supported definition metadata; editor ranges still refer to original source. Native Scripture/reference-block splitting can divide document context, so mixed reference-style links across independently rendered verified blocks remain CC55 breadth, alongside multiline/nested-label/entity/reference-image support. This is a bounded single-line implementation, not full CommonMark conformance. Generic existing inline-code label editor styling also needs its own UI audit; the repaired preview formatting does not claim every live-editor nested syntax.

The final renderer contract also verifies the production `NotePresentationDocument` body retains its original Markdown. All3build/signature/runtime/exact original-row proofs PASS and primary receipt promoted to e4172932. Actual UI click/hover/Undo/accessibility remains explicitly unverified while CUA is unavailable.


## Final evidence and safe state

- Seven test functions PASS on actualiOS27 (D50, iPhone17Pro), zero failures/skips, xcresult summary confirmed. Native rendering UI remains unverified.
- `scripts/native/note-inline/check-ios.py --device <isolated booted UUID>` extracts the real production inline parser, links the freshly tested package objects, compiles for their Simulator architecture and runs in that Simulator. It passes inner/outer emphasis, inline code, repeated Unicode links, highlight marks and imported reference/backlink checks. `native:test:ios` runs it after package conformance. The first fixture visibility and coverage-linking setup errors were resolved; they were harness setup failures, not app runtime failures. SDKROOT/profiling stay child-local; the temporary executable/profile are removed. No app install, library open, UI automation or input changes.
- All3owner builds and post-probe strict signatures/hashes/Dev identities/no-cloud-groups/signing SHA PASS. Owner source e4172932; subsequent verification/docs commits change no app source. Primary `owner-ready-artifacts.json`, source-qualified `owner-ready-e4172932.json` and final `owner-ready-notes-reference-final.json` in both clones’ ignored `build/apple/qa-evidence/20261212`.
- Exact original note/tab/session/workspace rows unchanged in both QA stores, both quick_checkOK; no failure triggers/owned recovery files. Mac10originaltabs/John3/QAclosed, phone10includes the explicitly retained owned emptyNoteshost, original9unchanged. Owned idioms remain trashed. Main phone app stopped, Home unverified; no physical install. Last actual CaptureKeyboardOFF14December after all typing, no later input/permission changes. Owner Dev70576 revalidated untouched.
- Logs `notes-reference-{before,initial-after,invalidated-build,full,renderer-foundation-before,renderer,tables,ios,inline-ios}.log`, `notes-reference-ios-summary.json`, exact `notes-reference-data-proof.json`, and `owner-{device,simulator,mac}-e4172932.log`. The earlier source-edit-during-build run is explicitly invalid, not acceptance. The first renderer formatting failure and standalone Foundation fixtures document the defect; final renderer passes. No test failure was hidden by changing an expected golden or saved note.

CC55 is ready, not externally dispatched. Migration ACTIVE; PDF deferred, no Apple voices, no production/sync/schema/identity changes. Retain CC54/53/51/52 and original/native parity work. Update paired HANDOFF/CURRENT continuously before every handover.
