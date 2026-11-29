# Rich Notes rendering — research and implementation

Owner asks for a better rich Notes appearance, with research, alongside visible Back/Full Search shortcuts. This is active work; build and new UI acceptance are required before claiming completion.

Primary references reviewed:

- [Apple Typography](https://developer.apple.com/design/human-interface-guidelines/typography): coherent typeface/hierarchy, legibility and scaling rather than many competing fonts.
- [Apple Notes formatting](https://support.apple.com/en-ie/guide/notes/apd1955d3b21/mac): distinct paragraph styles, lists, highlights, quotes and collapsible sections.
- [Apple Notes tables](https://support.apple.com/en-ca/guide/notes/apd0a136b9cc/4.13/mac/26): real cells and readable content, direct table editing/navigation and row/column operations.
- [Apple lists and tables](https://developer.apple.com/design/human-interface-guidelines/lists-and-tables): recognizable content at narrow widths, clear descriptive headings.

Implementation decisions (engineering, reversible):

1. Keep the user's selected Notes body font. Share a restrained heading scale and size-relative paragraph/heading rhythm across AppKit/UIKit editors; reserve monospace for code.
2. Separate rich-document density from link interactivity. Previously every `interactive:false` preview flattened headings to subheadline and limited each table cell to one line, even in a large half-window Notes preview. New `NotePreviewPresentation.document` preserves document hierarchy, full table cells and horizontal table scrolling while links remain disabled. Small cards keep compact density.
3. Use semibold heading hierarchy, quieter table-header fill, comfortable cell insets, slightly more paragraph space and restrained code surfaces. Retain real table borders and all existing copy/editing offsets; no stored Markdown or annotation identity changes.
4. Keep content surfaces quiet. Glass remains on floating navigation/controls; putting blur inside each paragraph/table would reduce contrast. This is an inference from Apple's typography/layout guidance, not a claim that Apple specifies Berean's exact dimensions.
5. Existing rich editing/Table actions and parser remain. Collapsible sections, deeper rich-block parity and large/wide RTL-table interaction remain in CC14; do not claim them implemented from this styling pass.

Validation pending: Mac+iPhone builds, actual heading/table/highlight/code Notes rendering, read-only palette preview and narrow/wide cell visibility. Shared parser/conformance suite459/110passed before these presentation-only edits; no new storage logic added. Verify actual source and UI; do not use the earlier3a76artifacts as proof of the pending style/shortcut/focus changes.
