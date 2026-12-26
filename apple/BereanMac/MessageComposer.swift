import SwiftUI
import AppKit

/// Keep editing native so a newline replaces the selected range, supports
/// undo, and never sends marked text while an input method is composing.
struct MessageComposer: NSViewRepresentable {
    @Binding var text: String
    @Binding var focused: Bool
    let submit: () -> Void

    final class Input: NSTextView {
        var send: (() -> Void)?
        override func keyDown(with event: NSEvent) {
            guard !hasMarkedText(), event.keyCode == 36 || event.keyCode == 76 else {
                super.keyDown(with: event)
                return
            }
            let modifiers = event.modifierFlags.intersection([.shift, .option, .command, .control])
            if modifiers == .shift || modifiers == .option {
                insertNewlineIgnoringFieldEditor(nil)
            } else if modifiers.isEmpty || modifiers == .command {
                if !event.isARepeat { send?() }
            } else {
                super.keyDown(with: event)
            }
        }
    }

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeNSView(context: Context) -> NSScrollView {
        let scroll = NSScrollView()
        scroll.drawsBackground = false
        scroll.hasVerticalScroller = true
        scroll.scrollerStyle = .overlay
        scroll.autohidesScrollers = true
        let input = Input(frame: .zero)
        input.drawsBackground = false
        input.isRichText = false
        input.isAutomaticDashSubstitutionEnabled = false
        input.isAutomaticQuoteSubstitutionEnabled = false
        input.allowsUndo = true
        input.font = .systemFont(ofSize: NSFont.systemFontSize)
        input.textContainerInset = NSSize(width: 0, height: 9)
        input.textContainer?.lineFragmentPadding = 0
        input.isVerticallyResizable = true
        input.isHorizontallyResizable = false
        input.autoresizingMask = [.width]
        input.textContainer?.widthTracksTextView = true
        input.textContainer?.containerSize.height = .greatestFiniteMagnitude
        input.setAccessibilityLabel("Message")
        input.setAccessibilityHelp("Return saves on this device. Shift-Return inserts a new line.")
        input.delegate = context.coordinator
        scroll.documentView = input
        return scroll
    }

    func updateNSView(_ scroll: NSScrollView, context: Context) {
        guard let input = scroll.documentView as? Input else { return }
        context.coordinator.owner = self
        input.send = submit
        if input.string != text && !input.hasMarkedText() {
            input.string = text
            input.undoManager?.removeAllActions(withTarget: input)
            input.scrollRangeToVisible(input.selectedRange())
        }
        if focused, let window = input.window, window.firstResponder !== input {
            window.makeFirstResponder(input)
        }
    }

    func sizeThatFits(_ proposal: ProposedViewSize, nsView: NSScrollView, context: Context) -> CGSize? {
        guard let width = proposal.width, width > 0, width.isFinite else { return nil }
        let font = NSFont.systemFont(ofSize: NSFont.systemFontSize)
        let line = NSLayoutManager().defaultLineHeight(for: font)
        let measured = (text + "\u{200b}" as NSString).boundingRect(
            with: NSSize(width: width, height: line * 9), options: [.usesLineFragmentOrigin, .usesFontLeading],
            attributes: [.font: font])
        return CGSize(width: width, height: max(36, ceil(min(line * 8, measured.height)) + 18))
    }

    final class Coordinator: NSObject, NSTextViewDelegate {
        var owner: MessageComposer
        init(_ owner: MessageComposer) { self.owner = owner }
        func textDidChange(_ notification: Notification) {
            guard let view = notification.object as? Input else { return }
            owner.text = view.string
        }
        func textDidBeginEditing(_ notification: Notification) { owner.focused = true }
        func textDidEndEditing(_ notification: Notification) { owner.focused = false }
    }
}
