# Document-wide reference context in native Notes — December15

Migration ACTIVE. Source **fd194fd0** committed; all581sharedtests/140suites and actual renderer/table checks PASS. All3owner builds/final signatures, actual iOSruntime and production-parser checks PASS; primary ready receipt promoted to fd194fd0. Verification-only c612eb86 adjusts the parser fixture to native line boundaries. Published4bc hosted49508450340 ended aggregateFAILURE with legacySUCCESS/nativeCANCELLED; no failed steps or failed-step log. Cancellation cause unproven, no green/native test-failure inference. Native CUA remains unavailable. No UI/data/input changes.

## Problem and approach

Notes previews and Print split a document around verified Scripture/dictionary cards. A supported reference-style link can lose its definition when they fall in different fragments, showing Markdown syntax. Reproduce this in the actual Print renderer, not a toy parser. Keep verified block ranges and source coordinates tied to original raw text.

Prepare one immutable document reference context. Render an original UTF16 slice by applying only its wholly contained display edits. Validate external ranges; never apply a partial reference edit or transform original text before computing block offsets. Keep existing raw NoteReferencePreview.segments behavior for source reconstruction, and add an explicit rendered projection for native read-only surfaces. Both platforms share it. No schema, source, sync, identity or default legacy projection changes.

## Required verification

Before/after actual Print proof with CRLF/emoji, links on both sides of a verified Scripture block and the definition elsewhere. Shared prepared-slice invalid/overflow/partial ranges, first-definition ownership, exact untouched default projection and unchanged card ranges/currentness. Rich native preview projection on Mac/iOS via actual modules and production parser. Full shared suite, all3signed owner builds, exact QA row/signature checks before ready receipt promotion. Preserve current owned-phone-host cleanup limitation and original owner Dev process/input. UI/Undo/accessibility/latency remain explicit open gates; generic splits, original/native parity and neural Read Aloud remain unfinished, PDF deferred.


## In-progress evidence

The actual Print harness failed before the fix with raw `[grace]` syntax around the unchanged Scripture block and passes after. New `MarkdownLiveSpans.ReferencePreview` prepares display edits once, validates original UTF16 slices including overflow/surrogate boundaries, and applies only contained edits. Explicit `NoteReferencePreview.renderedSegments` is now used by native read-only preparation; original `segments` retains exact reconstruction behavior. Print uses one whole-document context while preserving original range/cursor calculations. All581sharedtests/140suites PASS, including four context functions and one two-direction formatting-cache test; all3builds/final signatures and actual platform checks PASS. No fresh UI acceptance.


## Unicode source boundaries found during verification

The first580-test run failed two new range assertions: Foundation accepted a UTF16 index inside an emoji, yielding a replacement character or empty text. Added explicit high/low-surrogate boundary checks instead of relying on Range conversion. A separate existing CommonEmphasisCache used canonical String equality for exact UTF16 formatting offsets. The new two-direction composed/decomposed regression reproduced three issues, including out-of-range cached spans and corrupted plain-text extraction. Cache keys now use exact UTF8 Data; original bounded eviction/count/lock behavior remains. No stored text normalization or rewriting. This is a demonstrated formatting/source-ownership defect, not a claim that an earlier physical crash is resolved.


## Runtime verification milestone

All3owner builds/signatures/Dev IDs/no-cloud-groups/signing SHA PASS on fd194fd0. iOS xcresult confirms15functions/16expandedcases PASS, zero failures/skips: context4, exact-source cache1(two arguments), imported links7 and raw card projection3. The initially expected larger count was corrected by inspecting actual test names; the three corpus-verification functions belong to a separate suite, subsequently passed explicitly (3functions/3cases, zero failures/skips). No missing test was assumed to have run. A standalone parser fixture initially passed an entire CRLF document into the per-line inline parser; corrected the test input to the real block renderer’s line boundaries. Actual iOS production parser now PASS for rich fragments around cards, original block ranges/currentness, and prior inner/outer emphasis/code/Unicode/highlight/imported cases. This test-input adjustment changes no app code. Native UI remains unverified.


## Final readiness and evidence

Actual iOS27 runtime totals across two xcresults:15functions/16expandedcases and3corpus-verification functions/3cases;18functions/19cases PASS, zero failures/skips. No unselected test was assumed to run. Expanded production-parser check passes at actual paragraph/table-cell line boundaries. All581sharedtests/140suites and actual renderer/table checks PASS. Strict signatures/hashes/Dev IDs/no-cloud-groups/signing SHA rechecked after runtime checks; unchanged original full note/tab/session/workspace rows in both QA stores, both quick_checkOK, no triggers/owned recovery files. Mac10originaltabs/John3/QAclosed, phone10includes only the documented owned emptyNoteshost plus original9. No new persisted fixtures, input/permission changes or physical installation. Owner70576 revalidated untouched. Home/input limits remain as in current HANDOFF; no UI acceptance inferred.

Ignored evidence `build/apple/qa-evidence/20261212`: `notes-reference-context-{before,range-before,cache-before,full,renderer,tables,ios,corpus-ios,parser-ios}.log`, `notes-reference-context-ios-summary.json` and `notes-reference-context-corpus-ios-summary.json` plus full test-name tree, `notes-reference-context-data-proof.json`, `owner-{device,simulator,mac}-fd194fd0.log`, `owner-ready-fd194fd0.json`, final `owner-ready-reference-context-final.json` and primary `owner-ready-artifacts.json`. Revalidate current products/source before use. The deliberately failing before-fix assertions and test-input corrections are evidence, not app/physical crash reports.

CC56 remains ready, not externally dispatched. Generic split integration is separately CC57/TAB-SPLIT-DESIGN; this slice does not implement that feature. Keep all remaining parity work active and update paired checkpoints continuously. No saved text normalization, legacy raw-projection changes, schema/sync/identity changes, Apple voices, PDF work, usage resets or external Claude messages.
