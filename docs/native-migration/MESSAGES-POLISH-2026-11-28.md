# Messages controls and conversation selection — November 28, 2026

The owner reported four issues in native Messages on Mac and iPhone. The Unfiled chooser looked bulky, the composer used too much vertical space, Send sat out of line with the text input, and the selected conversation icon disappeared.

The original Mac and phone composers use a quiet icon, the destination title, and a small disclosure chevron. In All Messages, Unfiled means the next message has no named conversation. The native composer keeps that meaning and presents the options in a checkmarked platform menu. The current destination has a VoiceOver label and value, and the title stays on a single line.

The editor and Send now share the same compact row within the glass composer. They share a minimum height for single-line drafts, and Send remains at the bottom as the editor grows. iPhone keeps a 44-point-wide Send target and scales the row for larger type. The native text view still accepts multiline Markdown and keeps its eight-line height cap. The same destination, reply, disabling and keyboard shortcut paths apply. The selected conversation or pin glyph uses the system label color on a neutral system background so it stays distinct from the list selection. [Native implementation](../../apple/Shared/ChatViews.swift)

Swift syntax parsing passed for the Mac and iPhone Simulator targets. `git diff --check` passed. This implementation used source and static checks. The integrated builds and live interactions are tracked in the current handoff.

For live verification, use synthetic Messages on each platform. Open All Messages, confirm the destination menu checks Unfiled, select an existing named conversation, and reopen the menu to verify the changed value. Check empty, one-line, multiline and reply composers and verify Send stays aligned, then verify the chosen conversation receives the message. Inspect selected ordinary and pinned icons, including inactive Mac window selection and light and dark appearance. On iPhone, check the software keyboard, large Dynamic Type, VoiceOver and Reduce Transparency.
