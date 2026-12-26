# Measured Presenter audience coverage — December 3

## Scope and implementation

Goal remains ACTIVE. Prior goal turn made actual reader/Presenter/search changes and verified owner-ready builds; classified as progress. Latest owner UX steering and native cursor policy still govern; do not reinstate blanket pointing hands. Stay-within-limits remains disabled and no usage reset/replacement-agent bypass is permitted.

Source1c89eada adds real audience coverage to the normal Mac reader and Compare panes. Presenter measures visible first/last verse-relative edges in its own layout, coalesces reports every50ms, and publishes only ephemeral identity-scoped geometry. This is independent of source selections and raw pixel offsets. It clears when hidden/loading/closed. Paused output keeps its source and gets an amber rather than neutral outline.

Normal reader projects edges through actual TextKit line bounds without reformatting chapter text. Compare projects each mounted row's portion, joins only safe same-column regions, and clips to its actual reading viewport. Stable column UUIDs identify the audience column even if duplicate editions reorder; no outline is guessed for a legacy column without an identity. Stacked panes must avoid painting through other editions. The dependency lives in a small Compare overlay rather than rebuilding every Compare row on each audience measurement.

## Verification checkpoint

Pure scripts/native/presenter-coverage/main.swift harness PASS: partial first/last verses, independent source wrapping, sparse verseIDs, lazy interior rows, gaps, missing endpoint/empty/invalid geometry. It is wired into native CI's AppKit regression step. First test incorrectly demanded subpixel equality after deliberate1/256edge quantization; corrected the test tolerance to the explicit quantization bound, retained exact checks where appropriate. No product geometry change to satisfy that expectation.

Owner checkout clean/fast-forwarded1c89eada. Sequential three-target build runner36516: /private/tmp/berean-presenter-coverage-owner-builds-20261203.py. Results pending. Runtime acceptance is NOT established yet.

## Required actual checks

- Normal reader vs audience at different font/window sizes; outline follows audience manual scroll without dragging source or creating history.
- Pause/Resume, blank/show, close; source tab/passage switch and return; no stale outline on unrelated tabs.
- Compare aligned and independent/stacked, mixed editions, selection actions, column reorder/duplicate edition identity; clipped coverage does not paint headers/neighbors.
- No regression to saved viewport/selection or native scroll smoothness; physical momentum still needs actual hardware acceptance.
- Verify all three builds/signatures and final owner receipts before handoff. Keep HANDOFF/CURRENT top entries synchronized; do not treat older pending labels as live workers.

## Actual Mac checks at1c89eada

Normal John3 source remains at scrollbar0.615466 while audience manual scroll0.391711→0.506908 moves neutral outline from verses13–16 to actual partial16–20. Pause changes to faint amber without shifting source; Hide clears it. Compare independent and synchronized views keep coverage in the audience edition only, below headers. While paused, SwapColumns moves the amber outline with LXX to the other side, leaving KJVA untouched; original order restored and SyncScrolling restoredON. Presenter closed; Alias restored and QA quit. No note edits.

CCA9ca46 captures the rendered source value for delayed callbacks and rejects measurements during loading or for a replaced source, preventing stale queued geometry from being relabelled after a tab change.0f0e89c1 moves Compare selection bounds to the complete logical row (gutter+body), avoiding duplicate inner/outer anchors and including verse numbers in grouped outlines. Actual earlier UI reproduced number10outside the blue dashed rectangle; final UI checks pending. Three-target runner35051 at0f0e89c1 active, /private/tmp/berean-presenter-coverage-final-owner-builds-20261203.py.1c89 all3builds/signaturesPASS. Original cursor policy and selected actions unchanged.

## Final0f0 visual check and discovered lexicon regression

Actual0f0Mac synchronized Compare retains KJVA10–11 as one rounded dashed group including BOTH verse numbers; text continues behind the floating action bar. Final source change John3→H7225 clears Scripture coverage, Presenter shows its matching lexicon snapshot. During this check, full H7225 Lexicon tab collapsed into a narrow strip. This reproduces a feedback regression in cbf70's earlier wrapping constraint (sidepanelG2316 alone did not expose it).793f5644 replaces mutable self-measurement with a parent GeometryReader's synchronous finite width, retaining wrapping while preventing width-collapse feedback. Owner3-target runner99308 pending, /private/tmp/berean-coverage-lexicon-owner-builds-20261203.py. Do not claim final lexicon acceptance until checked in both full tab and inspector.

Observed selection persistence gap to investigate separately: picker-saved KJVA10–11 reappeared after cold launch even though previous warm Compare UI had selected LXX10. Manual selection may be transient while picker metadata persists; inspect/reproduce before changing stored selection/history. No original notes changed. QA restored Alias and quit; CompareSyncScrollingON and original LXX/KJVA order restored.

## Final implementation/acceptance and handover boundary

793f5644 all three owner builds and strict/deep signatures PASS, unchanged Signing.xcconfig SHA and Dev IDs/no cloud groups. Runner99308terminal0; `/private/tmp/berean-coverage-lexicon-owner-builds-20261203.json`. Root ignored ready receipt `build/apple/qa-evidence/20261203/owner-ready-artifacts.json` is source793. Owner receipt is older until copying is authorized; actual owner apps/source are793. No physical installation.

793actual Mac: full H7225 entry renders across the available tab (no narrow-strip collapse), derivation link and occurrence highlights remain visible; compact G2316 definition/linked derivation wraps within the study panel.793actual phone: full H7225 headword/gloss/definition/BDB/occurrences render in portrait and landscape; restored portrait/H7225Search/KJVA/Genesis3results/Home/CaptureKeyboardOFF.0f0actual phone Compare: tap BODY text of73 deselects, tap again reselects; adjacent71–73 group remains clipped to pane and includes numbers. Normal UITextView touch/momentum still inaccessible through proxy, so do not infer acceptance there. Direct Simulator app lookup was invalid; no alternative UI-control bypass.

Existing background rendering/tooltips, tap intent/selection adjacency/reflow, Compare scope/geometry/retention and chapter pull harnesses all PASS after new geometry helper. New coverage harness PASS. Original phone2note full rows and Mac3note contents match baseline, `/private/tmp/berean-presenter-coverage-data-20261203.json`. QA Mac quit with Alias, original column order and SyncScrollingON; existing owned phone rich note retained and identified in prior report.

Published7dfd0f1b exact hosted47232970084 completed SUCCESS for Native Swift and full legacy job. Authoritative gh run view result obtained. Downloading terminal logs was rejected BEFORE execution: automatic approval review itself hit a usage limit, not an unsafe-action decision. Do not retry through another tool, reset, or replacement worker. New app commits1c89eada,cca9ca46,0f0e89c1,793f5644 remain local and are built/visually checked as scoped above; no hosted result exists for them. Further external publishing and owner docs/receipt synchronization require the approval service. Local root docs and commits are unaffected work and completed here.

Next permitted handover steps: preserve both clean branches/signing, fast-forward owner to final root documentation commit, copy latest ignored ready receipt, publish github/native/reader-notes (PR24 remains draft/base native/m6-navigation), track exact new head CI to terminal. Never borrow7dfgreen for newer code. Then complete duplicate-edition/stacked/drag/zoom coverage matrix, investigate manual-vs-picker Compare selection persistence, actual short-page gestures/phone native selection, odd picker labels and broader Notes/VoiceOver/parity queue. Broad goal remains ACTIVE; no completion or user-requested pause claim.
