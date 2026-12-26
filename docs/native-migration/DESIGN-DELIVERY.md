# Approved design implementation

December 26 · CC73. The owner explicitly approved all four groups in the [review](DESIGN-REVIEW-2026-12-26.md). The review is the rationale. Use this log for implementation status, and the [coverage inventory](DESIGN-SURFACES.md) to separate code from observed behavior. Always read the current [handoff](HANDOFF.md) first. The product remains voice-only for AI and PDF expansion is deferred. No production library or sync changes. Keep every draft safe. Never merge or force push.

## Acceptance goals

1. **Reading and return.** Same-tab visits by default. Preserve meaningful source title, edition, result position, range, inspector, draft and caret. Explicitly creating, pairing, switching and holding documents remain separate actions. Do not silently prune tabs.
2. **Mac study.** Expose reading, following study tools, comparison and writing beside a source. Keep advanced layouts and keyboard commands. Give Presenter an independent, predictable audience viewport with operator controls.
3. **Phone study.** A reachable contextual row with Go in the middle, source-aware study sheet, meaningful dense tabs, legible reading edges, anchored gestures and keyboard-safe controls.
4. **Research tools.** Precise match emphasis, visible query mode, simpler scope, source-aware word study and Compare, easier continuation in Notes, linked local tools and useful settings.

## Starting state

56bb3798 clean. Draft PR 24 still based on native/m6-navigation. Signed source eaf1a17a. QA only on the dedicated 904F2193 simulator or a named Mac QA profile. The owner's own development process is separate and must remain untouched. Record fresh test evidence and limitations per group. Do not infer acceptance from an earlier check.

## Delivery and device discovery

The owner requested installing the native Mac app alongside the original and more reliable iPhone discovery before further design work. ea1d267d added a signed staging and swap installer for the exact native identity. Installed eaf1a17a in Applications and verified separate production and development identifiers, signature and a repeated no-op. Original app unchanged. f4f73211 replaces a fragile table match with structured device checks, bounded retry and explicit target revalidation. Live Xcode listed a physical paired phone as available on the network while the CoreDevice tunnel was disconnected. The new --check found it twice, including in ~/Berean-native. Ten offline cases passed. No device installation, provisioning or launch. Future builds must refresh Applications too.
