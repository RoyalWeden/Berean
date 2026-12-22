# Current native migration checkpoint

**Migration ACTIVE.** December 21 · Signed source `43e54409` verified in ~/Berean-native. Quit the running Dev Mac app before opening the new one. No physical phone install.

**Latest.** Mac sidebar pin and order changes preview during drag and save only on drop. The AppKit helper passed 896 moves. An isolated SwiftUI fixture showed both preview types and restored order on cancel. The automation ended drags as cancellations, so a real mouse release in the full app remains unverified. The commit path passed isolated direct checks. Read [CC66 evidence](INTERACTION-AUDIT-2026-12-21.md) and [split design](TAB-SPLIT-DESIGN.md).

**Safe state.** Signed Mac, iPhone and simulator apps verified including the declared tab type, URL scheme, identities, icon variants and unchanged signing settings. CC65 package source unchanged since 599 Release and 20 simulator tests. Original isolated QA rows unchanged, simulator shut down, no input settings changed. No production or sync changes. Receipt in build/apple/qa-evidence/20261212/owner-ready-artifacts.json.

**Next.** Codex owns CC57 first-responder protection, focused commands and window-level drag scope. No page split UI yet. Claude can independently verify real Mac row release and cancellation, grouped and pinned rows and the CC61–64 visual cases. Keep copy/Back crash investigation, gesture checks and neural Read Aloud open. PDF deferred. Check current CI, keep PR24 draft, owner alone merges 22 → 23 after retarget and green → 24. All workers continually refresh HANDOFF and CURRENT-STATE, verify ready builds and restore input before stopping.

Start at [HANDOFF](HANDOFF.md), then [AI-CONTINUITY](AI-CONTINUITY.md), [OWNER-PRINCIPLES](OWNER-PRINCIPLES.md), [DOCUMENTATION-MAP](DOCUMENTATION-MAP.md), [AI-WORK-QUEUE](AI-WORK-QUEUE.md). Evidence in ignored `build/apple/qa-evidence/20261212`: `owner-ready-artifacts.json`, `owner-ready-55a85b72.json`, source-qualified build logs, `notes-card-full.log`, `notes-card-{mac,phone}-{before,final-data}.json` and owned fixture ledger. Revalidate live processes, artifacts/Git/CI before resuming.
