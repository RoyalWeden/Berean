# Original Electron parity QA — November 29

## Actual result and isolation

Launched the existing Electron runtime using `BEREAN_QA_USER_DATA` pointed at a fresh temporary profile, with protocol-registration/debug-port overrides unset. Electron SQLite in-memory preflight passed ABI128. `electron-vite dev` built the local output and the workspace-local glass bridge loaded; renderer reached did-finish-load. The actual fresh database settings verified `vaultSync=false`, `vaultPath=""`, and no enabled sync engine setting. No owner database/settings/library were copied.

Profile pointer: `/private/tmp/berean-electron-qa-profile-20261129.path`; profile `/private/tmp/berean-electron-qa-20261129.KylqD0`; launch log `/private/tmp/berean-electron-qa-20261129.log`. Source DB `/private/tmp/berean-electron-qa-20261129.KylqD0/berean.db` is synthetic only.

This is not a claim that every write is contained in that profile. Original startup also uses development logs/early logs outside userData and read-only existence probes of its development iCloud folder when collecting sync status. Production library/sync/identity data was not changed. Unpackaged identity is development. Do not promise zero cloud probes for this existing app. Protocol registration is gated off in the chosen dev launch.

Shared node_modules dependencies resolve into `/Users/roywe/Berean/node_modules`. Do not rebuild/install/repair them for this QA: ordinary Node SQLite ABI137 was already unavailable while Electron ABI128 works. Only the workspace-local native glass bridge was built. No iCloud native module was built.

## Testing limit and cleanup

CUA expired while selecting the isolated Electron app (unknown/expired continuation). No usable UI state was returned; no fresh original-app interaction acceptance is claimed. Existing Vite log also contains PDF dependency import and dialog accessibility diagnostics; preserve them for later investigation, do not treat renderer startup as full parity acceptance.

Identified and stopped only QA main PID74963 and its development-server PID74936 with SIGTERM after exact command ownership checks. Subsequent ps confirmed both absent. Do not restart a live process simply because a UI tool times out. No other Electron/production app was quit. Temporary fixture retained for inspection. Native Mac QA was already quit; dedicated phone Simulator remains at Home with keyboard capture off.

## Resume

Read HANDOFF/CURRENT first. Confirm interface tooling works before launching again. Reuse documented `BEREAN_QA_USER_DATA` with a newly owned or clearly identified synthetic profile; never copy production settings or use the owner library. Inspect real Notes formatting/reference blocks, Presenter routing/follow, scoped-search and tab history, record exact behavior and compare native implementation. Do not use CDP/DOM or another UI-control path to bypass native interaction policy. Stop only the owned QA processes at the end.

## November30 — repeat selection failure, do not repeat path call

After native DeviceHub interface recovered, reopened only this owned synthetic Electron profile. Inventory listed running com.github.Electron; bundle-ID binding was ambiguous, full verified .app path call then stalled for a reported41,121seconds and expired. No usable Electron UI accepted. Only identified QA main78152/server78142 were stopped after exact command checks; owner Electron remained. No dependency rebuild/reset/CDP workaround. Native Swift and DeviceHub bindings work. Avoid this exact Electron selection call until the tool issue is resolved; pursue available native tasks and record original parity source evidence honestly.
