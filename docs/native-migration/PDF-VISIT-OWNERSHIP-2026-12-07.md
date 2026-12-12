# PDF page ownership during same-tab Go — December 7

## Source-supported issue found at final review

The new Go route intentionally retains the tab ID when changing content kinds. The old PdfReaderView `savePage` task sleeps400ms and then checks only the page number in that ID. It can outlive its document and write an old page into Scripture, another document, or the PDF library. A page event followed immediately by Go can also leave history with the previous persisted page. This is a source-supported race; no precise sub400ms UI reproduction is claimed.

Fix in progress: process-local PDF document visits, callback ownership by type/document/visit, immediate ignored live-page sampling with the existing model's coalesced persistence, history snapshots including the live page, and fresh native reader identity on explicit restore. No schema, corpus, sync field or production library changes. Verify ordering so invalidating an old visit cannot discard the last page before history capture. Deferred PDFKit initial placement must also reject old visits; observers must detach safely.

## Synthetic fixture and isolation

Four-page locally generated PDF, each page explicitly labelled synthetic, with four outline destinations:
`/private/tmp/Berean-QA-Page-Visit-20261207.pdf`
SHA256 `b9d53da734d5e34300c02348725634b50eb5f33b486631d809fb7bd66906c77d`.
Imported through actual Mac UI only in profile `codex-notes-readfailure-20261205`; baseline copied105 app quit afterward. Import creates a document tab in addition to the new library tab (12 total, original10 retained).

- Owned library tab: `da4a0b99-b8d2-4aed-870a-db74e6c1d372`
- Owned document tab: `7531aeb2-fff3-4b38-b80c-2182bdb732d0`
- Owned PDF record: `6ea19cdb-f9bd-4f11-8c2f-30ae88496bb1`

The synthetic PDF/file may remain in this disposable profile for future checks. Close only the two owned extra tabs after acceptance; never purge owner content. Target checks: page3→CmdL Scripture→Back restores page3, document→library→Back preserves the current page, cold restoration, exact tab counts/IDs and unchanged original note contents. Full rapid native callback/media race injection and physical iPhone remain open. Builds/UI acceptance pending; do not claim this fix from earlier105 receipts.

## Implemented source1fb1d340 /0cd3c916, awaiting acceptance
Model owns a process-only PdfDocumentVisit(tabID,pdfID,epoch) and ignored latest-page samples. Existing scheduled save folds valid samples into matching tabs; history/archive snapshots fold them immediately before invalidation. Type/document replacement, explicit restored visits and changed explicit page links advance the epoch; normal page events do not. PdfTabView keys the native reader by visit. The redundant400ms view Task is removed. PDFKit callbacks require matching visit and controller/native-view identity; detached observers are removed; weak pending initial placement also validates stage and PDFDocument identity. Close retains an epoch tombstone for ID-reusing archive restore. No persisted epoch/schema changes. Mac/iPhone SDK parses and diff-check pass; runner48924 owns full builds. UI/physical claims pending.

## Actual0cd acceptance and final data
All three owner builds and strict deep signatures PASS, runner48924 terminal0. Actual copied Mac0cd: OutlineQA Page3 (toolbar3of4) → CmdL PDFs keeps12tabs and replaces the same owned document host despite another library tab already open; Back renders Page3/3of4. CmdLGenesis20:3 replaces that same host, Back restoresPage3. Archive removes the owned document (11tabs), Undo restores it (12), clicking restored tab shows3of4. Quit and correctly isolated cold relaunch retainsPage3. Closed owned document and library tabs through their context menus, leaving original10/SearchH7225/KJVA49; appquit. Original10 tab sync rows and3note titles/content match the prior baseline, quick_checkOK. Only owned PDF record/file remains. `qa-evidence/20261207/pdf-visit-final-data.json`, all3source-qualified build logs and ready receipt.

This is normal-paced real UI acceptance, not deterministic sub400ms native callback injection. iPhone PDF runtime, malformed PDFs, rapid restore/resize and deeper bookmark/highlight behavior remain open. No production library or physical install.
