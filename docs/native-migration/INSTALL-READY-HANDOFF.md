# Native install-ready handoff

**December 26 · CC74u.** `1b22126a` in `~/Berean-native` built for iPhone hardware, Mac and simulator. Passed deep signature, dev bundle IDs, absent cloud/shared-group entitlements and both icon checks. Build logs, `builds-1b22126a.json` and `owner-ready-1b22126a.json` are in `build/apple/qa-evidence/20261212`. The Applications development app was still running, so the installer stopped before updating it. No reachable physical phone. Last verified physical installs remain `245afc3f`. Quitting an open owner app is the owner's decision. Rebuild after changing signed sources. [Evidence](DESIGN-DELIVERY.md).

**December 26 · CC74s.** `568f9ec9` in `~/Berean-native` built for iPhone hardware, Mac and simulator. Passed deep signature, dev bundle IDs, absent cloud/shared-group entitlements and both icon checks. Build logs, `builds-568f9ec9.json` and `owner-ready-568f9ec9.json` are in `build/apple/qa-evidence/20261212`. The Applications development app was still running, so the installer stopped before updating it. No reachable physical phone. Last verified physical installs remain `245afc3f`. Quitting an open owner app is the owner's decision. Rebuild after changing signed sources. [Evidence](DESIGN-DELIVERY.md).

**December 26 · CC74r.** `568f9ec9` in `~/Berean-native` built for iPhone hardware, Mac and simulator. Passed deep signature, dev bundle IDs, absent cloud/shared-group entitlements and both icon checks. Build logs, `builds-568f9ec9.json` and `owner-ready-568f9ec9.json` are in `build/apple/qa-evidence/20261212`. The Applications development app was still running, so the installer stopped before updating it. No reachable physical phone. Last verified physical installs remain `245afc3f`. Quitting an open owner app is the owner's decision. Rebuild after changing signed sources. [Evidence](DESIGN-DELIVERY.md).

**December 26 · CC74q.** `457f14d8` in `~/Berean-native` built for iPhone hardware, Mac and simulator. Passed deep signature, dev bundle IDs, absent cloud/shared-group entitlements and both icon checks. Build logs, `builds-457f14d8.json` and `owner-ready-457f14d8.json` are in `build/apple/qa-evidence/20261212`. The Applications development app was still running, so the installer stopped before updating it. No reachable physical phone. Last verified physical installs remain `245afc3f`. Quitting an open owner app is the owner's decision. Rebuild after changing signed sources. [Evidence](DESIGN-DELIVERY.md).

**December 26 · CC74o.** Signed `a1acfd5b` in `~/Berean-native` for all three destinations. Verified both icon appearances, development IDs and private library isolation. The installer protected the open Mac copy and the paired iPhone check found no reachable device. The last verified physical installs were `245afc3f`. Repeat the checks and refresh receipts after advancing the owner checkout. Never deploy a study test host. [Evidence](DESIGN-DELIVERY.md).

**December 26 · CC74m.** Signed `847b5ca1` in ~/Berean-native for device, Mac and simulator. Checked identities, icons and absence of cloud and shared-group entitlements. Built receipts are in build/apple/qa-evidence/20261212. The Applications development process is open. No quit, no swap. No reachable phone from `npm run native:ios:device -- --check`. Last physical launch and Applications version remain `245afc3f`. Save and quit Native Dev, then use `npm run native:mac:install -- --built`. Use `npm run native:ios:device` when unlocked and connected. [Evidence](DESIGN-DELIVERY.md).

**December 26 · CC73k.** Signed source `245afc3f` for Mac, iPhone and simulator in `~/Berean-native`. The owner’s iPhone received Native Dev and launched successfully. The same process was present 27 and 73 seconds later. No physical UI walkthrough. No need to reinstall. The Mac updater left the running `eaf1a17a` copy in place. After the owner saves and quits Berean Native Dev, run `cd ~/Berean-native`, `npm run native:mac:install -- --built` and `open "/Applications/Berean Native Dev.app"`. Keep `/Applications/Berean.app` separate. For future iPhone updates use `npm run native:ios:device -- --check` to check detection and `npm run native:ios:device` to install with permission. [Evidence and scope](DESIGN-DELIVERY.md).

**December 26 · CC73j.** Signed source `246eab34` for Mac, iPhone and simulator in `~/Berean-native`. Development identities, signatures, cloud isolation and both icons verified. The Applications copy is on eaf1a17a. It was in use, so the updater stopped safely. Never close the owner’s window or replace a running bundle. After it quits run `npm run native:mac:install -- --built`, then `open "/Applications/Berean Native Dev.app"`. Keep `/Applications/Berean.app`. For iPhone use `npm run native:ios:device -- --check` to check detection only, then `npm run native:ios:device` when the owner wants installation. No physical install. [Evidence and scope](DESIGN-DELIVERY.md).

**December 26 · CC73i.** Signed source `82aefc75` for Mac, iPhone and simulator in `~/Berean-native`. Development identities, signatures, cloud isolation and both icons verified. The Applications copy is on eaf1a17a. It was in use, so the updater stopped safely. Never close the owner’s window or replace a running bundle. After it quits run `npm run native:mac:install -- --built`, then `open "/Applications/Berean Native Dev.app"`. Keep `/Applications/Berean.app`. For iPhone use `npm run native:ios:device -- --check` to check detection only, then `npm run native:ios:device` when the owner wants installation. No physical install. [Evidence and scope](DESIGN-DELIVERY.md).

