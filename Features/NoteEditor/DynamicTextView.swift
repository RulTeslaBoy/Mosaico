import SwiftUI
import UIKit

/// TextKit 2, no internal scrolling. UIKit owns selection and marked text.
struct DynamicTextView: UIViewRepresentable {
    var text: String
    var richText: Data?
    var selection: NSRange?
    var onChange: (String, Data?, Bool) -> Void
    var onSelection: (NSRange) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(self) }
    func makeUIView(context: Context) -> UITextView {
        let view = UITextView(usingTextLayoutManager: true)
        view.isScrollEnabled = false
        view.backgroundColor = .clear
        view.textContainerInset = .zero
        view.textContainer.lineFragmentPadding = 0
        view.font = .preferredFont(forTextStyle: .body)
        view.adjustsFontForContentSizeCategory = true
        view.textColor = .label
        view.accessibilityLabel = "Bloque de texto"
        view.attributedText = attributed()
        if let selection {
            view.selectedRange = clamp(selection, length: view.attributedText.length)
        }
        view.delegate = context.coordinator
        context.coordinator.view = view
        let tools = UIToolbar()
        tools.sizeToFit()
        tools.tintColor = Design.signal
        func item(_ name: String, _ symbol: String, _ action: Selector) -> UIBarButtonItem {
            let button = UIBarButtonItem(image: UIImage(systemName: symbol), style: .plain,
                                         target: context.coordinator, action: action)
            button.accessibilityLabel = name
            return button
        }
        tools.items = [
            item("Negrita", "bold", #selector(Coordinator.bold)),
            item("Cursiva", "italic", #selector(Coordinator.italic)),
            item("Subrayado", "underline", #selector(Coordinator.underline)),
            item("Tachado", "strikethrough", #selector(Coordinator.strike)),
            item("Encabezado", "textformat.size", #selector(Coordinator.heading)),
            UIBarButtonItem(barButtonSystemItem: .flexibleSpace, target: nil, action: nil),
            UIBarButtonItem(title: "Listo", style: .prominent, target: context.coordinator, action: #selector(Coordinator.done))
        ]
        view.inputAccessoryView = tools
        return view
    }
    func updateUIView(_ view: UITextView, context: Context) {
        context.coordinator.parent = self
        // Never replace text during IME composition or while UIKit owns edits.
        guard !view.isFirstResponder, view.markedTextRange == nil else { return }
        if view.text != text || context.coordinator.lastRichText != richText {
            let previous = selection ?? view.selectedRange
            view.attributedText = attributed()
            view.selectedRange = clamp(previous, length: view.attributedText.length)
            context.coordinator.lastRichText = richText
        }
    }
    func sizeThatFits(_ proposal: ProposedViewSize, uiView: UITextView, context: Context) -> CGSize? {
        guard let width = proposal.width, width > 0 else { return nil }
        let size = uiView.sizeThatFits(CGSize(width: width, height: .greatestFiniteMagnitude))
        return CGSize(width: width, height: max(28, ceil(size.height)))
    }
    private func attributed() -> NSAttributedString {
        if let richText, let value = try? NSAttributedString(data: richText, options: [.documentType: NSAttributedString.DocumentType.rtf], documentAttributes: nil), value.string == text {
            let adjusted = NSMutableAttributedString(attributedString: value)
            adjusted.addAttribute(.foregroundColor, value: UIColor.label, range: NSRange(location: 0, length: adjusted.length))
            return adjusted
        }
        return NSAttributedString(string: text, attributes: [.font: UIFont.preferredFont(forTextStyle: .body), .foregroundColor: UIColor.label])
    }
    private func clamp(_ range: NSRange, length: Int) -> NSRange {
        ReadingPosition(offset: 0, blockID: nil, selectionLocation: range.location,
                        selectionLength: range.length).clampedSelection(utf16Length: length)
    }
    @MainActor final class Coordinator: NSObject, UITextViewDelegate {
        var parent: DynamicTextView
        weak var view: UITextView?
        var lastRichText: Data?
        init(_ parent: DynamicTextView) { self.parent = parent; lastRichText = parent.richText }
        func textViewDidChange(_ textView: UITextView) {
            textView.invalidateIntrinsicContentSize()
            guard textView.markedTextRange == nil else { return }
            publish(textView)
        }
        func textViewDidEndEditing(_ textView: UITextView) {
            if textView.markedTextRange == nil && textView.text != parent.text { publish(textView) }
        }
        func textViewDidChangeSelection(_ textView: UITextView) {
            guard textView.isFirstResponder else { return }
            parent.onSelection(textView.selectedRange)
        }
        private func publish(_ view: UITextView, formatting: Bool = false) {
            let value = view.attributedText ?? NSAttributedString(string: "")
            let data = try? value.data(from: NSRange(location: 0, length: value.length),
                                      documentAttributes: [.documentType: NSAttributedString.DocumentType.rtf])
            lastRichText = data
            parent.onChange(value.string, data, formatting)
            parent.onSelection(view.selectedRange)
        }
        @objc func bold() { toggle(.traitBold) }
        @objc func italic() { toggle(.traitItalic) }
        @objc func underline() { line(.underlineStyle) }
        @objc func strike() { line(.strikethroughStyle) }
        @objc func done() { view?.resignFirstResponder() }

        private var current: [NSAttributedString.Key: Any] {
            guard let view else { return [:] }
            let selection = view.selectedRange
            return selection.length == 0 ? view.typingAttributes :
                view.textStorage.attributes(at: selection.location, effectiveRange: nil)
        }
        private var currentFont: UIFont {
            current[.font] as? UIFont ?? .preferredFont(forTextStyle: .body)
        }
        private func line(_ key: NSAttributedString.Key) {
            let enabled = (current[key] as? NSNumber)?.intValue ?? 0
            apply(key) { _ in enabled == 0 ? NSUnderlineStyle.single.rawValue : 0 }
        }
        @objc func heading() {
            let size = UIFont.preferredFont(forTextStyle: .title2).pointSize
            let target = currentFont.pointSize >= size ? UIFont.preferredFont(forTextStyle: .body).pointSize : size
            apply(.font) { font in font.withSize(target) }
        }
        private func toggle(_ trait: UIFontDescriptor.SymbolicTraits) {
            let removing = currentFont.fontDescriptor.symbolicTraits.contains(trait)
            apply(.font) { font in
                var traits = font.fontDescriptor.symbolicTraits
                if removing { traits.remove(trait) } else { traits.insert(trait) }
                guard let descriptor = font.fontDescriptor.withSymbolicTraits(traits) else { return font }
                return UIFont(descriptor: descriptor, size: font.pointSize)
            }
        }
        private func apply(_ key: NSAttributedString.Key, value: (UIFont) -> Any) {
            guard let view, view.markedTextRange == nil else { return }
            let range = view.selectedRange
            if range.length == 0 {
                view.typingAttributes[key] = value(currentFont)
                return
            }
            let original = NSAttributedString(attributedString: view.textStorage)
            view.textStorage.beginEditing()
            original.enumerateAttribute(.font, in: range) { font, run, _ in
                view.textStorage.addAttribute(key, value: value(font as? UIFont ?? .preferredFont(forTextStyle: .body)), range: run)
            }
            view.textStorage.endEditing()
            view.selectedRange = range
            view.invalidateIntrinsicContentSize()
            publish(view, formatting: true)
        }
    }
}
