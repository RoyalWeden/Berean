# Baruch6 / Letter of Jeremiah — latest owner requirement

Owner explicitly requests these resolve to the same passage throughout the app, including references and opening either name. This is active implementation work, not completed.

Read-only bundled evidence: KJVA `BAR` chapter6 and Brenton `LJE` chapter1 each contain73 verses. Verse1 has the same epistle introduction, verse2 the same captivity opening, and verse73 the same concluding counsel with minor edition wording. Preserve73 one-to-one verse addresses; do not apply a Psalm/title offset. KJVA keeps the letter as Baruch6; Brenton stores it as its separate Letter of Jeremiah book. Existing `ChapterMap.mapChapter` maps numbers only and cannot change a book ID; current generated structural note warns rather than resolving the alias.

Implementation gates:

1. Add a tested shared native passage alias identity that projects BAR6↔LJE1 according to the requested Bible edition. Keep the legacy parser/golden output and stored IDs unchanged.
2. Integrate native typed/pasted/deep-link resolution and all reader open boundaries; respect explicit editions, verse/range/group coordinates. Bare Letter and single-chapter shorthand must resolve in the active/default edition.
3. Cross-book counterpart/Compare column mapping, availability and scroll/selection transfer must use the same mapping; preserve annotation and bookmark IDs.
4. Bible reads and reference previews must handle older alias spellings without editing corpus databases. Canonical note/tag/highlight/cross-reference queries must read both stored spellings without duplicate counts or writes/migration.
5. Verify Search, Notes/messages links, Go/CmdL, crossrefs, picker/counterpart and Compare on Mac and isolated iPhone. Test1,2,73 and a multi-verse range; BAR1–5, other books/texts and Psalm mapping must remain intact. Add package regression coverage using real services/synthetic stores.
6. Update parity/decisions/queue and HANDOFF+CURRENT with exact implemented/verified/open boundaries. Do not call this complete after a resolver-only change.

Current source before this request:6cc664ae (Compare headings/arrows), all3builds PASS,448shared tests PASS; source-specific new Compare/iPhone UI acceptance pending. Root owns integration. A fresh wholly synthetic iPhone simulator E6665EB1-F041-41F6-9339-15E91A8E310B is booted but not yet installed. Do not use an owner simulator/phone or rewrite production identities.

## Implementation checkpoint — root integration

Pure PassageAliases mapping, native Bible read adapters, edition-aware Compare availability/column addresses, typed/linked/open boundaries, built-in crossref source keys, Notes attachments/citations, merged tag indicators and same-edition highlight adapters are implemented in the working tree. Legacy APIs/golden parser, stored rows, deterministic IDs and schema remain unchanged. Native adapters preserve lookup keys for older annotation spellings and edit/remove existing highlight IDs rather than replacing them. Root caught and fixed automatic LJE parser forcing overriding explicit/preferred KJVA during review. Stock KJV lacks Apocrypha and is rejected by typed/linked resolution.

Four focused ReaderPassageAliasTests PASS against all73 real corpus rows in both editions and synthetic note/tag/highlight stores. Three PassageAliasTests previously PASS. New note crossref tests and full regression suite are running; integrated Mac build running. Actual UI alias/Compare matrix not yet verified. Source is uncommitted; do not substitute the earlier6cc build as this feature's evidence.

A helper/approval usage limit interrupted integration after initial code. Root continued local review, then resumed ordinary compiler-cache approval after the reported retry time; no reset, cache reset, model switch or approval bypass used. GitHub CI for earlier6cc is SUCCESS and draft24 remains OPEN against native/m6-navigation.

## Root integrated verification — source615f1d58 / bundled in3a76f569

459shared tests/110suitesPASS, including corpus endpoints and both73-row chapters, old highlight IDs, alias note/range counts, tags, incoming/outgoing citations and non-Bible isolation. Mac source and owner all3buildsPASS. Actual Mac CmdL `kjva: Letter of Jeremiah 1:73` opens Baruch6:73 in place at count6; Flip→LJE1:73 with scroll1 and selected73 retained. Compare then shows LJE1LXX andBAR6KJVA together at verses62–73 with73selected and fixed headers visible. CmdL `lxx: Baruch 6:2-3` resolves toLJE1:2–3 withboth selected. iPhone installed only on synthetic E666QA device, onboarding complete and real fresh Genesis screen verified; alias interactions remain next. No physical phone/owner libraries touched.
