# Document-wide reference context in native Notes — December15

Migration ACTIVE. Source **fd194fd0** committed; all581sharedtests/140suites and actual renderer/table checks PASS. Fresh all3owner builds and platform runtime tests running; primary ready receipt remains e4172932 pending final reconciliation. Exact latest published4bc hosted49508450340 was QUEUED at startup; no green inference. Native CUA remains unavailable. No UI/data/input changes.

## Problem and approach

Notes previews and Print split a document around verified Scripture/dictionary cards. A supported reference-style link can lose its definition when they fall in different fragments, showing Markdown syntax. Reproduce this in the actual Print renderer, not a toy parser. Keep verified block ranges and source coordinates tied to original raw text.

Prepare one immutable document reference context. Render an original UTF16 slice by applying only its wholly contained display edits. Validate external ranges; never apply a partial reference edit or transform original text before computing block offsets. Keep existing raw NoteReferencePreview.segments behavior for source reconstruction, and add an explicit rendered projection for native read-only surfaces. Both platforms share it. No schema, source, sync, identity or default legacy projection changes.

## Required verification

Before/after actual Print proof with CRLF/emoji, links on both sides of a verified Scripture block and the definition elsewhere. Shared prepared-slice invalid/overflow/partial ranges, first-definition ownership, exact untouched default projection and unchanged card ranges/currentness. Rich native preview projection on Mac/iOS via actual modules and production parser. Full shared suite, all3signed owner builds, exact QA row/signature checks before ready receipt promotion. Preserve current owned-phone-host cleanup limitation and original owner Dev process/input. UI/Undo/accessibility/latency remain explicit open gates; generic splits, original/native parity and neural Read Aloud remain unfinished, PDF deferred.


## In-progress evidence

The actual Print harness failed before the fix with raw `[grace]` syntax around the unchanged Scripture block and passes after. New `MarkdownLiveSpans.ReferencePreview` prepares display edits once, validates original UTF16 slices including overflow/surrogate boundaries, and applies only contained edits. Explicit `NoteReferencePreview.renderedSegments` is now used by native read-only preparation; original `segments` retains exact reconstruction behavior. Print uses one whole-document context while preserving original range/cursor calculations. All581sharedtests/140suites PASS, including four context functions and one two-direction formatting-cache test; app builds/platform tests running. No fresh UI acceptance.


## Unicode source boundaries found during verification

The first580-test run failed two new range assertions: Foundation accepted a UTF16 index inside an emoji, yielding a replacement character or empty text. Added explicit high/low-surrogate boundary checks instead of relying on Range conversion. A separate existing CommonEmphasisCache used canonical String equality for exact UTF16 formatting offsets. The new two-direction composed/decomposed regression reproduced three issues, including out-of-range cached spans and corrupted plain-text extraction. Cache keys now use exact UTF8 Data; original bounded eviction/count/lock behavior remains. No stored text normalization or rewriting. This is a demonstrated formatting/source-ownership defect, not a claim that an earlier physical crash is resolved.
