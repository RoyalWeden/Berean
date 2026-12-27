# Berean Native Migration — Handoff and single starting point

**December 26 · CC74 · All four design directions approved.** Read the [design review](DESIGN-REVIEW-2026-12-26.md) and [surface inventory](DESIGN-SURFACES.md). The interactive HTML with 36 isolated QA screenshots and 7 sample scenes lives at `/Users/roywe/Documents/ChatGPT/Berean/Berean-Design-Review.html` on this Mac. The browser blocked local-file previews. Logic checks passed, visual fidelity of the HTML is unverified. The owner said “go ahead with all 4”. Implement reading and return, Mac study, phone study and research tools. [Implementation log](DESIGN-DELIVERY.md). Keep every previous data and review guard. No separate Goal.

**Development builds.** `1b22126a` is signed for Mac, iPhone and simulator in `~/Berean-native`. All three identities, signatures, cloud isolation and light/dark icons passed. The Mac installer found Native Dev open. The paired phone was unavailable. Neither physical install changed. Use the [build receipt and commands](INSTALL-READY-HANDOFF.md). Rebuild for the newer commits.

**What changed.** Notes lists and Trash avoid loading entire libraries into memory. Deep search, editor, sharing and export still resolve the complete note. The latest request is a natural, deep male KJV delivery. Keep Baritone first for listening tests, preserve original choices and keep all Apple speech and nonvoice AI out. See [Read Aloud](READALOUD-LISTENING-2026-12-26.md).

**Verification and next steps.** 683 Swift tests passed. Both apps found the distant note and produced all 57,282 bytes for sharing. The separate native audio test rendered the deep preset and Psalm 23. Next build the live player, verify chapter joins, long-run memory and interruption handling. Physical-device testing, voice licensing and blind listening remain open. [Details](DESIGN-DELIVERY.md).

**Continuation rule for every AI.** Update both checkpoint headers, task owners, evidence, issues and decisions continuously. Never assume a route in Swift was exercised. See [checklist](COMPLETION-CHECKLIST.md) and [queue](AI-WORK-QUEUE.md). Keep isolated QA, restore input and selection, leave verified signed builds and give both launch commands at every handoff. No production data, sync, identity, keyboard capture or signing changes. No AI except voice, no Apple voice fallback, retain old messages, PDF expansion deferred. Check CI. No merge, retarget or ready action. Owner sequence 22 → retarget and green 23 → 24.

Previous checkpoints are [archived verbatim](CHECKPOINT-PREFIX-HISTORY-2026-12-11.md). Read historical material only as needed.

<!-- AI CONTINUITY START -->
## How every AI must use this document

**Use the native worktree’s absolute handoff path.** The owner’s long-lived Claude process can start in `/Users/roywe/Berean` on legacy `main`. That checkout’s relative HANDOFF still contains the historical November8/PR19 checkpoint. For native work, read `/Users/roywe/Berean-native/docs/native-migration/HANDOFF.md` (or the current Codex clone’s equivalent), then verify live state. Do not follow the old main-checkout merge instructions or update main merely to align documents.

The owner may tell Claude Code, Codex or another AI only **“Read HANDOFF.md and continue.”** This file must point to everything necessary to resume safely. It is not merely a historical transcript.

1. Read the compact current checkpoint above and [CURRENT-STATE](CURRENT-STATE.md), then verify live Git/PR/checks and the actual app/library before changing anything. Preserve newer dirty work and owner state.
2. Read [AI-CONTINUITY](AI-CONTINUITY.md) for startup, required continuous notes, handover/data/review rules, and [OWNER-PRINCIPLES](OWNER-PRINCIPLES.md) for current UX/workflow decisions. Latest direct owner instructions supersede older preferences; record those changes.
3. Use [DOCUMENTATION-MAP](DOCUMENTATION-MAP.md) to find the relevant specification, execution playbook, audits, feature list, queue and focused evidence. Read the latest detailed entry for the task; search older history only when needed.
4. Implement and verify the next ready item in [TASKS](TASKS.md)/[FOLLOWUP](FOLLOWUP-2026-11-19.md). Keep original compatibility, both native platforms and review/data guards. Documentation is required support, not a substitute for actual work.
5. **Continuously update notes as you work**, especially after new owner steering, decisions, commits, verification/failures and before usage/context/AI handover. Update CURRENT-STATE and this current checkpoint; put detailed evidence in a focused document/dated entry. Update parity/issues/decisions/changelog as relevant. Do not leave another AI to guess what was tested, what is dirty, what data was touched or what to do next.

6. **A historical append alone is insufficient.** Claude Code, Codex and every successor must update this top current checkpoint **and** CURRENT-STATE together after substantial implementation/verification milestones, then reconcile both before every final reply, pause or handover. Use the [required reconciliation checklist](AI-CONTINUITY.md#checkpoint-reconciliation-before-every-handover). Keep recording work while it happens; do not leave an earlier AI's source/runtime summary presented as current beneath a newer historical log.

7. **Prepare an install-ready build before every usage handoff.** Follow the [install-ready checklist](INSTALL-READY-HANDOFF.md) in `/Users/roywe/Berean-native`, record verification for Mac and iPhone in both current checkpoints, and end with simple Terminal commands for both.

Do not assume a static “running” label proves a live worker; check the process/job. Do not reset work or restart live checks because a poll timed out. Do not mark the migration complete for a single checkpoint. If only part of a feature is verified, keep the rest explicitly open.

The former mixed current-summary block has been [archived verbatim](CHECKPOINT-HISTORY-2026-11-19.md). Archived app paths, process IDs, UI states and CI results are dated evidence, not instructions to undo newer work.
<!-- AI CONTINUITY END -->

## Finding older decisions

- Start with the latest [design and verification log](DESIGN-DELIVERY.md) and [decision log](DECISIONS.md). Read the most recent matching entry for the feature you are changing.
- Search the [earlier implementation log](HANDOFF-HISTORY-2026-12-26.md) for a specific regression, test name or commit. The previous checkpoints and full November history are preserved there.
- Continue updating this header and [CURRENT-STATE](CURRENT-STATE.md) together. Put detailed evidence in the relevant log so a new working session can start here quickly.