**December 26 · CC73h.** Signed source `b7cc5eeb` for Mac, iPhone and simulator in `~/Berean-native`. Development identities, signatures, cloud isolation and both icons verified. The Applications copy is on eaf1a17a. It was in use, so the updater stopped safely. Never close the owner’s window or replace a running bundle. After it quits run `npm run native:mac:install -- --built`, then `open "/Applications/Berean Native Dev.app"`. Keep `/Applications/Berean.app`. For iPhone use `npm run native:ios:device -- --check` to check detection only, then `npm run native:ios:device` when the owner wants installation. No physical install. [Evidence and scope](DESIGN-DELIVERY.md).

**December 26 · CC73g.** Signed source `980d3389` for Mac, iPhone and simulator in `~/Berean-native`. Development identities, signatures, cloud isolation and both icons verified. The Applications copy is on eaf1a17a. It was in use, so the updater stopped safely. Never close the owner’s window or replace a running bundle. After it quits run `npm run native:mac:install -- --built`, then `open "/Applications/Berean Native Dev.app"`. Keep `/Applications/Berean.app`. For iPhone use `npm run native:ios:device -- --check` to check detection only, then `npm run native:ios:device` when the owner wants installation. No physical install. [Evidence and scope](DESIGN-DELIVERY.md).

**December 26 · CC73f.** 2963a721 signed and checked in ~/Berean-native on all three targets. Quit the running development app before npm run native:mac:install -- --built. Open /Applications/Berean Native Dev.app. Use npm run native:ios:device -- --check, then npm run native:ios:device with the phone unlocked. Keep the original Berean and its data separate. [Evidence and scope](DESIGN-DELIVERY.md).

**December 26 · CC73.** Deliver the Mac app at `/Applications/Berean Native Dev.app` alongside untouched `/Applications/Berean.app`. After all three signed builds in ~/Berean-native run `npm run native:mac:install -- --built` there, verify the installed app and include the Applications launch path. The standalone rebuild command is `npm run native:mac:install`. Do not force quit any owner process. Phone discovery now uses Xcode JSON. Use `npm run native:ios:device -- --check` without installation or `npm run native:ios:device` for owner installation. These supersede older launch instructions.

December 26 · CC72. Verified development source eaf1a17a in ~/Berean-native. Quit older Dev Mac and run `open build/apple/DerivedData/Build/Products/Debug/BereanMac.app` in that folder. With iPhone connected and unlocked run `npm run native:ios:device`. Build and signing checks only on physical target. No hardware install.

December 22 · Signed 79d1f7c0 in ~/Berean-native. Quit Dev then run `open build/apple/DerivedData/Build/Products/Debug/BereanMac.app`. Connect and unlock the phone for `npm run native:ios:device`. [CC71](READER-STRESS-2026-12-22.md).

December 22 · Signed source 1973ee43 in ~/Berean-native. Quit Dev then run `open build/apple/DerivedData/Build/Products/Debug/BereanMac.app`. Connect and unlock the phone for `npm run native:ios:device`. [CC70](INTERACTION-AUDIT-2026-12-22.md).

December 22 · Signed source f4795918 in ~/Berean-native. Quit Dev then run `open build/apple/DerivedData/Build/Products/Debug/BereanMac.app`. Connect and unlock the phone for `npm run native:ios:device`. [CC69](INTERACTION-AUDIT-2026-12-22.md).

December 22 · Verified 0782f3f8 in ~/Berean-native. Quit Dev then run `open build/apple/DerivedData/Build/Products/Debug/BereanMac.app`. For a connected unlocked phone run `npm run native:ios:device`. [CC68](INTERACTION-AUDIT-2026-12-22.md).

December 22 · All three signed Dev builds verified at `986e798d`. Quit the prior running Dev Mac before opening the new app. No phone installation. [CC67](INTERACTION-AUDIT-2026-12-22.md).

December 21 · Mac, simulator and iPhone builds at `43e54409`. The Mac Dev instance was left running. Quit it before reopening. [CC66](INTERACTION-AUDIT-2026-12-21.md).

December 21 · Verified all three apps at `7a4f3c21`. Use the updated checkout with `d20270e0` for tests. App sources unchanged by that fix. [CC65](INTERACTION-AUDIT-2026-12-21.md).

December 21 · Use signed source `5486e7f0` in ~/Berean-native on Mac or iPhone. Both artwork appearances confirmed in all three products. Quit the old Dev app before opening. [CC64](INTERACTION-AUDIT-2026-12-21.md).

December 21 · Use signed source `102d4830` in ~/Berean-native. Device, simulator and Mac verified, both icon appearances present. Quit the previous Dev Mac app first. [CC63](INTERACTION-AUDIT-2026-12-21.md).

December 21 · Ready source `e7721b35`. Signed Mac, iPhone and simulator builds verified in ~/Berean-native. See [CC62 evidence](INTERACTION-AUDIT-2026-12-21.md) for remaining checks.

