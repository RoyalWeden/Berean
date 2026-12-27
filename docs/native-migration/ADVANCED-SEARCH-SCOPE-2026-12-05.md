# Advanced Search scope usability — December5

## Owner priority and implementation underway

Owner reaffirmed that text/book/chapter filters must be really easy to navigate and select. Keep existing search capability/canonical identities/legacy persisted keys, twoMac/threephonebookcolumns with large-type fallback. Codex UI worker owns ScriptureSearchView.swift scope picker and root scope callbacks; parent handles review, builds, realMac/phone acceptance and docs. No new source/build acceptance yet. Last ready e291 Notes builds remain install-ready.

## Confirmed baseline problem

Actual copied028Mac in repaired disposable codex-notes-readfailure-20261205 (AdvancedSearch source unchanged through e291): existingSearchtab→H7225→scopeKJVA→BooksGenesis→NewTestament group. Picker retains Genesis+NT simultaneously; parent results say NoResults/None of selected books are in current text or testament scope. Count-only footer hides book name. Oldpicker always opens Texts even with activeBooks/Chapter. Baseline invalid legacycombination intentionally retained in clone Search tab for fresh UI retest, appquit; production/originalQA untouched.

## Approved design

- Reopen Chapter for activechapter, Books for explicitbooks/testament, Texts otherwise. Keep choices easy to find with names and individual removal, clear actions and a Selected view, including unavailable old selections.
- Separate LOCAL browsing All/OT/NT/Apocrypha/Other/Selected from appliedsearchscope. Browsing never changesresults. Explicit SearchAll[group] atomically replaces book/chapter constraints and removes hidden editionfocus, preserving texts/query/options. Individual book choices explicitly replace group restriction, preserving chapter only for its exactsinglebook. Savedcombinedscope remains separatelyvisible/clearable, never silently discarded on open.
- Search book names/shortnames/IDs/editionaliases before deduplication; searching should not hide a match just because it appears outside a local browsedcategory. Bothtextsections visible with clear preset selection actions. ModestMacpopover620×660 keeps book area useful; phone staysnative/minimal/44pttargets.
- Preservechapter/prologue/Baruch6Letteralias/onebook cases, query/history/scroll state and fields. Build smaller opaque helpers to staywithin olderSwiftCItypecheckbudget.

## Acceptance to run

Mac+iPhone currentGEN+NT readability/clear; BrowseNTdoesnotchangeGENscope; explicitwholeNTclearsGEN/chapter; chooseJohnclearsgroup; multiselect/remove/clear/Selected; textswitch withunavailablebook cleanup; actualchapter/prologue selection; reopenstartsrightpage; keyboarddismissal; no clippingsmallwidth/longnames. Record exact tabJSON/filtercounts, actual pointer/AXactions and remainingVO/largetype/physical limitations. No physical install orproductionDB/schema/signing/corpuschanges.

## Source ca603 and partial Mac acceptance, December6

ca603b34 all3ownerbuilds/signatures PASS20174terminal0. NewMacpicker reopensBooks forlegacyGEN+NT scope; namedGenesis/NTchips andoutside-scope warning visible. Clearoldverse-tagsfirst, removeNTchip→Genesis3results. BrowseNTlocallypreservesGEN3results; explicitSearchAllNTclearsGEN andshowsNT0forHebrewH7225. John tileclearsNTlimit. FindSongofSongsresolvesSongofSolomon acrosslocalNTbrowse; keyboardGenesisqueryworks afterproperRaise/focus. AddGENtoJohn→2namedchips/Selected2; Selectedgridshowsboth; removeGEN→Johnonly; ClearBooks→AllBooks/Selected0disabled and49KJVAresults. Source/actualDBlegacyfilters validated.

Owner requested desktopalignment. Actualscreenshot showsBrowse nativepopup baseline about9ptaboveSelected becauseFlowLayouttopaligns differentcontrolheights. Newpendingpatch usesMaccenteredHStack withopaquehelpers/nativeheightframe; phonewrappingunchanged. Findresultidentitynowincludesactualterm sochangingfindresetslistbutnotTextField. SearchOptionsintrinsiclabelalignmentneedslivevisualcheck. No newalignmentbuild/phonepickeracceptanceyet. MacQAquitaftervisualreview, repairedcloneSearchH7225/KJVA49results.

## December7 owner-directed replacement — source75e6c5cd
The earlier two-step local Browse + SearchAll group design is superseded. Owner explicitly wants direct testament choices and OT→Apocrypha→NT order. f9b5a78e applies groups atomically, with AllBooks clearing restrictions, shared-width adaptive buttons and Selected review retained. Absent standard groups remain visible/disabled; book name search spans selected texts, choosing a book clears the group. Chapter book list uses the same section ordering. iPhone scope Find floats in a bottom glass capsule with44pt clear/keyboard-dismiss targets; Mac top Find retained.75e6c5cd orders shared PassagePicker groups identically. All3ownerbuilds/deep strict signatures PASS21626terminal0; actual new phone layout/keyboard/large-type acceptance still pending.56 desktop SearchOptions has fixed label columns; actual visual check pending.

## Actual acceptance and overlay refinement — December 7

Mac copied source75e6c5cd, profile `codex-notes-readfailure-20261205`:
- Search Options labels and native values share columns; controls align and remain fully visible. The popover still has spare vertical space; shrinking it was deliberately not guessed.
- Books shows All Books, Old Testament, Apocrypha, New Testament and Selected in one aligned row, with two book columns. Apocrypha applies immediately and shows its books; All Books restores the KJVA49 H7225 results. Scope/footer/top Find retain the desktop layout. Copied app quit after restoring KJVA/all books.

iPhone dedicated D50, source75e6c5cd:
- Texts list exposes Bible and other writings. Books uses aligned equal-width controls and three book columns. Direct Apocrypha and New Testament apply without a second menu, selected group is visible, and choosing New Testament clears the prior single-book restriction.
- Bottom glass Find stays above the software keyboard. `Song of Songs` finds Song of Solomon even from Apocrypha; selecting the book clears the incompatible group. Selection dismisses the keyboard. Reset returns to Texts, clears Find and disables Reset.
- Owner clarified that search must actually overlay content and free space. **90556d93 supersedes75's reserved safe-area footer:** the glass field overlays the list; content-only bottom margin lets final rows scroll clear. Phone Divider/summary footer removed, chapter removal retained as a named chip. Mac layout unchanged. Actual905 keyboard/last-row acceptance pending;75 evidence must not be presented as proof of905 overlay.

Not yet accepted: large accessibility text, VoiceOver, real hardware, final-row drag under905 overlay, wider root/list rollout. Main Advanced Search query field and the root Tabs/Go/More dock are not relocated by this slice. CC30 prepares a single coherent bottom region for those later surfaces.

### Actual905 overlay acceptance
Dedicated D50 on905: text list now extends behind the capsule (Epistle row visible through the glass). Actual drag from list lower area upward reaches **2 Baruch**, the final text, fully above the field; no footer consumes list height. FindElijah stays above the software keyboard with matching Apocalypse of Elijah visible. Explicit keyboard-dismiss preservesElijah and removeskeyboard; Clear then Done returns without selecting atext. No full-width blur/opaque bar introduced. Large-type/landscape/VoiceOver remain open. Source-qualified owner905 receipt/logs retained underqa-evidence/20261207 before the next build overwrites common temporary files.
