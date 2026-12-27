import SwiftUI
import AppKit
import UniformTypeIdentifiers
import BereanNotes
import BereanReference

/// The Mac notes editor (ADR-0014): formatted while you type, no visible Markdown. The text storage holds the note's
/// Markdown verbatim; `MarkdownLiveSpans` decides the styling, hidden markup becomes null glyphs (no width, no caret
/// stops), list markers draw as bullets. ⌘B / ⌘I / ⌘U / ⇧⌘X / ⇧⌘H and Format ▸ Heading wrap the selection in markup;
/// Copy puts formatted text (RTF), plain text and the Markdown source (for pasting back into a note);
/// Copy as Plain Text (⌥⇧⌘C) puts the readable text only.
struct RichNoteEditor: NSViewRepresentable {
    @Binding var text: String
    var fontSize: CGFloat = NSFont.systemFontSize
    var fontFamily = "system"
    var detectVerseReferences = true
    var detectStrongsReferences = true
    var scriptureBlocks: [NoteScriptureBlock] = []
    var hermasEdition = HermasText.robertsDonaldson
    var spellCheck = true
    var formatRequest: NoteFormatRequest? = nil
    var onWikiLinkQuery: (NoteWikiLinkCompletion?) -> Void = { _ in }
    var onWikiLinkAnchor: (CGRect) -> Void = { _ in }
    var onReferenceCompletion: (NoteReferenceCompletion?) -> Void = { _ in }
    var onSlashCompletion: (NoteSlashCompletion?) -> Void = { _ in }
    var onTableContext: (Bool) -> Void = { _ in }
    var onWikiLinkCommand: (NoteWikiLinkCommand) -> Bool = { _ in false }
    var onLink: (URL) -> Void = { _ in }
    var reportsScrollFraction = false
    /// Proportional vertical scroll position (0…1) when following starts or the visible region moves.
    var onScrollFraction: (Double) -> Void = { _ in }
    var referenceContext = ""
    var onReferencePreview: @MainActor (URL) async -> NoteReferencePreview? = { _ in nil }
    var positionAnchor: NoteEditorPositions.Anchor? = nil
    var writing: MacWritingWorkspace? = nil

    var editorLabel = "Note text"

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeNSView(context: Context) -> NSScrollView {
        let storage = NSTextStorage()
        let layout = NoteTableLayout()
        layout.delegate = context.coordinator
        storage.addLayoutManager(layout)
        let container = NoteTextContainer(size: NSSize(width: 0, height: CGFloat.greatestFiniteMagnitude))
        container.widthTracksTextView = true
        layout.addTextContainer(container)
        let tv = NoteTextView(frame: .zero, textContainer: container)
        // The secondary pane is a separate AppKit host. SwiftUI's disabled
        // state alone does not gate first responder or native file drops.
        tv.isEditable = context.environment.isEnabled
        tv.isRichText = false            // the storage is Markdown; formatting is applied by the styler
        tv.allowsUndo = true
        tv.isAutomaticQuoteSubstitutionEnabled = false
        tv.isAutomaticDashSubstitutionEnabled = false
        tv.drawsBackground = false
        tv.textContainerInset = NSSize(width: 0, height: 6)
        container.lineFragmentPadding = 0
        tv.autoresizingMask = [.width]
        tv.isVerticallyResizable = true
        tv.minSize = NSSize(width: 0, height: 0)
        tv.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
        tv.delegate = context.coordinator
        tv.coordinator = context.coordinator
        tv.referenceHover.editor = tv
        tv.referenceHover.resolve = onReferencePreview
        tv.setAccessibilityLabel(editorLabel)
        // Link colour comes from the styled runs (task boxes keep their accent / secondary tint); this only adds the hand.
        tv.linkTextAttributes = [.cursor: NSCursor.pointingHand]
        tv.isContinuousSpellCheckingEnabled = spellCheck
        tv.string = text
        context.coordinator.textView = tv
        context.coordinator.restyle()
        let scroll = NoteEditorScrollView()
        scroll.documentView = tv
        scroll.hasVerticalScroller = true
        scroll.drawsBackground = false
        scroll.autohidesScrollers = true
        tv.referenceHover.observe(scroll)
        scroll.contentView.postsBoundsChangedNotifications = true
        // The editor can be laid out at full height inside an outer scroller, so listen to every
        // clip view and react only to ones that contain this text view.
        context.coordinator.scrollObserver = NotificationCenter.default.addObserver(
            forName: NSView.boundsDidChangeNotification, object: nil, queue: .main
        ) { [weak coordinator = context.coordinator, weak tv] note in
            guard let tv, let coordinator, let clip = note.object as? NSClipView else { return }
            MainActor.assumeIsolated {
                guard tv.isDescendant(of: clip) else { return }
                coordinator.scheduleScrollReport()
            }
        }
        writing?.editor = tv
        writing?.hasInsertionPoint = false
        context.coordinator.restoreSelection()
        context.coordinator.scheduleScrollReport()
        return scroll
    }

    static func dismantleNSView(_ scroll: NSScrollView, coordinator: Coordinator) {
        coordinator.positionAnchor?.detach(coordinator)
        (scroll.documentView as? NoteTextView)?.referenceHover.stop()
        if let token = coordinator.scrollObserver { NotificationCenter.default.removeObserver(token) }
        coordinator.scrollObserver = nil
    }

