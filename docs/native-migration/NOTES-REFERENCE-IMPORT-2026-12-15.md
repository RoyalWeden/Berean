# Imported Notes reference links — December15

Source **e4172932** committed. All576sharedtests/138suites and the final actual rich excerpt/Share/Print renderer PASS. Fresh all3owner builds and actualiOS27runtime tests running; primary ready receipt remains9b543ccc until reconciliation. Migration ACTIVE.

## Source-audited gap

`MarkdownLiveSpans` renders inline links but does not resolve full, collapsed or shortcut reference links against document definitions. `NoteStrongsLinks` deliberately protects their source from accidental automatic matches, so explicit imported reference-style lexicon citations also disappear from My Notes backlinks. This is presentation/source-derived indexing work; saved note bytes, identities, schema and sync must remain unchanged.

## Rules and bounded plan

Use the [CommonMark reference-link rules](https://spec.commonmark.org/current/#reference-link): case-folded/whitespace-normalized labels, first matching definition, adjacent label brackets, full/collapsed/shortcut forms. Support ordinary single-line definitions and labels initially; do not claim a full Markdown parser. Preserve UTF16 ranges and existing formatting/code/fence/comment/image/wiki exclusions. Resolve only actual uses, so an unused lexicon definition cannot create a backlink. Unknown/malformed references stay literal. Reuse the production spans in both rich editors and derived Strong’s backlinks; no separate backlink-only interpretation.

Seven tests cover forms/UTF16 offsets, first-definition/dedup, protected content, formatted labels, Unicode label folding, adjacent shortcuts, valid angled/escaped parentheses, invalid destinations and inline code vs whole-code boundaries. Initial four tests reproduced ten failures before implementation; final full suite passes. No new UI acceptance claimed. Native CUA remains unavailable. Keep the explicitly owned phone emptyNoteshost and original QA/input state from current HANDOFF.

## Next acceptance

Run actual spans/backlink tests, full shared suite, production renderer harness, all3signed builds and actualiOSSQLite; record results and promote receipt only after exact original QA row/signature checks. When native UI returns, inspect imported rich editor/list/hover/Share/Print, click Scripture/Strong’s/external links, focus/Undo and source-preserving edit paths on Mac/iPhone; cover multiline definitions/titles/nested labels/entities separately. Update paired HANDOFF/CURRENT and CC55. PDF deferred, no Apple voices, production/sync/identities untouched.

Before-fix four tests reproduced ten issues: missing rendered links/backlinks/hidden definitions. Production spans now receive a conservative single-line reference resolver after ordinary block/inline spans, so code/image/wiki/comment protections and formatted label styles remain owned by the existing parser. After tests compiling; current ready apps remain9b543ccc.

Initial four-function after-fix run PASS. A later run was invalidated by a test-file edit during compilation (compiler explicitly refused changed input); it is not acceptance evidence. Final unchanged-file suite/renderer rerun follows. No live job was restarted because of a timeout.


## Renderer follow-up and bounded acceptance

The expanded actual-source renderer reproduced Foundation dropping bold/italic/code within link labels; a standalone Foundation fixture also proved its source-position range omits a closing code backtick. Preview parsing now uses the production label range, reparses only that label, retains the original target and outer intent, and replaces only byte-identical visible text in a disposable attributed preview. Actual rich excerpt, Share, table excerpt, Print, nested link emphasis/code, existing HTML safety and exact reference offsets PASS. Table editing/preview harness PASS. All576tests/138suites pass on final committed source after the code-in-reference-label boundary test (the preceding575-test suite also passed). No UI acceptance inferred.

The preview copy resolves links before block-by-block parsing and removes supported definition metadata; editor ranges still refer to original source. Native Scripture/reference-block splitting can divide document context, so mixed reference-style links across independently rendered verified blocks remain CC55 breadth, alongside multiline/nested-label/entity/reference-image support. This is a bounded single-line implementation, not full CommonMark conformance. Generic existing inline-code label editor styling also needs its own UI audit; the repaired preview formatting does not claim every live-editor nested syntax.

The final renderer contract also verifies the production `NotePresentationDocument` body retains its original Markdown. Build/signature/runtime/data proof pending; current owner products must not be marked ready from compilation alone. Actual UI click/hover/Undo/accessibility remains explicitly unverified while CUA is unavailable.
