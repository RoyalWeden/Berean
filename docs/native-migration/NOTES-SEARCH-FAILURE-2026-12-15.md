# Native Notes search failures — December 15, 2026

Source and ready app commit **9b543ccc**; migration ACTIVE. Both owner and working clones retain the verified ready receipt and source-qualified build logs.

## Problem and changes

Main Notes FTS reads were swallowed by the best-effort shared search API. Native quick lookup could misreport an unavailable index as no matches or display only supplementary idiom hits. Native callers now use a strict complete-read API. Legacy callers retain their original best-effort behavior. No schema/source/sync changes.

Go To and desktop floating search own query/revision result snapshots, distinguish failures from successful empty results and offer Retry. Floating search no longer queries the database during body rendering. Nested Notes lookup and full Notes search also offer Retry without clearing the query or navigating. A disappeared selected note cannot fall through to activating another root action after a read failure. Top-anchored desktop Notes controls remain in place.

## Evidence so far

- The new all/any/phrase failure regression reproduced three failures with the original equivalent native lookup; after strict reads, both new test functions pass (four expanded cases).
- In-memory fault drops only the temporary test database FTS table, verifies no partial results and unchanged source notes, recreates the actual schema and retries the same query successfully.
- All **569 shared tests in 137 suites pass** on final source.
- The production `NoteLookupResult` initializer is extracted into `scripts/native/note-search/check.py`: missing library, cleared query, successful empty result, ordinary/idiom/Unicode matches, complete read failure, unchanged source and same-query/revision retry all pass. This harness is included in native CI.
- Both new functions pass on actual iOS27 SQLite: four expanded cases, zero failures/skips, xcresult summary confirmed.
- All3owner builds (device, Simulator, Mac), strict signatures, binary/debug-library hashes, Dev IDs, no cloud/groups and unchanged signing SHA pass. UI source parses. A cache-access restriction stopped initial default compiler-cache attempts; rerunning with normal compiler-cache access passed. No live job was restarted merely for an observation timeout.
- Exact original QA note/tab/session/workspace rows unchanged, both quick_checkOK; no failure triggers or owned recovery files. Owner normalDev70576 revalidated untouched. Mac10originaltabs/John3; phone10tabs includes the explicitly retained owned emptyNoteshost. No production/physical install/input/permission changes.
- Native UI testing tool remains unavailable: no new click, focus, keyboard, geometry or hover acceptance claimed. Original QA data and lifecycle unchanged from a994; retain the owned empty phone Notes host until UI cleanup is possible. No input/permissions changed.

## Next checks / delegated follow-up

Builds, shared suite, actual iOS SQLite and snapshot harness are complete. CC54 is ready, not externally dispatched. When native UI returns, induce an isolated Notes read failure, verify top controls stay fixed, Retry retains query/scope/selection and successful empty results differ from error. Test Go To, Cmd+L, root/nested floating search, keyboard focus, query changes, revisions and no accidental navigation. Close only the owned empty phone Notes host; restore original nine tabs/Alias and Home/Capture OFF. Do not use direct tab SQL as UI cleanup.

Local logs: ignored `build/apple/qa-evidence/20261212/notes-search-{before,after,full,harness,ios}.log`; ready receipt `owner-ready-notes-search-final.json`, exact original-row proof `notes-search-data-proof.json`, source-qualified build logs `owner-{device,simulator,mac}-9b543ccc.log`, platform summary `notes-search-ios-summary.json`. Earlier checkpoint8af hosted legacy job is SUCCESS, native still IN_PROGRESS at latest observation; new source needs its own hosted run.

## Current limits

No fresh native UI acceptance is inferred from source checks or service tests. Retry click/focus, current-tab query race, largest-type and accessibility breadth remain CC54 work. Existing reader dash/action-bar behavior is unchanged. The earlier Mac-only top-anchoring fix1043a842 was accepted for matching, no-match and Clear; this follow-up keeps that structure. The generic error message exposes no database details. No automatic index repair or data mutation is performed by Retry.
