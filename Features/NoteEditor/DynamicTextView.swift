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
        view.accessibilityLabel = tr("Bloque de texto")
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
        let format = UIBarButtonItem(image: UIImage(systemName: "textformat"), menu: UIMenu(children: []))
        format.accessibilityLabel = tr("Más formatos")
        context.coordinator.format = format
        context.coordinator.updatePoints()
        let done = item(tr("Listo"), "checkmark", #selector(Coordinator.done))
        done.style = .prominent
        let tap = UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.checkTap(_:)))
        tap.cancelsTouchesInView = false
        tap.delegate = context.coordinator
        view.addGestureRecognizer(tap)
        tools.items = [
            item(tr("Negrita"), "bold", #selector(Coordinator.bold)),
            item(tr("Cursiva"), "italic", #selector(Coordinator.italic)),
            format,
            item(tr("Lista de tareas"), "checklist", #selector(Coordinator.checklist)),
            UIBarButtonItem(barButtonSystemItem: .flexibleSpace, target: nil, action: nil),
            done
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
    @MainActor final class Coordinator: NSObject, UITextViewDelegate, UIGestureRecognizerDelegate {
        weak var format: UIBarButtonItem?
        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool { true }
        func textViewDidBeginEditing(_ textView: UITextView) { updatePoints() }
        func updatePoints() {
            let label = "\(Int(currentFont.pointSize.rounded())) pt"
            guard let format, format.accessibilityValue != label else { return }
            format.accessibilityValue = label
            format.menu = UIMenu(children: [
                UIAction(title: tr("Tamaño en puntos · ") + label, image: UIImage(systemName: "textformat.size")) { [weak self] _ in self?.fontSize() },
                UIAction(title: tr("Subrayado"), image: UIImage(systemName: "underline")) { [weak self] _ in self?.underline() },
                UIAction(title: tr("Tachado"), image: UIImage(systemName: "strikethrough")) { [weak self] _ in self?.strike() },
                UIAction(title: tr("Encabezado"), image: UIImage(systemName: "textformat")) { [weak self] _ in self?.heading() }
            ])
        }

        func textView(_ textView: UITextView, shouldChangeTextIn range: NSRange, replacementText text: String) -> Bool {
            guard text == "\n", textView.markedTextRange == nil,
                  let edit = TextTools.nextTask(textView.textStorage.string as NSString, range) else { return true }
            let attributes = textView.typingAttributes
            textView.textStorage.replaceCharacters(in: edit.range,
                with: NSAttributedString(string: edit.value, attributes: attributes))
            textView.selectedRange = NSRange(location: edit.range.location + edit.value.utf16.count, length: 0)
            textView.typingAttributes = attributes
            textView.invalidateIntrinsicContentSize()
            publish(textView, formatting: true)
            return false
        }

        @objc func fontSize() {
            guard let view, view.markedTextRange == nil, let controller = view.window?.rootViewController else { return }
            var presenter = controller
            while let next = presenter.presentedViewController { presenter = next }
            let range = view.selectedRange
            let size = currentFont.pointSize
            let alert = UIAlertController(title: tr("Tamaño en puntos"), message: tr("De 1 a 48 pt"), preferredStyle: .alert)
            alert.addTextField { field in
                field.text = String(Int(size.rounded()))
                field.keyboardType = .numberPad
                field.clearButtonMode = .always
            }
            alert.addAction(UIAlertAction(title: tr("Cancelar"), style: .cancel) { [weak view] _ in view?.becomeFirstResponder() })
            alert.addAction(UIAlertAction(title: tr("Aplicar"), style: .default) { [weak self, weak alert] _ in
                guard let self, let view = self.view else { return }
                view.becomeFirstResponder()
                view.selectedRange = self.parent.clamp(range, length: view.textStorage.length)
                guard let value = Int(alert?.textFields?.first?.text ?? "") else { return }
                self.apply(.font) { $0.withSize(TextTools.size(value)) }
                self.updatePoints()
            })
            presenter.present(alert, animated: true)
        }

        @objc func checklist() {
            guard let view, view.markedTextRange == nil else { return }
            let range = view.selectedRange
            let string = String(view.textStorage.string) as NSString
            let lines = string.lineRange(for: range)
            var starts = [lines.location]
            var cursor = lines.location
            while cursor < NSMaxRange(lines) {
                let next = NSMaxRange(string.lineRange(for: NSRange(location: cursor, length: 0)))
                guard next > cursor, next < NSMaxRange(lines) else { break }
                starts.append(next)
                cursor = next
            }
            let remove = starts.allSatisfy { TextTools.mark(string, at: $0) != nil }
            let originalLength = view.textStorage.length
            let attributes = view.typingAttributes
            view.textStorage.beginEditing()
            for index in starts.reversed() {
                if remove { view.textStorage.deleteCharacters(in: NSRange(location: index, length: 2)) }
                else if TextTools.mark(string, at: index) == nil {
                    view.textStorage.insert(NSAttributedString(string: "☐ ", attributes: attributes), at: index)
                }
            }
            view.textStorage.endEditing()
            let end = NSMaxRange(range) + view.textStorage.length - originalLength
            view.selectedRange = NSRange(location: max(lines.location, end), length: 0)
            view.invalidateIntrinsicContentSize()
            publish(view, formatting: true)
        }

        @objc func checkTap(_ gesture: UITapGestureRecognizer) {
            guard let view, view.markedTextRange == nil else { return }
            let point = gesture.location(in: view)
            guard let position = view.closestPosition(to: point) else { return }
            let offset = view.offset(from: view.beginningOfDocument, to: position)
            let text = view.textStorage.string as NSString
            let start = text.lineRange(for: NSRange(location: offset, length: 0)).location
            guard let mark = TextTools.mark(text, at: start),
                  let first = view.position(from: view.beginningOfDocument, offset: start),
                  let last = view.position(from: first, offset: 1),
                  let range = view.textRange(from: first, to: last),
                  view.firstRect(for: range).insetBy(dx: -4, dy: -2).contains(point) else { return }
            view.textStorage.replaceCharacters(in: NSRange(location: start, length: 1), with: mark == "☐" ? "☑" : "☐")
            publish(view, formatting: true)
            Design.tick()
        }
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
            updatePoints()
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

enum TextTools {
    static func nextTask(_ text: NSString, _ range: NSRange) -> (range: NSRange, value: String)? {
        guard range.length == 0, range.location <= text.length else { return nil }
        let line = text.lineRange(for: range)
        guard mark(text, at: line.location) != nil, range.location >= line.location + 2 else { return nil }
        let contents = text.substring(with: line).dropFirst(2)
        if contents.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            let length = 2 + contents.prefix(while: { !$0.isNewline }).utf16.count
            return (NSRange(location: line.location, length: length), "")
        }
        return (range, "\n☐ ")
    }

    static func size(_ points: Int) -> CGFloat { CGFloat(min(48, max(1, points))) }
    static func mark(_ text: NSString, at start: Int) -> String? {
        guard start >= 0, start + 2 <= text.length else { return nil }
        let prefix = text.substring(with: NSRange(location: start, length: 2))
        return prefix == "☐ " || prefix == "☑ " ? String(prefix.prefix(1)) : nil
    }
}
