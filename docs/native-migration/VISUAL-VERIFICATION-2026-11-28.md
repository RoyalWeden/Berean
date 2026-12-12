# November28 isolated native UI evidence

App source204dcb2e, `/private/tmp/Berean-Navigation-QA-20261128.app`, profile `codex-navigation-20261128`. UI access was unavailable initially (`cgWindowNotFound`), then owner reported it restored and actual CUA interaction checks resumed. Regular owner Mac1305 was not operated. This report supersedes the earlier blocked-only checkpoint; no broad all-feature acceptance claim.

## Mac checks observed PASS

- Fresh onboarding, default KJVA and desktop reader opened with one synthetic tab.
- CmdT Romans8:1 created second tab with Back disabled. CmdL prefilled/selected Romans8:1; entering John3:16 changed the same tab, count2. Back restored Romans8 scroll0.0050697085, Forward restored John3 scroll0.7084210526.
- From Romans after Back, opened Psalm23 then closed it: returned Romans; its Forward to John3 remained intact.
- Selected Genesis, inserted Psalm23 between Genesis and John3 in sidebar, closed Psalm: returned Genesis (MRU), not next-row John3.
- Search `only begotten Son` yielded6results. John3:16 was already open. Clicking it twice from Search raised tab count3→4→5 with distinct simultaneous John3 tabs. Closing newest returned Search. CmdL H776 changed Search to Lexicon in place at count4; Back restored the same6-result Search and Forward enabled.
- Selected Genesis1:1, opened Lexicon panel, clicked H776 from its larger inline links. Panel showed Verses; H777 related entry showed Back; Back returned H776; Verses returned selected-word list. Compact entry and related definitions wrapped within the visible panel. Individual hover appearance, very narrow panels and large text still require explicit checks.
- Presenter opened via ⇧⌘B. Main keyboard PageDown changed reader viewport to later verses; Presenter showed19–21, scroll0.5995401818. Pause held exactly that position while source PageUp returned to0; Resume restored Presenter0. Screenshot showed title-free content, two bottom-right floating groups and no separate top bar. Continuous wheel/momentum sampling, intra-verse crop/reflow, multi-source switching and invisible-strip drag remain open. CUA wheel actions did not establish movement; do not count them as passes.
- Created one owned note `QA Navigation Print` with heading, John3:16/H776, a table, bold and `==highlight==`. CmdP opened system preview for its saved title/content: screenshot showed real table borders/cells, heading, bold Love, yellow Remember this, no raw Markdown. Cancelled without printing. Clicking its John3:16 link created a new sixth tab despite existing copies; explicit note-return control returned to this note.
- Messages opened through sidebar. Unfiled is compact and editor/Send align. Created one empty synthetic conversation; selected speech-bubble icon remained visible. Entered a two-line draft, observed compact growth/alignment and enabled Send, then cleared draft and closed window. No message sent.
- Desktop picker retained three panes and KJVA two-column books/section shortcuts. Text-list AX row actions did not select Brenton in this probe; direct coordinates could not resolve native windows. No LXX live-coverage pass yet. Added explicit text choice label/identifier/default accessibility action for the next build.

## Defects found / follow-ups

- Presenter beside sidebar navigation fell into toolbar overflow at default240 sidebar width. Follow-up moves it beside the sidebar study tools; collapsed-sidebar toolbar retains a launcher. Must verify latest build visually.
- Focused print raw closure matches the earlier Presenter idle-update risk pattern. Follow-up uses a data-equatable command with editor identity, live title/body and verified blocks, ignoring closure identity. Runtime idle measurement and CmdP recheck required after build.
- Nested/mismatched code fences could disagree between automatic blocks/live editing/preview. Shared NoteCodeFence and5regressions now cover short/different/unclosed markers and slash completion; full suite pending. Print filters literal code and re-encodes only supported local image bytes, escapes attributes.

All new source must receive fresh owner Mac, Simulator and signed-device builds/signatures before handover. iPhone interactions, remaining picker cases and broader matrices remain open. Final QA data/IDs and publication receipt must be recorded with HANDOFF/CURRENT.

## Final41 cold recheck

All six tabs and the owned note retained. Presenter footer button is directly exposed at default239 sidebar width and opens the audience window; with sidebar hidden the toolbar exposes a Presenter button. CmdP in Scripture did not open a panel; selecting the ready note then CmdP opened the print panel, Cancel returned correctly. Text-choice AX still reported outline rows despite explicit action, so f78b7285 changes only the desktop text column to a ScrollView of real buttons, preserving three panes. iPhone keeps its native list. Latest f78 build/selection check pending.

