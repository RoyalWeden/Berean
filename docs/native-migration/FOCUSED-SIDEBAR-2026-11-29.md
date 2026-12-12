# Focused Mac sidebar shortcut — November29

## Problem and implementation

MacRootView owns its sidebar visibility as local State, but ControlCommandS incremented one AppModel.sidebarToggleRequest observed by every mounted root. Actual b299 synthetic QA with two Window-menu entries reproduced both sidebars changing. Source a904f054 removes that broadcast and publishes each root's Binding<NavigationSplitViewVisibility> through focusedSceneValue. The command requires the focused study scene and its binding, keeps the existing animation/shortcut, and changes only that binding. Toolbar grouping/placement and saved tabs/workspaces are unchanged by the fix.

## Actual final a904 Mac acceptance

Built owner Mac and copied with strict signature verification to existing temporary QA app; explicit --qa-library --qa-profile codex-navigation-20261128. Restored owned Alias tab via NewTab/search existing note after CmdW had closed its old tab; notes were never deleted. CmdN opens a second study window. Distinct widths identify original1441 vs new999: toggling new window hides only its sidebar; selecting original Window-menu entry shows its sidebar still visible. Toggling original does not change new window. Restored new sidebar, ShiftCommandW closes only extra window, original remains hidden with ShowSidebar/Back/Forward controls reachable. Restored original sidebar.

Opened Presenter: View→ToggleSidebar is disabled; ControlCommandS does not change study sidebar. Closed with ShiftCommandW. Opened Messages: same disabled command and no sidebar change. No messages sent. Closed Messages, dismissed the native menu with its exposed Cancel action (Escape alone can leave a stale menu AX tree), verified original sidebar visible and only one study Window-menu entry, then quit QA gracefully. Final3QA notes/10tabs, active Alias; all three note content hashes verified unchanged again after cleanup.

## Scope and remaining work

This fixes one per-window command only. AppModel active-tab/navigation and arbitrary split panes/window persistence remain DX05. Do not interpret focused sidebar binding as a complete multiwindow architecture. No schema, corpus, production library, owner identity, sync or signing changes. Shared484tests remain valid; all3 owner a904 builds/signatures PASS (99796exit0). Subsequent Compare-only source647d9dc8 all3 owner builds/signatures also pass; exact hosted proof remains pending.