    func updateNSView(_ nsView: NSScrollView, context: Context) {
        let c = context.coordinator
        let styleChanged = c.parent.detectVerseReferences != detectVerseReferences
            || c.parent.detectStrongsReferences != detectStrongsReferences
            || c.parent.scriptureBlocks != scriptureBlocks || c.parent.hermasEdition != hermasEdition
            || c.parent.fontFamily != fontFamily || c.parent.fontSize != fontSize
            || c.parent.referenceContext != referenceContext
        let spellingSettingChanged = c.parent.spellCheck != spellCheck
        let startedFollowing = reportsScrollFraction && !c.parent.reportsScrollFraction
        let referenceContextChanged = c.parent.referenceContext != referenceContext
        let previousRequest = c.parent.formatRequest
        c.parent = self
        if let editor = c.textView, editor.isEditable != context.environment.isEnabled {
            editor.isEditable = context.environment.isEnabled
        }
        if context.environment.isEnabled, let request = formatRequest, request != previousRequest {
            DispatchQueue.main.async { [weak c] in
                guard let c, c.parent.formatRequest == request, let editor = c.textView,
                      editor.isEditable, let window = editor.window else { return }
                switch request.action {
                case .inline(let open, let close): editor.wrapSelection(open, close)
                case .link(let destination, let selection):
                    if let edit = noteLinkEdit(in: editor.string as NSString, selection: selection ?? editor.selectedRange(), destination: destination) {
                        editor.replace(edit.range, with: edit.replacement, select: edit.selection)
                    }
                case .wikiLink(let completion, let title):
                    guard !editor.hasMarkedText(),
                          let edit = completion.edit(in: editor.string, selection: editor.selectedRange(), title: title) else { return }
                    editor.replaceSource(edit.range, with: edit.replacement, select: edit.selection)
                case .referenceBlock(let completion, let replacement):
                    guard !editor.hasMarkedText(),
                          let edit = completion.edit(in: editor.string, selection: editor.selectedRange(), replacement: replacement) else { return }
                    editor.replaceSource(edit.range, with: edit.replacement, select: edit.selection, actionName: "Insert Reference Block")
                case .slash(let completion, let effect, let image):
                    guard !editor.hasMarkedText(),
                          let edit = noteSlashEdit(in: editor.string, selection: editor.selectedRange(),
                                                   completion: completion, effect: effect, image: image) else { return }
                    editor.replaceSource(edit.range, with: edit.replacement, select: edit.selection, actionName: "Insert Note Block")
                case .highlight(let color): editor.setHighlight(color)
                case .removeHighlight:
                    if let edit = noteRemoveHighlightEdit(in: editor.string as NSString, selection: editor.selectedRange()) {
                        editor.replace(edit.range, with: edit.replacement, select: edit.selection)
                    }
                case .inlineCode:
                    if let edit = noteInlineCodeEdit(in: editor.string as NSString, selection: editor.selectedRange()) {
                        editor.replace(edit.range, with: edit.replacement, select: edit.selection)
                    }
                case .heading(let level): editor.setHeading(level)
                case .list(let style): editor.setList(style)
                case .callout(let kind): editor.insertCallout(kind)
                case .insertTable: editor.insertTable()
                case .insertImage(let markdown): editor.insertImageMarkdown(markdown)
                case .addTableRow: editor.addTableRow()
                case .addTableColumn: editor.addTableColumn()
                case .deleteTableRow: editor.deleteTablePart(columnOnly: false)
                case .deleteTableColumn: editor.deleteTablePart(columnOnly: true)
                case .deleteTable: editor.deleteTable()
                }
                window.makeFirstResponder(editor)
            }
        }
        guard let tv = c.textView else { return }
        tv.referenceHover.resolve = onReferencePreview
        if spellingSettingChanged { tv.isContinuousSpellCheckingEnabled = spellCheck }
        let contentChanged = !c.editing && !tv.string.utf8.elementsEqual(text.utf8)
        if contentChanged {
            let selection = NoteEditorPosition.equivalentSelection(tv.selectedRange(), from: tv.string, to: text)
            c.cancelInitialScroll()
            tv.string = text
            if let selection { tv.setSelectedRange(selection) }
            else if writing?.editor === tv { writing?.hasInsertionPoint = false }
        }
        if contentChanged || styleChanged { c.restyle() }
        if contentChanged { c.publishWikiLinkQuery() }
        if startedFollowing || referenceContextChanged { c.scheduleScrollReport() }
    }

    @MainActor final class Coordinator: NSObject, NSTextViewDelegate, @preconcurrency NSLayoutManagerDelegate, NoteEditorPositionSource {
        var parent: RichNoteEditor
        weak var textView: NoteTextView?
        let positionAnchor: NoteEditorPositions.Anchor?
        var pendingPosition: NoteEditorPosition?
        private var pendingMatch: NSRange?
        var needsInitialScroll: Bool { pendingPosition != nil || pendingMatch != nil }

        func cancelInitialScroll() {
            pendingPosition = nil
            pendingMatch = nil
            (textView?.layoutManager as? NoteTableLayout)?.clearSearchMatch()
        }
        var scrollObserver: NSObjectProtocol?
        private var scrollReportScheduled = false

        func currentNotePosition() -> NoteEditorPosition? {
            guard let tv = textView, !tv.hasMarkedText(), let scroll = tv.enclosingScrollView else { return nil }
            // TextKit can place the document above the clip view’s zero
            // while the editor is sized. Store distance from the document,
            // since first and secondary hosts can have different origins.
            let distance = scroll.contentView.bounds.minY - tv.frame.minY
            return NoteEditorPosition(text: tv.string, selection: tv.selectedRange(),
                                      offsetY: pendingPosition?.offsetY ?? distance)
        }

        func restoreSelection() {
            guard let tv = textView, let anchor = positionAnchor else { return }
            let position = anchor.attach(self, text: tv.string)
            if let match = anchor.takeSearchMatch(in: tv.string, hidden: hidden) {
                pendingMatch = match
                return
            }
            guard let position else { return }
            tv.setSelectedRange(position.selection)
            parent.writing?.hasInsertionPoint = true
            pendingPosition = position
        }

        /// The document is still zero-width in makeNSView. Restore once, after
        /// wrapping, without making an inactive pane the first responder.
        func restoreScrollIfReady(in scroll: NSScrollView) {
            let clip = scroll.contentView
            guard needsInitialScroll, let tv = textView, let container = tv.textContainer,
                  scroll.window != nil, clip.bounds.width > 0, clip.bounds.height > 0, container.size.width > 0 else { return }
            let match = pendingMatch, position = pendingPosition
            pendingMatch = nil
            pendingPosition = nil
            guard !tv.hasMarkedText() else { return }
            let y: CGFloat
            if let match, let layout = tv.layoutManager as? NoteTableLayout,
               let midY = layout.showSearchMatch(match) {
                // The next keystroke must never replace the search hit.
                tv.setSelectedRange(NSRange(location: NSMaxRange(match), length: 0))
                y = NoteEditorPosition.searchOffset(midY: tv.textContainerOrigin.y + midY,
                                                    contentHeight: tv.frame.height, viewportHeight: clip.bounds.height)
            } else if let position, tv.selectedRange() == position.selection {
                if position.offsetY > 0 { tv.layoutManager?.ensureLayout(for: container) }
                y = position.offset(contentHeight: tv.frame.height, viewportHeight: clip.bounds.height)
            } else { return }
            clip.scroll(to: NSPoint(x: clip.bounds.minX, y: tv.frame.minY + y))
            scroll.reflectScrolledClipView(clip)
            scheduleScrollReport()
        }