Five shared fence regressions PASS; full448tests/107suites PASS in29.230s (`/private/tmp/berean-full-fence-20261128.log`). First focused compile revealed a slash-completion reference to the removed regex; updated it to the shared fence boundary, then focused/full checks passed. No cache reset. One helper review reached its usage limit; root completed the fixes without a reset.

## f78 desktop picker acceptance

All3 f78 builds PASS. Native button `passage-text-lxx` now activates directly: Books80→53, one OldTestament and one Apocrypha heading, no empty NT. AX ScrollDown exposes3Maccabees,4Maccabees,PrayerofManasses,Baruch,LetterofJeremiah,Susanna,Bel. Letter click opens LXXLJE1 directly and history Back returns Genesis. Three-pane desktop layout retained.

Compare toggles to alignedKJVA/LXX correctly and no duplicate primary picker is exposed, but selected-verse restoration scrolls column headings offscreen.6cc664ae fixes this by placing shared column headers above their scroll viewport and using per-column glass passage/chapter-arrow controls. Existing independent panes already had non-scrolling headers; those receive the same controls. Preserve source/verse identities, book chapter availability checks and the established mutation path. Bumped the layout rendering fingerprint so old exact-pixel crops fall back to semantic bookmarks. Tests/builds/UI status for6cc are tracked in HANDOFF/CURRENT.

## 3a76 — real Mac palette and alias interactions / synthetic iPhone
Mac NotesTab/right rich preview renders heading/table/bold/highlight; Empty scoped query→Escape/roottext+rowrestore; ShiftTabBack; loaded CmdKActions; ReturnNote at6tabs. CmdL→TextsTab→John1:18 changescurrent6thtab; Back restoresnote. NormalGo→TextsTab→already-openJohn3:16 fresh7thtab, Close returnsLJEsource6tabs. AliasKJVAexplicitLetter1:73→BAR6:73, Flip→LJE1:73selected/scroll1, Comparebothcolumns61–73matchandheadersstayvisible; explicitLXXBaruch6:2–3 mapsLJE1andselectsboth.

New syntheticE666iPhone installed/booted3a76 and onboarding completed withoutphone/ownerSimulator access. Go `kjva: Letter of Jeremiah 1:73` opensBAR6:73 withactionbar/Clearselectionlabel; FlipshowsLJE1longpassagetitlefitstwoline, selectedLXXtoggle; ComparebothcolumnsBAR6KJVA/LJE1LXXretainselected73. ActualscreenshotfoundComparepilltitlesunreadablyfragmented('Let-te…','Baruc…'); boundedphoneonlyheaderfixactive. Onboardingtipsrequireindividualdismissalandcanobscuretestcontrols; do not mistake themforfailedactions.

OnebatchedMacrapidCmdK+typing+Tabdropped'on'prefix. Nativeactive-editor/stalemodelwritefixandexplicitEscBack/CmdReturnFullSearcharecompiledbutuncommitted; liveverificationpending. No productionwrites/messages/physicalinstall.

## Final shortcut, Notes and phone-header checks

Shown Back Esc and Full Search CmdReturn verified in real Mac screenshots. CmdReturn from Texts drill opens Search tab with full six results; CmdReturn from Notes drill opens Notes search with retained QA Navigation query. Three batched rapid open→type→Tab strings matched exactly. Two synthetic notes now exist; eight QA tabs and one empty conversation remain. New mixed-format fixture QA Rich Formatting demonstrates native heading/body/font/bold/italic/highlight/quote/list/table/code. Code John3:16 no longer links. Initial long table cell ellipsis/wrap clipping was reproduced and corrected; final7b measured-cell screenshot shows complete sentence inside its grid border.

Actual phone7d screenshot shows entire Letter of Jeremiah1 and Baruch6 titles in separate glass passage pills with previous/next/actions below; no hyphenated fragments. Selected73 remains in matching LXX/KJVA columns. Final7b owner all3 builds and strict signatures/Dev identities PASS. No physical phone install. Broad gesture, hover/narrow/RTL, source-note deletion/stale preview, Presenter physical/reflow and long-session performance cases remain open.

## Final synthetic iPhone follow-up
Final7b app installed and launched on E666. Alias Compare state retained after update. Created a synthetic note; remote Group setValue/typeText did not alter the UIKit editor even with keyboard capture. Direct on-screen H/i taps entered Hi. Restored Device Hub Capture Keyboard to its original off state and used Home to background/save. Rich iPhone formatted-content acceptance remains open; this is tool-input evidence, not proof of an app typing defect. No physical-phone or owner-library actions.

Published6ff82f2f; exact-head run46240418021 in progress at checkpoint. Final status note is documentation-only. Discover current exact head/run before reporting hosted success.
