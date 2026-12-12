# iPhone Go must stay in the current tab — December6

## Owner report and confirmed reproduction

Owner says Go sometimes creates a new tab and should not. Actual E666 sourcee291: SearchH7225/Genesis3results,9tabs→dockGo (headingGo, notNewTab)→PDFs shortcut opensPDF library and10tabs. Closed ONLY newownedPDFstab, restoredSearch3results/9tabs/Home. This is not merely a source hypothesis or wrongsheetmode.

Cause: GoSheet passesreuseTab!newTab but generally omits preferActiveTab. Reuse scans the destinationtype/space, can edit/switchanother tab, or createsonewhenno compatibletargetexists. IOSRoot's GoRequest already carriespresentation+newTab together; keepit.

## Implementation in progress / source scope

All ordinary Go routes now prefer current: typed passage, submit, recents, Scripture/Notes/History/Tags/PDF/Lexicon/Today shortcuts, notehits, Scripture/Lexicon searches and transcript hits. NewNote creates the record without automatic editor navigation, then opens it with current/new intent. ExplicitNewTab stillcreatesa separateID. Non-tabStudyTrail/Messages/Ask remain surfaces; namedOtherWorkspace rows explicitlyswitchthere; archivedrestoration is labeledRestoreinNewTab and preservesexistingarchive semantics.

PDFlibrary/currentYT preference precedesexactelsewhere reuse. PDFdocument→library clearspdfId/page/title; explicitsamekindPDFvisit recordspreviousdestinationwithoutpage-scrollhistoryspam. YouTubehelperspreservedefaultcallers buthonorexplicitcurrent/new intent. Per-tab process-onlyYouTubevisitepoch invalidates stalecachedPage/load/callback ownership whencontent isreplacedorhistoryrestored; rootskeyonlyYTview byvisit. PassiveYTtabreturnsretainplayer. ExplicitchangedvideoGo/currentPDFdoc→libraryrecordauxiliaryhistory. LiveYTmedia/timestamp/SPA casesremainunverified untilactualchecks; no genericlocationkey/schema changes.

## Next acceptance

Parentreviews/buildsall3, then dedicatedE666ownednavigationhost: recordexacttabID+activeIDset; Go passage/Strongs/search/notes/History/PDF/YouTube-local-home acrosskinds andalready-open targets mustkeepownedID/count. Repeat/recents/Return andalternateNewTab→Go presentations; explicitNewTab mustaddexactlyone. Back/Forwardreturntype/state; title/contenteditofownednewNote beforeGo shouldsavecorrectnote. Keeporiginalnote rows/Compare IDs andall9originaltabs unchanged. Actualnetwork/transcriptvideo andsamekindPDFdocumentrequireseparatefixtures ifnotavailable; donotclaimuntestedmatrix. Finalownerreadybuilds/HANDOFF/CURRENT/data/signaturesrequiredbeforehandover.

## Actual dedicated-device routing acceptance — December 7

The owner was interacting with E666. Created a separate iPhone17Pro iOS27 Simulator **D50FC812-E793-448E-9E89-E1B7D4A869B3**, online-backed up only the synthetic library into its new container, quick_check OK, no changes to the source device.

Source56a0ce19: duplicated one synthetic Scripture tab using More → Tab Actions → Duplicate, creating owned host **3997cc1d-ae3b-4c10-8cea-f8b3c56b842a** and ten total tabs. PDF-library navigation happened before the settled Go-sheet observation, so count/DB are useful but that initial tap sequence is not a clean standalone acceptance. Then explicit settled Go heading and actions verified PDF → Notes, Notes → H7225, H7225 → existing QA Alias Blocks, Alias note → Genesis20:3. Count stays ten; database read confirms owned3997 host became H7225 while original91b H7225 remains intact.

After installing75e6c5cd (Go code unchanged), explicit Go → H7225 → Search for H7225 replaces the same host and shows49 results/ten tabs. More → Back restores Genesis20 with selected verse3; More → Forward restores H7225 search/49 results/ten tabs. History tested within the current launch; earlier visits were before the build update, not a cold-history acceptance.

Evidence: `build/apple/qa-evidence/20261207/go-dedicated-lexicon.json`. No note content edits were made. Final full host/original-ID and note-hash comparison pending. Still open: NewTab/Go alternation, NewNote save and pin cases, recents/Return, Tags/History/YT destinations, same-kind PDFdocument and live YouTube video/transcript/time/SPA behavior. Do not claim the entire route matrix from these scoped checks.

### Clean PDF reproduction and New Tab distinction accepted on905
Settled Go heading → PDFs from H7225 Search retains ten tabs and host3997, nowPDFs. Tabs sheet actual upward drag reaches workspace NewTab action. NewTab heading → PDFs creates exactly one additional tab (eleven total), even though3997PDFs already exists. That new host **18063ad4-9691-40ea-89ca-c2244d1d677b** → ordinaryGo heading → Genesis10 becomesScripture while count stays eleven; original2c820Genesis10 remains unchanged. Read-only DB confirms both owned hosts, all nine original tab sync states, all three full note rows and quick_check unchanged/OK. Evidence `qa-evidence/20261207/go-newtab-current-acceptance.json`. This accepts the tested NewTab→Go alternation and already-open-target priority; pin/NewNote/Return/recents/liveYouTube/PDFdocument remain open. Owned two extra hosts are retained only on the new disposableD50 Simulator for continuation. E666 was not restored to an obsolete baseline.

Final105 cleanup supersedes retained-extra note above: closed owned18063 and3997 through More → TabActions → Close, returning to originalLetterJeremiah1:5/nine tabs. All original nine sync rows and all three full note rows match the captured baseline, quick_checkOK. D50 is portrait/Home/CaptureKeyboardOFF; sourceE666 untouched. `qa-evidence/20261207/go-floating-final-data.json`.