        func scheduleScrollReport() {
            guard parent.reportsScrollFraction, !scrollReportScheduled else { return }
            scrollReportScheduled = true
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                self.scrollReportScheduled = false
                guard self.parent.reportsScrollFraction, self.scrollObserver != nil,
                      let editor = self.textView, editor.window != nil else { return }
                self.reportScroll(editor)
            }
        }

        private func reportScroll(_ tv: NSTextView) {
            // visibleRect reflects whichever ancestor clips the text view.
            let visible = tv.visibleRect
            let range = tv.frame.height - visible.height
            let fraction = range > 1 ? min(1, max(0, visible.minY / range)) : 0
            parent.onScrollFraction(fraction)
        }
        var editing = false
        var hidden = IndexSet()
        var substitutions: [Int: (len: Int, glyph: String)] = [:]
        private var wikiLinkQueryPending = false
        private var publishedWikiLinkQuery: NoteWikiLinkCompletion?
        private var publishedReferenceCompletion: NoteReferenceCompletion?
        private var publishedSlashCompletion: NoteSlashCompletion?
        private var publishedTableContext = false

        private var remoteImageObserver: NSObjectProtocol?

        init(_ p: RichNoteEditor) {
            parent = p
            positionAnchor = p.positionAnchor
            super.init()
            remoteImageObserver = NotificationCenter.default.addObserver(forName: NoteTableLayout.remoteImageLoaded, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.restyle() }
            }
        }

        // MARK: styling

        func restyle() {
            guard let tv = textView, let storage = tv.textStorage else { return }
            tv.referenceHover.cancel()
            let text = tv.string
            let size = parent.fontSize
            let body = ScriptureFont.nativeFont(parent.fontFamily, size: size)
            let para = NSMutableParagraphStyle(); para.lineSpacing = NoteTypography.lineSpacing(size); para.paragraphSpacing = NoteTypography.paragraphSpacing(size)
            storage.beginEditing()
            let all = NSRange(location: 0, length: storage.length)
            storage.setAttributes([.font: body, .foregroundColor: NSColor.labelColor, .paragraphStyle: para], range: all)
            hidden = IndexSet(); substitutions = [:]
            var explicitLinks = IndexSet()
            let spans = MarkdownLiveSpans.spans(text)
            for sp in spans where NSMaxRange(sp.range) <= storage.length {
                let r = sp.range
                switch sp.kind {
                case .hidden: hidden.insert(integersIn: r.location..<NSMaxRange(r))
                case .bold: addTrait(.boldFontMask, r, storage)
                case .italic: addTrait(.italicFontMask, r, storage)
                case .strike: storage.addAttribute(.strikethroughStyle, value: NSUnderlineStyle.single.rawValue, range: r)
                case .underline: storage.addAttribute(.underlineStyle, value: NSUnderlineStyle.single.rawValue, range: r)
                case .code:
                    storage.addAttributes([.font: NSFont.monospacedSystemFont(ofSize: size * 0.92, weight: .regular), .backgroundColor: NSColor.quaternaryLabelColor], range: r)
                case .highlight(let c): storage.addAttribute(.backgroundColor, value: NSColor(Color.highlight(c ?? "yellow")).withAlphaComponent(0.35), range: r)
                case .link(let url):
                    explicitLinks.insert(integersIn: r.location..<NSMaxRange(r))
                    if let u = URL(string: url) { storage.addAttributes([.link: u, .foregroundColor: NSColor.linkColor, .underlineStyle: NSUnderlineStyle.single.rawValue], range: r) }
                case .wikilink(let target):
                    storage.addAttributes([.link: URL(string: "berean-note:" + (target.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? target))!,
                                           .foregroundColor: NSColor.linkColor], range: r)
                case .heading(let level):
                    let hp = para.mutableCopy() as! NSMutableParagraphStyle
                    hp.paragraphSpacingBefore = NoteTypography.headingSpacing(size, level: level)
                    hp.paragraphSpacing = max(4, size * 0.3)
                    storage.addAttributes([.font: ScriptureFont.nativeFont(parent.fontFamily, size: size * NoteTypography.headingScale(level), weight: .semibold), .paragraphStyle: hp], range: r)
                case .quote:
                    let qp = NSMutableParagraphStyle(); qp.headIndent = 18; qp.firstLineHeadIndent = 18; qp.paragraphSpacing = 4
                    storage.addAttributes([.paragraphStyle: qp, .foregroundColor: NSColor.secondaryLabelColor], range: r)
                case .calloutLabel(let t):
                    substitutions[r.location] = (r.length, String((t.capitalized + ": ").prefix(r.length)))
                    storage.addAttributes([.font: NSFont.systemFont(ofSize: size, weight: .semibold), .foregroundColor: NSColor.controlAccentColor], range: r)
                case .bullet:
                    substitutions[r.location] = (r.length, "•")
                    storage.addAttribute(.foregroundColor, value: NSColor.secondaryLabelColor, range: r)
                case .task(let on):
                    substitutions[r.location] = (r.length, on ? "☑" : "□")
                    storage.addAttribute(.link, value: NoteTaskLink.url(for: r), range: NSRange(location: r.location, length: 1))
                    storage.addAttribute(.foregroundColor, value: on ? NSColor.controlAccentColor : NSColor.secondaryLabelColor, range: r)
                case .codeBlock:
                    storage.addAttributes([.font: NSFont.monospacedSystemFont(ofSize: size * 0.9, weight: .regular), .backgroundColor: NSColor.quaternaryLabelColor.withAlphaComponent(0.5)], range: r)
                case .tableRow:
                    if let row = MarkdownLiveSpans.tableRow(in: text as NSString, range: r) {
                        for delimiter in row.delimiters {
                            storage.addAttribute(.foregroundColor, value: NSColor.tertiaryLabelColor,
                                                 range: NSRange(location: delimiter, length: 1))
                        }
                    }
                case .tableHeader:
                    storage.addAttribute(.font, value: ScriptureFont.nativeFont(parent.fontFamily, size: size, weight: .semibold), range: r)
                case .tableRule, .rule:
                    storage.addAttribute(.foregroundColor, value: NSColor.tertiaryLabelColor, range: r)
                case .image:
                    storage.addAttributes([.foregroundColor: NSColor.secondaryLabelColor, .font: NSFont.systemFont(ofSize: size * 0.85)], range: r)
                case .structure: break
                }
            }
            // Image sources (base64) are blanked for the reference scanners: same ranges, no per-keystroke scan.
            let scanText = NoteImages.maskingSources(text)
            let codeRanges = spans.compactMap { span -> NSRange? in
                switch span.kind {
                case .code, .codeBlock: return span.range
                default: return nil
                }
            }
            // Scripture references written as plain text link to the passage (original note auto-linking; same
            // berean-note: route the editor already resolves as a passage first).
            if parent.detectVerseReferences {
                for ref in NoteVerseRefs.linkSpans(content: scanText, hermas: parent.hermasEdition) where NSMaxRange(ref.range) <= storage.length {
                    // Explicit Markdown links own their label even when it reads like a verse.
                    guard !explicitLinks.intersects(integersIn: ref.range.location..<NSMaxRange(ref.range)),
                          !codeRanges.contains(where: { NSIntersectionRange($0, ref.range).length > 0 }) else { continue }
                    guard let url = URL(string: "berean-note:" + (ref.reference.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? ref.reference)) else { continue }
                    storage.addAttributes([.link: url, .foregroundColor: NSColor.linkColor], range: ref.range)
                }
            }
            // Link explicit Strong's IDs without changing the saved dictionary/prose source.
            if parent.detectStrongsReferences {
                for ref in NoteStrongsLinks.spans(in: scanText, markdownSpans: spans) where NSMaxRange(ref.range) <= storage.length {
                    guard !explicitLinks.intersects(integersIn: ref.range.location..<NSMaxRange(ref.range)),
                          let url = URL(string: "berean-native-dev://lexicon/" + ref.number) else { continue }
                    storage.addAttributes([.link: url, .foregroundColor: NSColor.linkColor], range: ref.range)
                }
            }
            for link in NoteReferenceBlockLinks.links(in: text, markdownSpans: spans, verifiedScripture: parent.scriptureBlocks) {
                storage.addAttributes([.link: link.url, .foregroundColor: NSColor.linkColor], range: link.range)
            }
            (tv.layoutManager as? NoteTableLayout)?.styleReferenceBlocks(in: storage, spans: spans,
                scriptureBlocks: parent.scriptureBlocks, paragraph: para,
                headingAttributes: [.font: ScriptureFont.nativeFont(parent.fontFamily, size: size, weight: .semibold)])
            (tv.layoutManager as? NoteTableLayout)?.styleTables(in: storage, spans: spans, paragraph: para, hidden: &hidden,
                                                                 available: (tv.textContainer?.size.width ?? 600) - 2 * (tv.textContainer?.lineFragmentPadding ?? 5))
            (tv.layoutManager as? NoteTableLayout)?.styleImages(in: storage, available: (tv.textContainer?.size.width ?? 600) - 2 * (tv.textContainer?.lineFragmentPadding ?? 5))
            // Null glyphs still participate in TextKit background geometry.
            // Highlight only visible text, not hidden delimiters or destinations.
            for range in hidden.rangeView {
                storage.removeAttribute(.backgroundColor, range: NSRange(range))
            }
            storage.endEditing()
            if let lm = tv.layoutManager { lm.invalidateGlyphs(forCharacterRange: all, changeInLength: 0, actualCharacterRange: nil); lm.invalidateLayout(forCharacterRange: all, actualCharacterRange: nil) }
            tv.typingAttributes = [.font: body, .foregroundColor: NSColor.labelColor, .paragraphStyle: para]
            tv.window?.invalidateCursorRects(for: tv)
        }

        func addTrait(_ trait: NSFontTraitMask, _ r: NSRange, _ storage: NSTextStorage) {
            storage.enumerateAttribute(.font, in: r) { v, sub, _ in
                let f = (v as? NSFont) ?? .systemFont(ofSize: parent.fontSize)
                storage.addAttribute(.font, value: NSFontManager.shared.convert(f, toHaveTrait: trait), range: sub)
            }
        }

        // MARK: glyphs — hidden markup takes no space; substitutions draw their replacement in the first glyph

        func layoutManager(_ layoutManager: NSLayoutManager, shouldGenerateGlyphs glyphs: UnsafePointer<CGGlyph>, properties props: UnsafePointer<NSLayoutManager.GlyphProperty>,
                           characterIndexes charIndexes: UnsafePointer<Int>, font aFont: NSFont, forGlyphRange glyphRange: NSRange) -> Int {
            let n = glyphRange.length
            var newProps = Array(UnsafeBufferPointer(start: props, count: n))
            var newGlyphs = Array(UnsafeBufferPointer(start: glyphs, count: n))
            var changed = false
            var pending: [UniChar] = []   // replacement characters still to place, then null glyphs
            var subLeft = 0
            // TextKit can regenerate glyphs starting inside a substituted run (e.g. at the "]"
            // of a task box after an edit). Pick up that run so its tail stays hidden — it used to
            // draw as "☐ ]".
            if n > 0 {
                let first = charIndexes[0]
                for back in 1...24 where first - back >= 0 {
                    if let sub = substitutions[first - back], back < sub.len {
                        pending = Array(Array(sub.glyph.utf16).dropFirst(back)); subLeft = sub.len - back
                        break
                    }
                }
            }
            for i in 0..<n {
                let ci = charIndexes[i]
                if let sub = substitutions[ci] {
                    pending = Array(sub.glyph.utf16); subLeft = sub.len
                }
                if subLeft > 0 {
                    subLeft -= 1; changed = true
                    if !pending.isEmpty {
                        var ch = pending.removeFirst(), g = CGGlyph(0)
                        if CTFontGetGlyphsForCharacters(aFont as CTFont, &ch, &g, 1) { newGlyphs[i] = g; newProps[i] = [] } else { newProps[i] = .null }
                    } else { newProps[i] = .null }
                    continue
                }
                if hidden.contains(ci) { newProps[i] = .null; changed = true }
            }
            guard changed else { return 0 }
            layoutManager.setGlyphs(newGlyphs, properties: newProps, characterIndexes: charIndexes, font: aFont, forGlyphRange: glyphRange)
            return n
        }

        // MARK: editing

        func textDidChange(_ notification: Notification) {
            guard let tv = textView else { return }
            cancelInitialScroll()
            if parent.writing?.editor === tv { parent.writing?.hasInsertionPoint = true }
            editing = true
            parent.text = tv.string
            restyle()
            editing = false
            publishWikiLinkQuery()
        }

        /// Coalesce notifications and deliver outside representable updates. Read the final caret position
        /// after replacements, which notify text changes before updating their selection.
        func publishWikiLinkQuery() {
            guard !wikiLinkQueryPending else { return }
            wikiLinkQueryPending = true
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                self.wikiLinkQueryPending = false
                let query = self.textView.flatMap { editor in
                    editor.window?.firstResponder === editor && !editor.hasMarkedText()
                        ? NoteWikiLinkCompletion.detect(in: editor.string, selection: editor.selectedRange()) : nil
                }
                let reference = self.textView.flatMap { editor in
                    editor.window?.firstResponder === editor && !editor.hasMarkedText() && query == nil
                        ? NoteReferenceCompletion.detect(in: editor.string, selection: editor.selectedRange()) : nil
                }
                let slash = self.textView.flatMap { editor in
                    editor.window?.firstResponder === editor && !editor.hasMarkedText() && query == nil && reference == nil
                        ? NoteSlashCompletion.detect(in: editor.string, selection: editor.selectedRange()) : nil
                }
                if query != nil || reference != nil || slash != nil, let editor = self.textView,
                   let window = editor.window, let scroll = editor.enclosingScrollView {
                    let screenRect = editor.firstRect(forCharacterRange: editor.selectedRange(), actualRange: nil)
                    let rect = scroll.convert(window.convertFromScreen(screenRect), from: nil)
                    let y = scroll.isFlipped ? rect.minY - scroll.bounds.minY : scroll.bounds.maxY - rect.maxY
                    self.parent.onWikiLinkAnchor(CGRect(x: rect.minX - scroll.bounds.minX, y: y,
                                                       width: rect.width, height: rect.height))
                }
                // Preserve table context when the toolbar takes focus; formatting uses
                // the native editor's retained selection, not the current first responder.
                let inTable = self.textView.map { editor in
                    noteTableContext(in: (editor.string) as NSString, selection: editor.selectedRange()) != nil
                } ?? false
                if inTable != self.publishedTableContext {
                    self.publishedTableContext = inTable
                    self.parent.onTableContext(inTable)
                }
                if query != self.publishedWikiLinkQuery {
                    self.publishedWikiLinkQuery = query
                    self.parent.onWikiLinkQuery(query)
                }
                if reference != self.publishedReferenceCompletion {
                    self.publishedReferenceCompletion = reference
                    self.parent.onReferenceCompletion(reference)
                }
                if slash != self.publishedSlashCompletion {
                    self.publishedSlashCompletion = slash
                    self.parent.onSlashCompletion(slash)
                }
            }
        }

        func textViewDidChangeSelection(_ notification: Notification) {
            if let tv = textView, parent.writing?.editor === tv, tv.window?.firstResponder === tv {
                parent.writing?.hasInsertionPoint = true
            }
            publishWikiLinkQuery()
        }

        func textView(_ textView: NSTextView, doCommandBy commandSelector: Selector) -> Bool {
            guard !textView.hasMarkedText() else { return false }
            let wiki = NoteWikiLinkCompletion.detect(in: textView.string, selection: textView.selectedRange())
            let reference = wiki == nil ? NoteReferenceCompletion.detect(in: textView.string, selection: textView.selectedRange()) : nil
            let slash = wiki == nil && reference == nil ? NoteSlashCompletion.detect(in: textView.string, selection: textView.selectedRange()) : nil
            // A key can arrive before the coalesced query notification. Let normal
            // editing continue rather than accepting an older result and losing Return.
            guard (wiki != nil && wiki == publishedWikiLinkQuery)
                    || (reference != nil && reference == publishedReferenceCompletion)
                    || (slash != nil && slash == publishedSlashCompletion) else { return false }
            let command: NoteWikiLinkCommand
            switch commandSelector {
            case #selector(NSResponder.moveUp(_:)): command = .up
            case #selector(NSResponder.moveDown(_:)): command = .down
            case #selector(NSResponder.insertNewline(_:)): command = .accept
            case #selector(NSResponder.cancelOperation(_:)): command = .dismiss
            default: return false
            }
            return parent.onWikiLinkCommand(command)
        }

        /// Keeps the caret off hidden markup: it moves past it in the direction of travel.
        func textView(_ textView: NSTextView, shouldChangeTextIn range: NSRange, replacementString text: String?) -> Bool {
            guard let text, let dash = NoteAutoEmDash.dashRange(in: textView.string as NSString, range: range, replacement: text) else { return true }
            textView.insertText("—", replacementRange: dash)
            return false
        }

        func textView(_ textView: NSTextView, willChangeSelectionFromCharacterRange old: NSRange, toCharacterRange new: NSRange) -> NSRange {
            guard new.length == 0, hidden.contains(new.location) || (new.location > 0 && hidden.contains(new.location - 1) && hidden.contains(new.location)) else { return new }
            var loc = new.location
            if new.location >= old.location { while hidden.contains(loc), loc < (textView.string as NSString).length { loc += 1 } }
            else { while loc > 0, hidden.contains(loc - 1) { loc -= 1 } }
            return NSRange(location: loc, length: 0)
        }

        func textView(_ textView: NSTextView, clickedOnLink link: Any, at charIndex: Int) -> Bool {
            guard let url = link as? URL else { return false }
            if url.scheme == NoteTaskLink.scheme {
                guard let editor = textView as? NoteTextView,
                      let edit = NoteTaskLink.edit(for: url, in: editor.string as NSString) else { return true }
                editor.replace(edit.range, with: edit.replacement, select: editor.selectedRange())
                return true
            }
            parent.onLink(url)
            return true
        }
    }
}

