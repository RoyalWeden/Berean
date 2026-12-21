# Current native migration checkpoint

**Migration ACTIVE.** December 21 · Ready source `e7721b35`. Signed Mac, iPhone and simulator builds verified in ~/Berean-native. See [CC62 evidence](INTERACTION-AUDIT-2026-12-21.md) for remaining checks.

**Latest.** Regular Mac Scripture Presenter now blends to the chapter end, mirrors selected text and offers a pin. The workspace list uses one row per item. iPhone Find leaves verse actions visible. Both apps have light and dark book icons. Six standalone checks and an offscreen AppKit pin test passed. Simulator verified multi-selection, Find and menu use. Software keyboard, live Mac Presenter motion and physical phone remain unverified.

**Safe state.** Both isolated QA libraries match original rows. Ten Mac tabs, nine phone tabs. Simulator Home verified, capture off, shutdown. Existing owner Dev instance left running, quit it manually before opening the new build. No physical install, production data, signing config or sync changes. Signed receipt in build/apple/qa-evidence/20261212/owner-ready-artifacts.json. Avoid intermediate 5363c74f and 56ef7e24.

**Next.** Read the interaction audit, AI-WORK-QUEUE and TAB-SPLIT-DESIGN. Codex continues CC57 command ownership, tag routing and inspector visit checks. Claude can independently check the CC61–62 visual matrices. Preserve CC51–60, copy/Back crash investigation, gesture timing and neural Read Aloud. PDF deferred. Verify CI at the current head. Owner alone merges 22 → 23 after retarget and green → 24. Keep PR24 draft. All workers must continually update HANDOFF and CURRENT-STATE, verify owner builds and restore any input changes.

Start at [HANDOFF](HANDOFF.md), then [AI-CONTINUITY](AI-CONTINUITY.md), [OWNER-PRINCIPLES](OWNER-PRINCIPLES.md), [DOCUMENTATION-MAP](DOCUMENTATION-MAP.md), [AI-WORK-QUEUE](AI-WORK-QUEUE.md). Evidence in ignored `build/apple/qa-evidence/20261212`: `owner-ready-artifacts.json`, `owner-ready-55a85b72.json`, source-qualified build logs, `notes-card-full.log`, `notes-card-{mac,phone}-{before,final-data}.json` and owned fixture ledger. Revalidate live processes, artifacts/Git/CI before resuming.
