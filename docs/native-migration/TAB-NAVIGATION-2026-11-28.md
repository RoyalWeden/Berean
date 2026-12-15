# Tab navigation — November 28

## Owner intent

Back/Forward stays within the tab being viewed. A new reader opened from Search, Notes or another document reference must be a new identity even if its passage is open. Explicit Go/Switch Tab may still focus an existing destination; CmdL replaces the current identity and keeps its own page history. Closing the active tab returns to the last used live tab in the current workspace. This direct steering supersedes older cross-tab return-stack/reuse preferences.

## Implementation in progress

- Replaced `TabHistoryEntry.tab` edges and source/destination Forward clearing with UI-free `TabNavigationHistory<Location>`, keyed by tab identity. In-place content/type restoration still uses the full existing `TabHistoryLocation`, including reader/Search/Compare/Notes viewports.
- Removed cross-tab return hooks from Go, history, reader, lexicon and document opening. Selecting another tab does not mutate page history.
- Active Close uses workspace MRU plus filtered global MRU, falling back to sidebar neighbors only with no live recent candidate. Does not record the transient neighbor as a visited tab. Closed histories are discarded; closing an inactive tab does not select it or its neighbor.
- `visitScripture` and Advanced Search result activation now default to a fresh reader. Note references and generic Scripture deep links inherit this behavior. Cross-reference activation also defaults to a fresh reader. Explicit Go/CmdL intent remains explicit.
- Lexicon entry traversal has a separate ephemeral reader/slot-local stack and Back/Verses action. Selecting a new verse clears that panel stack; no IDs or persisted schema added.

## Verification

Four package regression tests PASS using Swift's native build system: independent new-tab histories/source Forward retention, in-place type/viewport restoration, recent live close destinations with stale/foreign IDs, bounded stacks/closed-tab cleanup. Log `/private/tmp/berean-tab-navigation-native-20261128.log`. Initial default test build was stopped after a planning stall; not a passing result. Native-system test build used a separate scratch directory without deleting shared caches.

Mac/iPhone integrated builds and real interactions are pending. Do not present the package tests as full app workflow verification. Required UI matrix: Search→same already-open verse twice→two new identities; Note→same passage; A→B→C then close C/B; close inactive; spaces/workspaces; CmdL Search↔reader↔note/lexicon and Back/Forward restoring each viewport; source Forward after opening a reader; selected-verse lexicon→related entry→Back→Verses; pinned tabs and restored sessions.
