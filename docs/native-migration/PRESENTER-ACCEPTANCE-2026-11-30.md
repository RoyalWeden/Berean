# Presenter implementation and acceptance — November30

## Source and actual behavior

Source d9f6f3af adds a real first-level iPhone More→Presenter destination for available single Scripture chapters and saved Notes. Frozen request owns workspace/tab/source, selection, typography/rules/hidden annotations/theme; explicit environment injection and source/current-request/cancellation guards protect asynchronous work. Cover clears on source/deep link and suppresses competing notices. No Compare/external-display/follow claim. Saved-note content can lag an unsaved600ms editor debounce; labelled Saved note, no forced save/version. Minimal44pt floating size/close controls.

Mac source captures immutable note preview configuration and canonical verified reference segments before publication. Passive rich renderer suppresses navigation/remote image fetch and preserves embedded data images, selected Notes font, rich cards/table/code. Explicit typography makes headings scale with zoom, including nested cards/callouts. Pause keeps document/font/config/segments; Resume updates. Deleted notes are unavailable.

## First builds and actual failures

All3 local d9 Mac/Simulator/signed device builds/signatures/Dev IDs/no-cloud groups PASS, runner70489exit0, receipt `/private/tmp/berean-presenter-rich-owner-builds-20261129.json` (filename retains creation date although source built November30). Shared package source unchanged since accepted484tests/118suites. Hosted exact d9 run46386473940 older iPhone app build SUCCESS, remaining suites still running. Earlier docs01d2 run46312329233 SUCCESS.

Real Mac d9 QA Alias with dictionary card opened. Switching to QA Rich Formatting (heading/highlight/list/table/code) and opening Presenter crashed during AX traversal. IPS `/Users/roywe/Library/Logs/DiagnosticReports/BereanMac-2026-11-30-010149.ips`, PID50347: 67,351-frame repeated SwiftUI/AppKit accessibilityLabel resolution/stack guard SIGSEGV, no application recursion frame. Do not describe this as only a tooling error or proven generic OS bug. A subsequent CUA reacquisition auto-launched QA without flags, which was refused by library lock; PID50502 stopped with exact path check, regular Dev PID53923/library untouched. After any crash, inspect process/flags before selecting app again.

A/B a1784ce3 removes textSelection from the composite read-only Presenter note view. Actual same rich fixture now opens and repeated AX/screenshot/zoom inspection remains live. Physical copy/text selection is no longer offered on this passive audience surface; editable Notes remains unchanged. Mac zoom80,160,400 actual screenshots show headings/body scale and code remains monospaced. Cmd-minus/reset work; synthetic plus-key attempts did not change size (button increase did); verify actual menu/keyboard increase separately. Table AX still announced generic Table labels for child cells; source38a adds explicit .contain group as targeted follow-up.

Mac Pause/Resume actual: capture Systemfont→pause→change Notes to Georgia→audience stays System→Resume uses Georgia. Restore System. Capture3Scripture cards+dictionary with Format Scripture Blocks ON→Pause→setting OFF→audience retains3cards→Resume drops Scripture cards/keepsdictionary. Final fontSystem/blockOFF restored, Alias active, QA quit. No note content edits; verify hashes again before final.

## iPhone first interaction acceptance

Dedicated E666 only. d9 on existing9active tabs: More shows Presenter disabled on H7225 Search; existing Genesis10:10–11 reader enables it. Fullscreen shows both10/11 selected; local Increase text size works; Close returns to identical original reader position/selection. Before/after every notes/tabs/history/note_versions row hash exactly unchanged (2notes/10rawtabrows/15history/0versions). `/private/tmp/berean-ios-presenter-reader-before-20261130.json`. Active-tab navigation before this scoped baseline is expected and separately owned.

Initial phone selection anchor did not scroll: chapter started at1, selected10 only at bottom. Source38a79d62 changes to explicit row IDs/ScrollViewReader, one request-keyed post-mount yield and cancellation/current-source/one-shot guarded scrollTo, no animation/delay/persistence write. Runtime recheck pending.

## Build-signature and original-app limits

Second a178 all3 builds exited0 but Simulator signature verification failed because Metadata.appintents/nlu/nlu.lzfse and extract.actionsdata were modified after sealing. Simulator install/launch overlapped that runner. Do not call that receipt strict-PASS. Final38a rebuild runs after terminating owned phone app; install a temporary copy for UI so owner artifacts stay immutable, then reverify final owner signatures. Signing configuration SHA remains a3d547c3821b3d164f2685c45a4e0902189a74f9cff0ff11d92b209d3e40225b. No provisioning/physical install.

Original Electron QA was reopened with existing synthetic temp profile and no shared dependency rebuild, but selecting its full .app path again stalled CUA (reported41,121seconds, continuation expired). No actual original UI state accepted. Identified only QA main78152/server78142 stopped; original profile retained. Do not repeat this exact path selection. Native Swift/DeviceHub selection is responsive. No production Electron/owner native library touched.