December 21 · Ready source `af308269`. Mac, iPhone and simulator Dev builds signed and verified. 589 shared tests in 142 suites and seven targeted iOS tests passed. [Interaction audit](INTERACTION-AUDIT-2026-12-21.md) covers annotation recovery and earlier selected-verse gesture checks.

December 21 · Ready source `1171e3c0`. Signed Mac, iPhone and simulator products passed verification. 587 shared tests and 66 targeted iOS cases passed. See the [interaction audit](INTERACTION-AUDIT-2026-12-21.md) for simulator gesture evidence, Spotlight retest, remaining visual and device coverage, and library checks.

December15 — readyfd194fd0 preserves document-wide reference context across native Notes cards/Print and exact Unicode formatting offsets.581sharedtests/140suites, actual renderer/table checks,18iOSfunctions/19cases across two runs and actual iOSproduction-parser checks/all3signed builds/final hashes PASS. Raw projection/source/card offsets and original QA rows unchanged. c612eb86 is verification-only. UI/IME/Undo/latency breadth remainsCC56; generic split integration separatelyCC57. [Evidence](NOTES-REFERENCE-CONTEXT-2026-12-15.md).

December15 — readye4172932 renders imported single-line reference links/backlinks without source writes and preserves rich link-label emphasis/code.576sharedtests/138suites,7actualiOSruntime cases, actual Mac renderer/table and separate iOSproduction-parser checks, all3signed builds/final hashes PASS. Original QA rows unchanged.0b09c1e3 adds durable iOS verification; actual UI/multiline/split-block breadth remainsCC55. [Evidence](NOTES-REFERENCE-IMPORT-2026-12-15.md).

December15 — ready source9b543ccc. All3owner builds/strict signatures/binary+debug-library hashes/Dev IDs/no-cloud-groups/signing SHA PASS;569sharedtests/137suites, actual production lookup harness andiOS27SQLite2functions/4expandedcases PASS. Original QA rows unchanged. `owner-ready-artifacts.json` and `owner-ready-notes-search-final.json` in ignored `build/apple/qa-evidence/20261212`; [scope/limits](NOTES-SEARCH-FAILURE-2026-12-15.md). NativeUI unavailable; phone retains one explicitly owned emptyNoteshost for later UI cleanup. No physical install. No input/permission changes; last actual CaptureKeyboardOFF after all typing14December. Products remain under owner DerivedData; commands below.

December15 — ready a9948be0, all3ownerbuilds and final signatures/hashes/DevIDs/no-cloud-groups/signingSHA PASS.567sharedtests/136suites plus3actualiOSSQLite regressions PASS. Exact original QA rows unchanged; prior editor UI scope retained, new search UI unverified because CUA unavailable. One owned empty phoneNoteshost remains explicit. [Evidence](IDIOM-PHRASE-SEARCH-2026-12-15.md).

December15 — ready e800a3fe all3ownerbuilds/post-check signatures/hashes/DevIDs/no-cloud-groups/signingSHA PASS.564sharedtests, iOSmetadata runtime10leafcases/6functions PASS. Rich Mac/iPhone idiom scope accepted through2a/4eb/e880; final matching-term recovery/copy core/build verified. One empty owned mobileNoteshost retained at10tabs because CUA disappeared, normal owner app untouched. [Evidence](IDIOM-EDITING-2026-12-14.md).

December14 final verification — both new Unicode Notes regressions PASS on actualiOS27SimulatorSQLite,2passed/0failed/skipped, xcresult confirmed. iPhone keyboard/IME interaction remains open; all3ready products unchanged. [Evidence](NOTES-UNICODE-SEARCH-2026-12-14.md).

December14 — ready8dec1e4c: native Unicode Notes queries/snippets;558sharedtests/134suites and production rich rendererPASS. All3ownerbuilds/post-UI signatures/hashes/DevIDs/no-cloud-groups/signingSHA PASS. Mac Greek/Hebrew Notes+CmdK accepted; iPhone non-ASCII input UI remains tool-blocked, owned lifecycle passed. QAcleanup/input verified. [Evidence](NOTES-UNICODE-SEARCH-2026-12-14.md).

December14 — Ready6f80474e narrows animated Mac selection redraws to visible rounded borders;84pixel regressions and scoped adjacent/disjoint/scroll/Clear/Strong’s reflow acceptance PASS. All3builds/signatures reverified, device refreshed from same source, original QA rows unchanged and input restored. Previousd38hosted native+legacySUCCESS; successor pending. [Evidence](READER-OUTLINE-MOTION-2026-12-13.md). Broader motion/cursor/accessibility/parity remains open.

December13 — Ready source1043a842 fixes desktop Notes search centering (actual no-match/match/Clear passed). Native idiom meaning/term/alias search and query-relevant rich floating previews accepted on Mac/iPhone; default legacy query contract/schema/source preserved.556 shared tests, actual renderer and all3 builds/final signatures/hashes PASS. Owned QA fixtures cleaned, originals unchanged, input restored. [Evidence](IDIOM-SEARCH-2026-12-13.md). CC50/51 ready, not dispatched; broad migration ACTIVE.