private final class NoteEditorScrollView: NSScrollView {
    override func layout() {
        super.layout()
        (documentView as? NoteTextView)?.coordinator?.restoreScrollIfReady(in: self)
    }
}

/// The editor's text view: Markdown-aware formatting commands, copy/paste and drawing of multi-character labels.
final class NoteTextView: ReferenceCursorTextView {
    override var acceptsFirstResponder: Bool { isEditable && super.acceptsFirstResponder }

    weak var coordinator: RichNoteEditor.Coordinator?
    let referenceHover = NoteReferenceHover()
    private var referenceTracking: NSTrackingArea?
    static let markdownType = NSPasteboard.PasteboardType("com.berean.note-markdown")
    private var imageRestylePending = false

    /// Images reserve height for the width they were sized at; re-fit them when the column resizes.
    override func setFrameSize(_ newSize: NSSize) {
        if newSize != frame.size { referenceHover.cancel() }
        super.setFrameSize(newSize)
        guard let layout = layoutManager as? NoteTableLayout, let container = textContainer else { return }
        let available = container.size.width - 2 * container.lineFragmentPadding
        guard !imageRestylePending, layout.imagesNeedRestyle(forAvailable: available) else { return }
        imageRestylePending = true
        DispatchQueue.main.async { [weak self] in
            self?.imageRestylePending = false
            self?.coordinator?.restyle()
        }
    }