## Next acceptance

Finish final38a all3 signatures; copied-artifact Mac rich table AX labels and no crash, phone initial selection anchor/repeatedclose/background/source route, LXX badge/numbering, rich saved note and unsupportedCompare. Keep external display, phone unsaved-draft snapshot, true VoiceOver/large type, Mac partial-selection mirror/laser/output controls and physical smoothness explicitly open. Update HANDOFF/CURRENT together and prepare owner receipt before final.

## Accepted refinements and newly reproduced reflow case

All3 owner38a,9418 and6396 builds/signatures pass. Actual38a Mac table exposes containerTable, headingPassage, headingObservation and fullcelltext instead of genericTablelabels; repeated AX traversal lives. Source9418 restores native textSelection while keeping explicitcontain: same richfixture opens and exposes actualcells with no recursion crash. Native menu LargerPresenterText changes160→180; Reset/decrease work. Synthetic equal/plus key sequences did not exercise keyboardincrease, literal=key is unsupported by CUA; do not call this a proven app shortcut failure. Hint now matches actual menu Command-equals. No new clipboard content proof.

Actual38a phone selected10 opens at top; repeat savedNote/Close, warmHome/return and unsupportedCompare pass. LXX header/ordinarynoedition, rich dictionary card/noMarkdown pass. Actual6396 clear+clipped edge removes previousverse drawing understatusclock, with10atreadingsafetop. Fontincrease16→17 keepsselectedpassagevisible but changes top to9. Rotationleft shifts to15 fromretainedpixeloffset: not accepted reflow. Root restoredportrait, SearchH7225/KJVA/Genesis3, Home/CaptureKeyboardOFF, then terminated onlyownedphoneapp for nextbuild. Sourceb51feab7 adds native visibleverse scrollidentity; requires actual manualscroll/resize/rotation acceptance before done.

Exact d9 hosted46386473940 completedSUCCESS; `/private/tmp/berean-presenter-d9-hosted-final-20261130.json`. Current6396 hosted46389815088 active, watcher96658. Subsequentsource/docs proof remains distinct. Final owner hash/signature rechecks after copied38aUI passed all3; Mac original3note content and phone notes/history/version hashes unchanged.

## b51 build passed, reflow did not

All3 b51 owner builds/signatures PASS,33706exit0, reflow-owner receipt. Actual copied phone b51 initial10top passes again, but Increase16→17 shows9top and rotateleft still jumps15. Thus native scrollPosition binding alone is insufficient; do not call it accepted reflow. Next captured-anchor viewport implementation pending. Phone restoredportrait/H7225Search/Home before rebuild. Owner note/history/version data untouched; no physical install.

## Final3468 local acceptance

All3 owner3468c55a builds/signatures/Dev identities/no-cloud groups PASS,93233exit0. Logs/receipt `/private/tmp/berean-presenter-anchor-owner-{mac,device,simulator}-20261129.log` and builds.json (script-date filenames), final ignored receipt should be current under20261130. Signing SHA unchanged. Source Mac/Shared inputs unchanged from9418 table/selection acceptance; new changes are iPhone viewport only.

Actual copied3468 phone: initial10top; Increase16→17 then landscape keeps10and11at top (previous15jump gone); three left rotations returnportrait with10top; Decrease/Close returns original Genesis10:10–11 selection. Captured target is local heading/verse, snapshot once in a size/font-keyed viewport; early native position reports cannot overwrite it. Manual scroll-away test failed at tool boundary (`phoneHub.scroll` noWindowsAvailable), so arbitrary-anchor/intra-verse/near-end behavior not claimed. Home/background/Note/LXX/unsupportedCompare acceptance comes from earlier same-feature source; final selection/reflow has own real UI proof. Restored portrait/SearchH7225/KJVA/Genesis3results/Home/CaptureKeyboardOFF. No new tab/history/note/version writes from Presenter.

## Final signatures/data/publication checkpoint

After final3468 copied UI tests, all3 owner executable hashes and strict/deep signatures match the ready receipt. Owner HEAD/source and clean tracked state verified, SigningSHA unchanged. Receipt refreshed in both owner and clone under20261130. `/private/tmp/berean-presenter-final-data-signatures-20261130.json` records PASS, original Mac3content hashes and exact phone full notes/history/version hashes unchanged (2/15/0);10rawtabrows/9active tabs remain. Source/temporary app copies are isolated, actual owner Dev process kept running. No physical install/provisioning.

Exact6396 hosted46389815088 completed SUCCESS; native/legacy and iPhone app compile pass, hostedMac build skipped existingXcodegate. Watcher96658 terminal0, structured `/private/tmp/berean-presenter-6396-hosted-final-20261130.json`. Final3468 and documentation held until that terminated; publish together, then new exact head checks remain pending. Do not restart any earlier watcher.