December13 final — ready source `5efe2ddc`: Recognitions quick verse ranges accepted on Mac/iPhone; phone Roman-book Go reuses its host. **553 shared tests**, actual Notes renderer and all3 fresh builds/post-UI signatures and hashes PASS. Earlier b472 rich Share/Print composition retains exact source/reference offsets. Original QA rows unchanged; owned hosts closed, input restored. See [quick navigation evidence](OWNER-UX-2026-12-12.md#december13-quick-range-continuation) and [output evidence](NOTES-DOCUMENT-OUTPUT-2026-12-12.md). Broader parity/physical/accessibility/performance checks remain open.

December13 — [Notes document output](NOTES-DOCUMENT-OUTPUT-2026-12-12.md) records b472923a Share/Print,552 shared tests, all3 builds and scoped Mac/iPhone previews. [Workspace pointer evidence](WORKSPACE-POINTER-2026-12-12.md) supersedes prior unresolved direct-click claims. Source5efe2ddc adds Recognitions quick verse ranges with original compound grammar retained; full regression/builds pending. Keep original vault/body identities and continuous paired checkpoints.

December12 continuation —55a85b72: faithful saved-note duplication and rich idiom browse/peek/list previews,549shared tests/all3owner builds/signatures and scoped Mac/iPhone UI PASS.733 clears held history preview on background/return and respects Reduce Motion in source; enabled-preference runtime open. Direct workspace right-click remains unresolved in automation; ellipsisworks. Original documents preserved,10/9tabs and input restored. [Exact source/failures/limits](NOTES-CARD-PARITY-2026-12-12.md). Migration ACTIVE.

December12 latest: native source `d8364f23`, all3 owner builds/strict signatures/Dev IDs/no-cloud-groups and post-UI binary hashes/signing SHA PASS. Shared545tests PASS, scoped runtime and safe cleanup in [OWNER-UX](OWNER-UX-2026-12-12.md). Ready receipt in both clones: `build/apple/qa-evidence/20261212/owner-ready-artifacts.json`. No physical installation. Later documentation-only commits do not change these build inputs.

**Required input-restoration check (owner, December11).** Before every handoff, pause, usage/context limit or AI switch, restore any temporary keyboard/input/access changes and verify the resulting state. Never leave the owner's normal keyboard unusable. Record the initial state before changing input routing; release Device Hub/Simulator keyboard capture after test typing so keys return to the Mac. Capture Keyboard OFF means simulator capture is released, not that the user's keyboard is disabled. Preserve macOS Accessibility/Input Monitoring permissions; do not toggle permissions as test cleanup. Verify live state rather than assuming a click worked, and record anything that could not be restored. Latest actual check: Device Hub Capture Keyboard OFF, simulator returned to Home; no OS access permissions changed.

**December10 — app727c7c44:** reachable iPhone toolbar NewTab; mapped KJV/LXX selections with exact untouched return and semantic reading alignment; stale edition callback guards; safe fresh-snapshot Notes folder recovery. All3ownerbuilds/signatures and scoped actual Mac/phone tests pass;27focused shared tests pass. Split selections show only the displayed chapter, wider mapping/phone-edition/VO/rapid-race tests remain open. [Exact evidence](EDITION-FLIP-2026-12-10.md).

## December9 ready artifacts

Native app source13a28604, owner checkout fast-forwarded through documentation successor. Mac, signed iPhone and Simulator builds and strict deep signatures/DevIDs/no-cloud-groups/signing SHA PASS; post-UI binary hashes reverified. Receipt `build/apple/qa-evidence/20261209/owner-ready-artifacts.json`, all3 logs/source receipts in20261207. Physical phone not installed. No app/build input changes after13a28604. Read HANDOFF for actual scoped tests, QA metadata timestamp caveat and remaining accessibility/pinned/default-size checks.

Quit the old Mac Dev app, then `cd /Users/roywe/Berean-native` and `open build/apple/DerivedData/Build/Products/Debug/BereanMac.app`. With the intended iPhone connected/unlocked, use the same directory and `npm run native:ios:device`. Every successor must rebuild/reverify changed code and repeat these simple commands in its final owner reply.

Before every usage handoff, prepare the final development build in `/Users/roywe/Berean-native` so the owner can use it from Terminal. Start this preparation early enough to finish verification before handing over.

## Stage the final source

1. Record the candidate commit and confirm it contains the intended changes. Check the owner checkout’s branch, head, tracked and untracked work, and any active build or AI work there. Preserve local signing files and owner edits.
2. If the owner checkout is clean and its current head is an ancestor of the verified candidate, bring it forward with a fast-forward-only update. Verify the fetched commit and recheck the worktree immediately before updating it. If it is dirty or diverged, reconcile with the other worker or record the blocker. Keep the owner-only GitHub review and merge guard.
3. Confirm the owner worktree now has the intended source. Run verification from this worktree so the owner’s commands use its verified build path. When another build changes the staged source, repeat the affected checks.

## Verify each platform

- **Mac:** Run `npm run native:build:mac`. Confirm success and the generated app’s `com.berean.native.mac.dev` identity at `build/apple/DerivedData/Build/Products/Debug/BereanMac.app`. Use an isolated QA profile if launch verification is needed.
- **iPhone:** Run `npm run native:build:ios` for simulator build verification. For physical iPhone readiness, verify a fresh device build from the same source with the existing local development signing, bundle ID `com.berean.native.ios.dev`, a valid device signature, and no iCloud or App Group entitlements. A successful simulator build establishes simulator readiness only. Leave installation and launch on the owner’s physical iPhone to the owner unless they expressly authorize those actions.
- Check that each relevant build actually succeeded and produced the expected app for this source. In particular, an existing `Debug-iphoneos/BereanIOS.app` can outlive a failed build. Verify the device build’s real exit status and use a fresh output location for verification if necessary. Report any missing signing, provisioning, device, or build evidence for the affected platform. Preserve signing, production data, sync and bundle identities.
- Record the verified owner checkout SHA, build outcomes, app paths, Dev IDs, and verification scope in the [current state](CURRENT-STATE.md) and [handoff](HANDOFF.md). Report any blocker plainly and give the working command for each verified platform.

## Owner Terminal commands

**Mac** — quit the running Berean Native Dev first so the new executable opens.

```sh
cd /Users/roywe/Berean-native && open "$PWD/build/apple/DerivedData/Build/Products/Debug/BereanMac.app"
```

**iPhone** — connect, unlock and trust the intended iPhone before running the command.

```sh
cd /Users/roywe/Berean-native && npm run native:ios:device
```

If multiple iPhones are connected, append `-- <device-id>` using the verified device ID. The helper builds, installs and launches Berean Native Dev. Prepare the owner checkout and verify device readiness before presenting this as ready to run.

## Verified Nov23 handoff receipt
Owner checkout safely advanced from clean50732392 to appsourceecec1418 and documentationd8c3959b; later documentation-only receipt does not alter app source. Fresh Mac, physical-iPhone and Simulator builds PASS; strict Mac/device signatures and DevIDs/noiCloudOrAppGroup PASS. Full native suite378tests/95suites PASS. Artifacts are in the paths above. No physical installation/launch or provisioning update. Both current checkpoints record logs and remaining work; exact-head CI was still pending at publication. Reverify live folder/workers before future updates.

## Nov23 1:26 pm physical iPhone receipt
Owner expressly authorized this device action. Signed app source **7b694f3c**, owner checkout documentation **c5713215**; fresh Mac, physical iPhone and Simulator builds all PASS. Mac/device strict signatures PASS, correct native Dev identities and no iCloud or App Group entitlements. Installation began **13:26:07 PST**, succeeded, and `com.berean.native.ios.dev` launched successfully. At **13:27:07**, process73605 remained running from the newly installed bundle. This proves installation and continued startup, not physical-phone feature or UI verification. No phone library was read or modified manually; normal application startup only. Existing production app identity remained separate.
Evidence: ignored `owner-ready-1326-artifacts.json`, `phone-1326-install.json`, `phone-1326-launch.json`, `phone-1326-process-check.json`; build logs copied alongside. Mac command: `cd /Users/roywe/Berean-native && open build/apple/DerivedData/Build/Products/Debug/BereanMac.app` after quitting the old Dev app. Phone repeat command: `cd /Users/roywe/Berean-native && npm run native:ios:device` with the intended phone connected/unlocked.

## Nov23 reference-interaction build receipt
Fresh owner-folder Mac, signed physical-iPhone and Simulator builds from **12d2e360** all PASS. Strict Mac/device signatures PASS; Dev identities and absence of iCloud/App Group entitlements verified. Artifacts remain under `build/apple/DerivedData/Build/Products`, ready for the owner’s usual commands. Evidence: `owner-reference-ready-artifacts.json` and `owner-reference-{mac,iphone,simulator}-ready.log` under ignored Nov23 QA evidence. The physical phone remains on the separately authorized 1:26 installation of7b694f3c; no second install or launch was performed. Later documentation-only commits do not change these binaries.

## Nov23 Search and picker build receipt
Fresh owner-folder Mac, signed physical-iPhone and Simulator builds from **c5074a08** all PASS. Strict Mac/device signatures PASS; Dev identities and absence of iCloud/App Group entitlements verified. Artifacts remain under `build/apple/DerivedData/Build/Products`, ready for the owner’s usual commands. Evidence: `owner-search-ready-artifacts.json` and `owner-search-{mac,iphone,simulator}-ready.log` in ignored Nov23 QA evidence. Independent source review and 16 Search/Compare focused tests PASS (`owner-search-source-review-tests.log`). The running owner Mac app was left untouched. No additional physical install, launch or provisioning update. Later documentation-only commits do not change these binaries.

## Nov24 floating Find and Search book-filter receipt
Fresh owner-folder Mac, signed physical-iPhone and Simulator builds from **b496e3bf** all PASS. Strict Mac/device signatures PASS; all three Dev platform identities and absence of iCloud/App Group entitlements verified. The two new Find drawing isolation warnings are absent; older TextKit drawGlyphs warnings remain. Receipt `owner-find-ready-artifacts.json` and `owner-find-{mac,iphone,simulator}-ready.log` are under ignored Nov23 QA evidence; earlier0fe logs are retained separately. No additional physical installation, launch, provisioning or signing change. Later documentation-only commits do not alter these binaries.

## November26 rich indicator and reader receipt
Fresh owner-folder Mac, signed iPhone and Simulator builds from a5956515 PASS. Strict Mac/device signatures and native Dev identities/no cloud/group entitlements PASS. Sandboxed iPhone signature trust check required a repeat using system signing services; that check succeeded exit0. No install/launch/provisioning change. Ignored Nov26 receipt owner-indicators-ready-artifacts.json; build logs /private/tmp/berean-owner-indicators-{mac,device,ios}-20261126.log. Compare WIP is not part of these owner builds.

## November26 desktop picker and Compare receipt
Owner checkout safely fast-forwarded clean034e975f→appsource2bb1670d. Fresh Mac, signed physical-iPhone and Simulator builds PASS. Strict signatures for all3, correct native Dev identities and no iCloud/App Group entitlements PASS. Ignored Nov26 owner-compare-picker-ready-artifacts.json; logs /private/tmp/berean-owner-compare-picker-{mac,device,ios}-20261126.log. No install, physical launch, provisioning or identity change. Running owner Mac2506 left untouched; isolatedQAclosed. Later documentation-only commits do not change these binaries.

## November26 pre8pm final build and compatibility checkpoint

App sourcec3676b9b. Hosted Xcode26.6 NotesHome type-check timeout at3fd644d8 fixed with opaque browserContents/browserScaffold boundaries, retaining behavior/state/modals. All three owner-folder Xcode27 builds PASS; c367 Simulator Notes17/Trash10/confirmation Cancel/Back checked without deletion. Preserve these boundaries in CC07.

Final Mac/device refresh exited0 each at7:46pm. Strict signature verification then caught regenerated AppIntents extract.actionsdata/nlu.lzfse with a stale incremental device signature despite BUILD SUCCEEDED. Removed only the generated bundle’s _CodeSignature/CodeResources output and rebuilt through normal Xcode CodeSign (exit0); all three strict signatures/DevIDs/no cloud-or-group entitlements now PASS, Signing.xcconfig unchanged. Do not assume BUILD SUCCEEDED alone proves valid signed resources. Logs /private/tmp/berean-owner-pre8-refresh-{mac,device}-20261126.log and berean-owner-pre8-device-resign-20261126.log; ignored owner-pre8-ready-artifacts.json.

Read-only final QA audit after c367 smoke retained all watched original row hashes and exact37Mac/47iPhone active tab IDs; no new note content. D0CC current containerC42052F5-E274-4DA1-A006-1F2BFCDD9EB4, backgroundedMatthew5:12/nine tabs/StrongOFF/panelclosed/Findclosed. Original owner Mac2506 untouched. Exact-head hosted run45935344052 remains in progress at7:47; previous45933415044 failed iOS compilation, not a green receipt. Physical iPhone unavailable at7:47, so no installation yet; final outcome follows in current checkpoints.

- **Final pre8pm receipt, November26 7:49pm PST:** app sourcec3676b9b, documentation-only handoff commit follows. Physical install attempted against paired8956ACCF-F043-58CB-9763-8C3F9E608ACC; devicectl exited1 with CoreDeviceError4016 (required trusted connectivity/services unavailable). No phone install or launch succeeded; signed device artifact remains ready. /private/tmp/berean-pre8-phone-install-20261126.{json,log}. Hosted run45935344052/c3676b9b legacy checks SUCCESS, native IN_PROGRESS. Do not infer native green from this. All local build/signature checks PASS after generated signature repair; no live local build sessions or active editing subagents remain. Codex is stopping for Claude’s8pm work; verify live state on resume.

## November27 verified owner artifacts
Clean owner checkout520c7a43 at build time. All3 e589fbe0 builds PASS; final520c7a43 Mac-only rebuild PASS. Diff e589→520 contains only2Mac files, so signed-device/Simulator inputs and binary hashes are unchanged. Strict signatures, Dev IDs and no iCloud/AppGroup entitlements PASS; Signing.xcconfig hash unchanged. Receipt root ignored build/apple/qa-evidence/20261127/owner-ready-artifacts.json; /private/tmp/berean-owner-20261127-glass-builds.json and corner-build.json reference build logs. Full package402/97 PASS; scoped new Mac/iPhone runtime tests passed. Root clone redundant Simulator build was cancelled exit75 after diagnosed CAS pread wait; not a pass, not used for owner artifacts. No physical install this round. Quit old owner Dev Mac before normal open command. Phone helper remains available with intended phone connected/unlocked. Later documentation-only commits do not change binaries.

### November27 later owner build receipt

Mac, signed iPhone device and iPhone Simulator builds for **62aacc83** each exited0. See /private/tmp/berean-owner-20261127-note-final-builds.json for the full source SHA and logs. The isolated Mac quick-draft Pin and Trash checks passed at this source. The last installed iPhone Simulator remains **e589fbe0**, and the physical phone was not installed. The subsequent Search snippet cache is pending its final source/build/signature receipt.

### November27 final source receipt

All three owner builds for **a6ea72ac** exited0. The rebuilt Dev artifacts and signing configuration are recorded in /private/tmp/berean-owner-20261127-cache-final-builds.json and the regenerated ignored owner-ready-artifacts.json. Strict Mac/device signatures and Dev IDs passed with no iCloud or AppGroup entitlements and unchanged Signing.xcconfig. Installed Simulator remains **e589fbe0**. No physical installation occurred. The exact-source Release package check is still running in session45957.


### November27 final Presenter idle fix
Appsource6a54ccef: owner committed Mac rebuild67121PASS, /private/tmp/berean-presenter-final-owner-mac-20261127.log. Strict Mac/device signature verification, Devidentities/no-cloud-group entitlementsPASS; unchangedphone/Simulatora6binaryhashesretained. OnlyMacApp.swift changed. Regenerated ignoredNov27owner-ready-artifacts.json records bothsources. All406package tests/98suites remainvalid (no package changes). Physicalphone notinstalled. Presenter-idle A/B and zoommenu/keyboarddecrease-reset/reopen/PauseResume passed.


November27 final Presenter verification:6a54ccef stops focused zoom payload layout churn; idle isolated CPU~100%→~4%, title-free bottom-right controls, menu zoom/keyboard decrease-reset afterreopen and Pause/Resume pass. Mac final ownerbuildPASS; unchangedmobilea6device/SimulatorbuildsPASS; strictsignaturesall3PASS. Hosted642c2992 native+legacySUCCESS; laterMac6a/finaldocsrequire new exact-head checks. Search smoothness staysOPEN. Canonical current source/evidence/nexttasks are in HANDOFF and CURRENT-STATE.


### November27,12:23pm PST — Shared Search context and Full verse
Source e23eac7a/aaa6c517 restores original Compact/Full/±1/±2 behavior, reader-aligned numeric neighbors, complete Strong’s matches and settings/cancellation-safe previews.16-entry shared raw chapter cache bounds pending reads.418 native tests/100 suites, all3 owner builds/strict signatures and actual Mac+iPhone Simulator UI passed. Original watched records and exact37/47 activeIDs retained; physical phone untouched. Main raw title-only hit composition and physical smoothness remain open. Publication/final docs synchronization await approval-service usage-limit recovery; do not bypass or reset. Prior64a3852f hosted native+legacy passed, new code not published. See SEARCH-CONTEXT-2026-11-27 and the current checkpoints.


### November27 evening — Complete Psalm opening Search presentation
Sourcebab93109 composes separately stored LXX headings+openingbody without concatenating Strong’s offsets or changing raw actions/anchors/counts. Validated fallback for incomplete/mismatched data; ordinary rows add no async task. Matched long headings remain visible in Compact.424tests/101suites, all3ownerbuilds/strictsignatures and actualMac+iPhone title/body/Strong/context/navigation checks PASS. FreshSimulator originals and47activeIDs retained; physicalphone untouchedbyCodex. Prior5da8a373 hostednative+legacyPASS; latestsource needs own publication/check. See PSALM-SEARCH-OPENING-2026-11-27 and current checkpoints.


## November28 navigation and study-tool receipt

Owner `/Users/roywe/Berean-native` at appsource204dcb2e. Final Mac, Simulator and signed iPhone builds exited0; all3 strict signatures, native Dev IDs and absence of cloud/AppGroup entitlements PASS. Signing.xcconfig SHA256 unchanged a3d547c3821b3d164f2685c45a4e0902189a74f9cff0ff11d92b209d3e40225b. Logs `/private/tmp/berean-nav-final-{mac,simulator,device}-20261128.log`, ignored receipt `build/apple/qa-evidence/20261128/owner-ready-artifacts.json` in Codex clone. Full package443tests/106suites PASS; later Compare UI-only source does not alter packages. Native computer-use cannot resolve windows; new-source app interactions remain unverified. No Simulator/physical install or launch. Regular owner Mac1305 untouched, isolatedQA8163 stopped with0notes.

Quit the old Native Dev Mac first, then `cd /Users/roywe/Berean-native` and `open build/apple/DerivedData/Build/Products/Debug/BereanMac.app`. For the connected/unlocked phone run `npm run native:ios:device` from the same folder; it builds/installs only the separate native Dev identity. Later documentation-only commits do not change these verified artifacts.

### November29 — final877 study aliases

Owner appsource877bca6f: Mac, iPhone Simulator and signed iPhone builds all exited0 in sequential runner32147; `/private/tmp/berean-study-alias-owner-builds-20261129.json`. Strict all3 signatures/Dev IDs/no-cloud-group entitlements PASS, unchanged Signing.xcconfig SHA.473/114shared tests, Mac tag/block/print and dedicated E666 iPhone tag/block checks passed. No physical installation. Only docs follow appsource; no rebuild needed for docs-only changes. iPhone --qa-profile is ignored; synthetic device isolation is mandatory. Final actual state in HANDOFF/CURRENT.

### November29 — ef1ce05a final rich previews and owner UI

All3ownerbuilds PASS sequential2890; /private/tmp/berean-rich-preview-host-owner-builds-20261129.json, strict all3Dev signatures/no-cloud-group/configSHA unchanged.481/117shared PASS; app-only default-edition/preview-host fixes covered by all3builds and actual phone long-press/Open. Mac2columns/footerhover and phone3columns verified. Dedicated E666 finalefinstalled, no physical installation. Only docs follow this appsource. See current HANDOFF/CURRENT and NOTES-REFERENCE-PREVIEWS-2026-11-29. Keep simple Mac open and npm run native:ios:device commands in every handover.

November29 final app source b29964c8: all3 owner builds/strict signatures/Dev IDs/no cloud groups PASS; receipt `/private/tmp/berean-compare-inference-owner-builds-20261129.json` and ignored owner-ready-artifacts. Shared484tests/118suites PASS. Actual synthetic iPhone final Compare/picker/bodyselection and Mac formatting/Undo/print preview accepted. No physical install. Hosted older compiler proof46303634070 pending; do not replace it with local success.

November29 newer final source647d9dc8 supersedes b299/a904 receipts: all3ownerbuilds/signatures/Dev IDs/no-cloud-group PASS (71066exit0; `/private/tmp/berean-compare-refresh-owner-builds-20261129.json`), unchanged Signing.xcconfig SHA. Mac focused-window UI passed ata904; final647phone Compare renders/selection accepted. Hosted647 run46304892986 still pending; earlierb299 failed a second inference location and is not green proof.

November29 latest ready source86361cfb: all3owner builds/signatures/Dev IDs/no-cloud-group PASS(89083exit0; `/private/tmp/berean-compare-stages-owner-builds-20261129.json`), unchanged signingSHA; finalMac/iPhone Compare selection/picker/control acceptance recorded. Hosted a2/docs-over863 run46306957009 pending; previous647 failed third inference site before full-chain refactor. No physical installation.

November29 latest source6a9f5863 (explicit picker API8d33bbe3): all3owner builds/signatures/Dev IDs/no-cloud-group PASS (31217exit0; `/private/tmp/berean-picker-api-owner-builds-20261129.json`), unchanged signingSHA. Actual final Mac onPick/Back and phone Scope filter callbacks accepted. Hosted af/run46308976198 iPhone app build now SUCCESS with older compiler; exhaustive suites pending. No physical install.

### November30 — Presenter ready source3468c55a

Owner Mac, signed iPhone and Simulator builds/signatures/Dev IDs/no-cloud-group checks PASS,93233exit0, `/private/tmp/berean-presenter-anchor-owner-builds-20261129.json` (script-date filenames). Unchanged Signing.xcconfig SHA. Actual Mac rich table/zoom/Pause acceptance at9418 (Mac/shared inputs unchanged); final3468 phone initial selection/font/rotation/return passed. Copy Simulator app to a temp QA bundle before install; keep owner artifact immutable and reverify after testing. No physical installation. Final receipt under `build/apple/qa-evidence/20261130/owner-ready-artifacts.json`. Follow current HANDOFF for exact publication/check state; no rebuild needed for documentation-only successors.

### December3 — incremental App Intents seal hazard

A successful incremental xcodebuild can regenerate Metadata.appintents/extract.actionsdata or nlu/nlu.lzfse without rerunning CodeSign. Verify strict signatures after ALL platform builds, not only build exits. Diagnose using verbose codesign and AppIntents/CodeSign log entries. Preserve invalid generated products separately before letting Xcode recreate them; when both iPhone destinations are being rebuilt, recreate both together so an unchanged old product cannot keep a stale seal. Preserve owner signing/entitlements; do not manually resign or alter provisioning to hide the issue. Detailed evidence in READING-UX-2026-12-03.md. Copy ready bundles for Simulator installations instead of installing the owner product directly.

The native:ios:device helper now performs strict verification and one preserved-product rebuild for this condition, then refuses installation if the signature is still invalid. It does not change signing or entitlements to obtain a pass. Five isolated stub integration cases passed December3; see focused reading UX report.

### December5 — Notes read recovery and native actions

Latest e291b9a2 all3ownerbuilds/deep strict signatures/Dev IDs/no-cloud entitlements and unchangedSigningSHA PASS77510terminal0. Full507tests/123suites and focused4snapshot tests PASS on matching package tree via native SwiftPM scratch; default-engine cache failures were not accepted. ActualMac isolated failure/Retry/recovery and exactphone in-place Pin/Unpin/menu acceptance recorded in NOTES-READ-RELIABILITY-2026-12-05.md. No physical installation. Final all3binary hashes/signatures and original QA data rechecked, receipt notes-recovery-final-data-signatures.json. Always read top HANDOFF/CURRENT for later sources before using older date receipts.

## December7, 2026 checkpoint

Appsource10546f0b: sequential Mac, generic signed-device and Simulator builds PASS, strict deep signatures/Dev IDs/no-cloud groups PASS, Signing.xcconfig SHA unchanged. Ownercheckout105, ready receipt/logs20261207; no physical installation. Final reply must include Mac open and npm run native:ios:device commands. D50 synthetic acceptance/cleanup described in HANDOFF/CURRENT.

December7 later PDF follow-up supersedes105 ready source: **0cd3c916**, all3ownerbuilds/signatures PASS. PDF document-visit ownership and live page capture protect same-tab Go/Back and archive; actual Mac library/cross-type Back, ArchiveUndo and coldPage3 acceptance PASS. Original10Mac sync rows/3note contents unchanged; copyquit, owned PDF retained, phone9 unchanged. Precise race injection/iPhone PDF runtime remain open. See PDF-VISIT-OWNERSHIP-2026-12-07; full migration remains active.