    // MARK: reference previews

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let referenceTracking { removeTrackingArea(referenceTracking) }
        let area = NSTrackingArea(rect: .zero, options: [.mouseMoved, .mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect],
                                  owner: self, userInfo: nil)
        referenceTracking = area
        addTrackingArea(area)
    }

    override func mouseEntered(with event: NSEvent) { referenceHover.moved(to: convert(event.locationInWindow, from: nil)) }
    override func mouseMoved(with event: NSEvent) {
        super.mouseMoved(with: event)
        referenceHover.moved(to: convert(event.locationInWindow, from: nil))
    }
    override func mouseExited(with event: NSEvent) { referenceHover.cancel() }
    override func viewDidHide() { super.viewDidHide(); referenceHover.cancel() }
    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        referenceHover.observeWindow(window)
        if window != nil, coordinator?.needsInitialScroll == true { enclosingScrollView?.needsLayout = true }
    }
    override func keyDown(with event: NSEvent) { referenceHover.cancel(); super.keyDown(with: event) }

    // MARK: image resize handle

    private var imageLayout: NoteTableLayout? { layoutManager as? NoteTableLayout }

    /// The image whose Markdown or caption holds the caret.
    private func activeImageFrame() -> NoteTableLayout.ImageFrame? {
        guard let layout = imageLayout else { return nil }
        let caret = selectedRange().location
        return layout.imageFrames(origin: textContainerOrigin).first { caret >= $0.source.location && caret <= NSMaxRange($0.source) }
    }

    override func setSelectedRanges(_ ranges: [NSValue], affinity: NSSelectionAffinity, stillSelecting: Bool) {
        super.setSelectedRanges(ranges, affinity: affinity, stillSelecting: stillSelecting)
        guard let layout = imageLayout else { return }
        let active = activeImageFrame()?.source.location
        if layout.activeImageLocation != active {
            layout.activeImageLocation = active
            needsDisplay = true
            window?.invalidateCursorRects(for: self)
        }
    }

    override func resetCursorRects() {
        let handle = activeImageFrame().map { NoteTableLayout.handleRect(for: $0.rect) }
        registerTextCursorRects(excluding: handle)
        if let handle { addCursorRect(handle, cursor: .frameResize(position: .bottomRight, directions: .all)) }
    }

    override func mouseDown(with event: NSEvent) {
        guard isEditable else { return }
        referenceHover.cancel()
        let point = convert(event.locationInWindow, from: nil)
        guard let layout = imageLayout, let frame = activeImageFrame(),
              NoteTableLayout.handleRect(for: frame.rect).insetBy(dx: -4, dy: -4).contains(point) else {
            // A link that only updated the companion must not move the draft's
            // insertion point to the link itself. Native selection drags still win.
            let writing = coordinator?.parent.writing
            let count = writing?.followedLinks
            let prior = selectedRange()
            let hadPoint = writing?.hasInsertionPoint == true
            super.mouseDown(with: event)
            if let writing, writing.editor === self, !hasMarkedText() {
                if count != writing.followedLinks {
                    if selectedRange() != prior, NoteEditorPosition(text: string, selection: prior, offsetY: 0) != nil {
                        setSelectedRange(prior)
                    }
                    writing.hasInsertionPoint = hadPoint
                } else if window?.firstResponder === self {
                    writing.hasInsertionPoint = true
                }
            }
            return
        }
        // Drag the handle: live preview, then one "Resize Image" edit on release (Escape cancels).
        let startWidth = frame.rect.width
        var width = startWidth
        layout.dragImageWidth = (frame.source.location, width)
        needsDisplay = true
        trackLoop: while let next = window?.nextEvent(matching: [.leftMouseDragged, .leftMouseUp, .keyDown]) {
            switch next.type {
            case .leftMouseDragged:
                let p = convert(next.locationInWindow, from: nil)
                width = max(48, startWidth + (p.x - point.x))
                layout.dragImageWidth = (frame.source.location, width)
                needsDisplay = true
            case .keyDown where next.keyCode == 53:
                width = startWidth
                break trackLoop
            case .leftMouseUp:
                break trackLoop
            default: break
            }
        }
        layout.dragImageWidth = nil
        needsDisplay = true
        guard abs(width - startWidth) >= 2,
              let image = NoteImages.find(in: string).first(where: { $0.range.location == frame.source.location }) else { return }
        resizeImage(image, width: Int(width.rounded()))
    }

    // MARK: formatting commands

    func wrapSelection(_ open: String, _ close: String) {
        guard let edit = noteFormatEdit(in: string as NSString, selection: selectedRange(),
                                        opening: open, closing: close) else { return }
        replace(edit.range, with: edit.replacement, select: edit.selection)
    }

    func setHighlight(_ color: String?) {
        guard let edit = noteHighlightEdit(in: string as NSString, selection: selectedRange(), color: color) else { return }
        replace(edit.range, with: edit.replacement, select: edit.selection)
    }

    func setHeading(_ level: Int) {
        guard let edit = noteHeadingEdit(in: string as NSString, selection: selectedRange(), level: level) else { return }
        replace(edit.range, with: edit.replacement, select: edit.selection)
    }

    override func scrollRangeToVisible(_ range: NSRange) {
        super.scrollRangeToVisible(range)
        coordinator?.publishWikiLinkQuery()
    }

    override func insertNewline(_ sender: Any?) {
        guard !hasMarkedText(),
              let edit = noteBlockReturnEdit(in: string as NSString, selection: selectedRange()) else {
            super.insertNewline(sender)
            return
        }
        replace(edit.range, with: edit.replacement, select: edit.selection)
    }

    override func insertTab(_ sender: Any?) {
        if !moveTableCell(backwards: false) { super.insertTab(sender) }
    }

    override func insertBacktab(_ sender: Any?) {
        if !moveTableCell(backwards: true) { super.insertBacktab(sender) }
    }

    private func moveTableCell(backwards: Bool) -> Bool {
        guard !hasMarkedText(),
              let destination = noteTableCellDestination(in: string as NSString, selection: selectedRange(),
                                                         backwards: backwards) else { return false }
        setSelectedRange(destination)
        scrollRangeToVisible(destination)
        return true
    }

    func deleteTable() {
        guard let edit = noteWholeTableDeletion(in: string as NSString, selection: selectedRange()) else { return }
        replace(edit.range, with: edit.replacement, select: edit.selection)
    }

    func deleteTablePart(columnOnly: Bool) {
        guard let edit = noteTableDeletion(in: string as NSString, selection: selectedRange(),
                                           columnOnly: columnOnly) else { return }
        replace(edit.range, with: edit.replacement, select: edit.selection)
    }

    func addTableColumn() {
        guard let edit = noteTableColumnInsertion(in: string as NSString, selection: selectedRange()) else { return }
        replace(edit.range, with: edit.replacement, select: edit.selection)
    }

    func addTableRow() {
        guard let edit = noteTableRowInsertion(in: string as NSString, selection: selectedRange()) else { return }
        replace(edit.range, with: edit.replacement, select: edit.selection)
    }

    func insertTable() {
        guard let edit = noteTableInsertion(in: string as NSString, selection: selectedRange()) else { return }
        replace(edit.range, with: edit.replacement, select: edit.selection)
    }

    func insertCallout(_ kind: NoteCalloutKind) {
        guard let edit = noteCalloutEdit(in: string as NSString, selection: selectedRange(), kind: kind) else { return }
        replace(edit.range, with: edit.replacement, select: edit.selection)
    }

    func setList(_ style: NoteListStyle) {
        guard let edit = noteListEdit(in: string as NSString, selection: selectedRange(), style: style) else { return }
        replace(edit.range, with: edit.replacement, select: edit.selection)
    }

    func replace(_ r: NSRange, with s: String, select: NSRange) {
        replaceSource(r, with: s, select: select, actionName: "Format Note")
    }

    /// Formatting/completion is a separate undo action from native typing.
    /// Register the inverse explicitly so later typing cannot extend its undo range.
    func replaceSource(_ range: NSRange, with replacement: String, select selection: NSRange, actionName: String = "Insert Note Link") {
        let source = string as NSString
        guard isEditable, let storage = textStorage,
              range.location != NSNotFound, range.location >= 0, range.length >= 0, range.location <= source.length,
              range.length <= source.length - range.location else { return }
        let resultingLength = source.length - range.length + replacement.utf16.count
        guard selection.location != NSNotFound, selection.location >= 0, selection.length >= 0, selection.location <= resultingLength,
              selection.length <= resultingLength - selection.location else { return }
        let previousText = source.substring(with: range)
        let previousSelection = selectedRange()
        let inserted = NSRange(location: range.location, length: replacement.utf16.count)
        breakUndoCoalescing()
        let manager = undoManager
        let registrationEnabled = manager?.isUndoRegistrationEnabled == true
        if registrationEnabled { manager?.disableUndoRegistration() }
        // Retain NSTextView's delegate policy, but own the undo record for this replacement.
        let allowed = shouldChangeText(in: range, replacementString: replacement)
        if allowed {
            storage.replaceCharacters(in: range, with: replacement)
            didChangeText()
            setSelectedRange(selection)
        }
        if registrationEnabled { manager?.enableUndoRegistration() }
        guard allowed else { return }
        manager?.registerUndo(withTarget: self) { editor in
            editor.replaceSource(inserted, with: previousText, select: previousSelection, actionName: actionName)
        }
        manager?.setActionName(actionName)
        breakUndoCoalescing()
    }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        guard window?.firstResponder === self else { return super.performKeyEquivalent(with: event) }
        let mods = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        let k = event.charactersIgnoringModifiers?.lowercased() ?? ""
        switch (mods, k) {
        case ([.command], "b"): wrapSelection("**", "**"); return true
        case ([.command], "i"): wrapSelection("*", "*"); return true
        case ([.command], "u"): wrapSelection("<u>", "</u>"); return true
        case ([.command, .shift], "x"): wrapSelection("~~", "~~"); return true
        case ([.command, .shift], "h"): setHighlight(nil); return true
        case ([.command], "c"): copy(nil); return true
        case ([.command, .option, .shift], "c"): copyPlainText(nil); return true
        case ([.command], "v"): paste(nil); return true
        case ([.command, .option], "1"), ([.command, .option], "2"), ([.command, .option], "3"): setHeading(Int(k)!); return true
        case ([.command, .option], "0"): setHeading(0); return true
        case ([.command, .shift], "8"), ([.command, .shift], "*"): setList(.bullet); return true
        default: return super.performKeyEquivalent(with: event)
        }
    }

    // MARK: clipboard

    override func copy(_ sender: Any?) {
        let r = selectedRange()
        guard r.length > 0, let ts = textStorage else { return }
        let source = (string as NSString).substring(with: r)
        let plain = MarkdownLiveSpans.plainText(string, range: r)
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.declareTypes([Self.markdownType, .rtf, .string], owner: nil)
        pb.setString(source, forType: Self.markdownType)
        pb.setString(plain, forType: .string)
        // Formatted copy: the styled text with hidden markup removed.
        let styled = NSMutableAttributedString(attributedString: ts.attributedSubstring(from: r))
        var removals: [NSRange] = []
        for i in stride(from: r.length - 1, through: 0, by: -1) where coordinator?.hidden.contains(r.location + i) == true { removals.append(NSRange(location: i, length: 1)) }
        for x in removals { styled.deleteCharacters(in: x) }
        styled.removeAttribute(.backgroundColor, range: NSRange(location: 0, length: styled.length))
        if let rtf = styled.rtf(from: NSRange(location: 0, length: styled.length)) { pb.setData(rtf, forType: .rtf) }
    }

    override func cut(_ sender: Any?) { copy(sender); insertText("", replacementRange: selectedRange()) }

    /// A plain-text NSTextView only enables Paste for text; also enable it for a picture.
    override func validateUserInterfaceItem(_ item: NSValidatedUserInterfaceItem) -> Bool {
        if item.action == #selector(paste(_:)), isEditable, Self.pasteboardHasImage { return true }
        return super.validateUserInterfaceItem(item)
    }

    static var pasteboardHasImage: Bool {
        let pb = NSPasteboard.general
        if pb.canReadItem(withDataConformingToTypes: [UTType.png.identifier, UTType.jpeg.identifier, UTType.tiff.identifier]) { return true }
        return (pb.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true,
            .urlReadingContentsConformToTypes: [UTType.image.identifier]]) as? [URL])?.isEmpty == false
    }

    /// Dropping picture files inserts them as inline images at the drop point (original drop handler).
    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        guard isEditable else { return false }
        let pb = sender.draggingPasteboard
        guard let urls = pb.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true,
                  .urlReadingContentsConformToTypes: [UTType.image.identifier]]) as? [URL], !urls.isEmpty else {
            return super.performDragOperation(sender)
        }
        let blocks = urls.compactMap { url in
            (try? Data(contentsOf: url)).flatMap { NoteImageInput.markdown(data: $0, alt: NoteImages.alt(forFileName: url.lastPathComponent)) }
        }
        guard !blocks.isEmpty else { return super.performDragOperation(sender) }
        let point = convert(sender.draggingLocation, from: nil)
        setSelectedRange(NSRange(location: characterIndexForInsertion(at: point), length: 0))
        insertImageMarkdown(blocks.joined(separator: "\n"))
        window?.makeFirstResponder(self)
        return true
    }

    func resizeImage(_ image: NoteImages.Image, width: Int?) {
        guard let current = NoteImages.find(in: string).first(where: { $0.range.location == image.range.location }) else { return }
        let edit = NoteImages.widthEdit(current, in: string, width: width)
        replaceSource(edit.range, with: edit.replacement,
                      select: NSRange(location: NSMaxRange(current.range) + edit.replacement.utf16.count - edit.range.length, length: 0), actionName: "Resize Image")
    }

    func insertImageMarkdown(_ markdown: String) {
        let text = string as NSString
        var range = selectedRange()
        let safe = NoteImageInput.insertionPoint(in: text, at: range.location)
        if safe != range.location { range = NSRange(location: safe, length: 0) }
        insertText(NoteImageInput.block(markdown, in: text, at: range.location), replacementRange: range)
    }

    @objc func copyPlainText(_ sender: Any?) {
        let r = selectedRange()
        guard r.length > 0 else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(MarkdownLiveSpans.plainText(string, range: r), forType: .string)
    }

    /// Paste: a note's own copy pastes its Markdown (formatting kept); anything else pastes as plain text.
    override func paste(_ sender: Any?) {
        guard isEditable else { return }
        let pb = NSPasteboard.general
        // A picture (screenshot, copied image or image file) becomes inline image Markdown, as the original.
        if pb.string(forType: Self.markdownType) == nil, pb.string(forType: .string) == nil,
           let md = NoteImageInput.pastedImageMarkdown() {
            insertImageMarkdown(md); return
        }
        let s = pb.string(forType: Self.markdownType) ?? pb.string(forType: .string) ?? ""
        guard !s.isEmpty else { return }
        insertText(s, replacementRange: selectedRange())
    }

    override func menu(for event: NSEvent) -> NSMenu? {
        let m = super.menu(for: event) ?? NSMenu()
        // Right-clicking an image offers sizes, written as the original's |wNNN alt suffix.
        let point = convert(event.locationInWindow, from: nil)
        let index = characterIndexForInsertion(at: point)
        if let image = NoteImages.image(at: index, in: string) ?? NoteImages.image(at: selectedRange().location, in: string) {
            let sizes = NSMenu(title: "Image Size")
            for preset in NoteImageInput.sizePresets(for: image) {
                let item = ClosureMenuItem(preset.title) { [weak self] in self?.resizeImage(image, width: preset.width) }
                item.state = image.width == preset.width ? .on : .off
                sizes.addItem(item)
            }
            let parent = NSMenuItem(title: "Image Size", action: nil, keyEquivalent: "")
            parent.submenu = sizes
            m.insertItem(parent, at: 0)
            m.insertItem(.separator(), at: 1)
        }
        if let i = m.items.firstIndex(where: { $0.action == #selector(copy(_:)) }) {
            m.insertItem(ClosureMenuItem("Copy as Plain Text", key: "c", modifiers: [.command, .option, .shift]) { [weak self] in self?.copyPlainText(nil) }, at: i + 1)
        }
        return m
    }
}
