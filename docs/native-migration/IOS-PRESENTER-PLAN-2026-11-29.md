# iPhone Presenter — implementation packet

## Owner requirement and current evidence

The owner asked for easy Presenter/Study Trail/Messages access on both native platforms. Mac has the bottom-sidebar Presenter action; iPhone More directly opens Study Trail and Messages. iPhone has no Presenter destination or launch path. IOSRootView's utility section has only those two actions; shared commands gate Presenter to Mac; legacy Capacitor openViewerWindow/closeViewerWindow/isViewerWindowOpen return false. U07's legacy Mac-only label does **not** supersede the owner's broader mobile request. Do not add a button that does nothing or call this feature delivered by a menu change.

## Recommended first deliverable

Implement a read-only full-screen phone Presenter preview for Scripture and Notes, then expose a first-level More action beside Study Trail/Messages. Use an iOS-local presentation owner/snapshot and a real supported-content gate. Present the current edition/passage/selection or rich note without creating a tab/workspace, writing a new reader visit, or changing the study tab's scroll position. Keep controls minimal: a clear dismissal, readable text scale and Pause/Follow state if following is implemented; use existing glass/control conventions. Inject AppModel explicitly into separately hosted UI and retain canonical reference/rendering behavior. Preserve note formatting and code fonts; no unsolicited image/network fetch. Unsupported/empty contexts need an honest disabled action or useful native empty state.

Full-screen phone preview and an external audience display are separate capabilities. Start with the preview; external-display connection/disconnection and independent audience routing need a later, hardware-verified slice. iOS Compare is not a live Presenter source today (its publication is Mac-only); do not silently advertise Compare support until a valid iOS projection exists. Mac's current selected-column Compare projection is intentional; full legacy multi-column mirroring remains open separately.

## Integration boundaries and verification

Start with IOSRootView.swift's More menu and existing route/cover ownership (`bereanExternalRoute` cleanup, competing app notices), AppModel Presenter data and Mac PresenterView's immutable source guards; consult PRESENTER-REFINEMENT-2026-11-21.md. Reuse shared rendering/projection models where appropriate while keeping AppKit/window APIs out of iOS. No schema, sync, identity, production library, signing/provisioning or Apple-voice changes.

Verify real synthetic E666 UI: Scripture and rich note launch, Done/system dismissal returns to the same tab/position, unsupported/empty tab, repeated open/close, background/foreground, route/cover overlap and changed source/edition. Test stale snapshot rejection; large text/VoiceOver and external display need honest separate acceptance. Build Mac, Simulator and signed device; preserve owner-ready build receipt and both current checkpoints. This is a ready Claude/Codex packet, not externally dispatched and not an approval request.
