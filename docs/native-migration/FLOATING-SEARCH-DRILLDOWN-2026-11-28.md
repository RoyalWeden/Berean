# Floating Search drill-in — owner request and implementation brief

Latest owner request: when a Search Texts, Search Notes, or another suitable search action is selected, Tab should explore some results inside the floating search. Advertise Tab in the bottom action area only when applicable. Notes must have a right-hand rich preview with roughly equal list/preview halves. Provide an obvious way back to the general floating search. This remains ACTIVE/pending implementation; do not report the research as delivery.

Official inspiration checked: [Raycast Search Bar](https://manual.raycast.com/search-bar), [List detail](https://developers.raycast.com/api-reference/user-interface/list), [Navigation](https://developers.raycast.com/api-reference/user-interface/navigation). Relevant patterns are one stable search field, selected-result primary/context actions, a detail area associated with list selection, and explicit navigation back through pushed views. Tab as Berean's drill-in shortcut is the owner's requested interaction, not a claim about Raycast's exact default key behavior.

Design/acceptance:

- Keep one anchored query header and bottom action bar; avoid top movement or changing window size as results load. Retain current glass surface/contrast/accessibility preferences.
- Root selected Search Texts/Notes rows show `Browse Results ⇥` in the footer. Tab and clicking that action enter the appropriate mode. Keep Enter as the primary full-tab action and CmdK for contextual actions. Only advertise actions that work.
- Nested mode has a compact Back/breadcrumb control, scoped query field, result counts/loading/empty state and keyboard↑↓/hover selection. Back/Escape or ShiftTab returns to root with query, selected row and original Go/CmdL/NewTab intent retained.
- Notes mode uses a split list/right rich read-only preview; heading/body/tables/highlights/code render through established native preview components. Avoid editing, changing actual selected tabs, firing reference actions or saving data during preview alone. Open/Enter respects original intent and guards deleted/stale notes.
- Scripture mode shows bounded results with reference/edition/snippet and a full-search action; reference activation follows new explicit fresh-document-tab rules except CmdL's current-tab intent. Lexicon search can gain the same drill-in if existing services support it safely.
- Debounce/cancel asynchronous searches and previews; snapshot scope/query/revision so stale work cannot replace a newer result. Preserve keyboard focus after Back and mouse activation. No-results do not vertically recenter header/footer.
- Verify synthetic Mac root→Notes/Text→Back, Tab/footer visibility, Enter/current/new-tab intent, long queries, hover↑↓ changes/preview, no-results, source deletion/edit, cancellation, and CmdK/Escape. Follow with mobile adaptation only where the component is actually used; don't impose desktop split chrome onto phone Go.

Implementation locus: Shared/StudyInspector.swift CommandPalette/PaletteQueryField and CommandSearch.swift; source references already inspected. Root currently finishing shared Baruch6↔LJE1 semantics and native Compare/mobile checks. Preserve all new requests in HANDOFF/CURRENT and AI-WORK-QUEUE; helpers are not live and a helper usage limit must not be bypassed/reset.
