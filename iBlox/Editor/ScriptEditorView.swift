import SwiftUI
import UIKit

struct ScriptEditorView: View {
    @ObservedObject var editor: EditorState
    let script: Instance

    var body: some View {
        CodeEditor(initialText: script.source) { text in
            editor.updateSource(script, text)
        }
        .background(Color(uiColor: LuauTheme.background))
    }
}

enum LuauTheme {
    static let background = UIColor(red: 0.145, green: 0.145, blue: 0.145, alpha: 1)
    static let gutter = UIColor(red: 0.42, green: 0.42, blue: 0.42, alpha: 1)
    static let text = UIColor(red: 0.80, green: 0.80, blue: 0.80, alpha: 1)
    static let keyword = UIColor(red: 0.97, green: 0.43, blue: 0.49, alpha: 1)
    static let string = UIColor(red: 0.68, green: 0.95, blue: 0.58, alpha: 1)
    static let number = UIColor(red: 1.00, green: 0.78, blue: 0.00, alpha: 1)
    static let comment = UIColor(red: 0.40, green: 0.40, blue: 0.40, alpha: 1)
    static let builtin = UIColor(red: 0.52, green: 0.84, blue: 0.97, alpha: 1)
    static let font = UIFont.monospacedSystemFont(ofSize: 14, weight: .regular)
}

struct CodeEditor: UIViewRepresentable {
    let initialText: String
    var onChange: (String) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(onChange: onChange) }

    func makeUIView(context: Context) -> LineNumberTextView {
        let tv = LineNumberTextView(usingTextLayoutManager: false)
        tv.backgroundColor = LuauTheme.background
        tv.textColor = LuauTheme.text
        tv.font = LuauTheme.font
        tv.autocapitalizationType = .none
        tv.autocorrectionType = .no
        tv.smartQuotesType = .no
        tv.smartDashesType = .no
        tv.smartInsertDeleteType = .no
        tv.spellCheckingType = .no
        tv.keyboardAppearance = .dark
        tv.alwaysBounceVertical = true
        tv.keyboardDismissMode = .interactive
        tv.textContainerInset = UIEdgeInsets(top: 10, left: 46, bottom: 60, right: 10)
        tv.delegate = context.coordinator
        tv.text = initialText
        tv.inputAccessoryView = context.coordinator.makeAccessory(for: tv)
        LuauHighlighter.highlight(tv.textStorage)
        return tv
    }

    func updateUIView(_ uiView: LineNumberTextView, context: Context) {
        context.coordinator.onChange = onChange
    }

    final class Coordinator: NSObject, UITextViewDelegate {
        var onChange: (String) -> Void
        weak var textView: UITextView?
        init(onChange: @escaping (String) -> Void) { self.onChange = onChange }

        func textViewDidChange(_ textView: UITextView) {
            let sel = textView.selectedRange
            LuauHighlighter.highlight(textView.textStorage)
            textView.selectedRange = sel
            textView.setNeedsDisplay()
            onChange(textView.text)
        }

        func textViewDidChangeSelection(_ textView: UITextView) { textView.setNeedsDisplay() }

        func textView(_ textView: UITextView, shouldChangeTextIn range: NSRange, replacementText text: String) -> Bool {
            guard text == "\n" else { return true }
            let ns = textView.text as NSString
            let lineRange = ns.lineRange(for: NSRange(location: range.location, length: 0))
            let line = ns.substring(with: NSRange(location: lineRange.location, length: max(0, range.location - lineRange.location)))
            let indent = String(line.prefix { $0 == "\t" || $0 == " " })
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            let opens = trimmed.hasSuffix("then") || trimmed.hasSuffix("do") || trimmed.hasSuffix("else") ||
                trimmed.hasSuffix("repeat") || trimmed.hasSuffix("{") ||
                (trimmed.contains("function") && trimmed.hasSuffix(")"))
            let insert = "\n" + indent + (opens ? "\t" : "")
            textView.textStorage.replaceCharacters(in: range, with: NSAttributedString(string: insert, attributes: [.font: LuauTheme.font, .foregroundColor: LuauTheme.text]))
            textView.selectedRange = NSRange(location: range.location + (insert as NSString).length, length: 0)
            textViewDidChange(textView)
            return false
        }

        func makeAccessory(for tv: UITextView) -> UIView {
            textView = tv
            let bar = UIInputView(frame: CGRect(x: 0, y: 0, width: 320, height: 44), inputViewStyle: .keyboard)
            let scroll = UIScrollView()
            scroll.showsHorizontalScrollIndicator = false
            scroll.translatesAutoresizingMaskIntoConstraints = false
            let stack = UIStackView()
            stack.axis = .horizontal
            stack.spacing = 6
            stack.translatesAutoresizingMaskIntoConstraints = false
            let keys = ["⇥", "(", ")", "\"", "=", ".", ":", ",", "[", "]", "{", "}", "--", "end", "local", "function", "then", "~=", "#"]
            for k in keys {
                var cfg = UIButton.Configuration.filled()
                cfg.title = k
                cfg.baseBackgroundColor = UIColor(white: 0.3, alpha: 1)
                cfg.baseForegroundColor = .white
                cfg.contentInsets = NSDirectionalEdgeInsets(top: 6, leading: 12, bottom: 6, trailing: 12)
                let b = UIButton(configuration: cfg, primaryAction: UIAction { [weak self] _ in
                    self?.insert(k == "⇥" ? "\t" : (k == "end" || k == "local" || k == "function" || k == "then" ? k + " " : k))
                })
                stack.addArrangedSubview(b)
            }
            var doneCfg = UIButton.Configuration.filled()
            doneCfg.image = UIImage(systemName: "keyboard.chevron.compact.down")
            doneCfg.baseBackgroundColor = UIColor(red: 0.2, green: 0.37, blue: 1, alpha: 1)
            let done = UIButton(configuration: doneCfg, primaryAction: UIAction { [weak tv] _ in tv?.resignFirstResponder() })
            done.translatesAutoresizingMaskIntoConstraints = false
            scroll.addSubview(stack)
            bar.addSubview(scroll)
            bar.addSubview(done)
            NSLayoutConstraint.activate([
                done.trailingAnchor.constraint(equalTo: bar.trailingAnchor, constant: -8),
                done.centerYAnchor.constraint(equalTo: bar.centerYAnchor),
                scroll.leadingAnchor.constraint(equalTo: bar.leadingAnchor, constant: 8),
                scroll.trailingAnchor.constraint(equalTo: done.leadingAnchor, constant: -8),
                scroll.topAnchor.constraint(equalTo: bar.topAnchor),
                scroll.bottomAnchor.constraint(equalTo: bar.bottomAnchor),
                stack.leadingAnchor.constraint(equalTo: scroll.contentLayoutGuide.leadingAnchor),
                stack.trailingAnchor.constraint(equalTo: scroll.contentLayoutGuide.trailingAnchor),
                stack.centerYAnchor.constraint(equalTo: scroll.frameLayoutGuide.centerYAnchor),
                stack.heightAnchor.constraint(equalToConstant: 34)
            ])
            return bar
        }

        private func insert(_ s: String) {
            guard let tv = textView else { return }
            tv.insertText(s)
        }
    }
}

final class LineNumberTextView: UITextView {
    override func layoutSubviews() {
        super.layoutSubviews()
        setNeedsDisplay()
    }

    override func draw(_ rect: CGRect) {
        super.draw(rect)
        let lm = layoutManager
        let attrs: [NSAttributedString.Key: Any] = [
            .font: UIFont.monospacedDigitSystemFont(ofSize: 12, weight: .regular),
            .foregroundColor: LuauTheme.gutter
        ]
        let ctx = UIGraphicsGetCurrentContext()
        ctx?.setFillColor(LuauTheme.background.cgColor)
        ctx?.fill(CGRect(x: bounds.minX, y: bounds.minY, width: 40, height: bounds.height))

        let text = self.text as NSString
        let visible = CGRect(x: 0, y: contentOffset.y - textContainerInset.top, width: bounds.width, height: bounds.height)
        let glyphRange = lm.glyphRange(forBoundingRect: visible, in: textContainer)
        let charRange = lm.characterRange(forGlyphRange: glyphRange, actualGlyphRange: nil)

        func drawNumber(_ n: Int, _ frag: CGRect) {
            let y = frag.minY + textContainerInset.top
            let str = "\(n)" as NSString
            let size = str.size(withAttributes: attrs)
            str.draw(at: CGPoint(x: 36 - size.width, y: y + (frag.height - size.height) / 2), withAttributes: attrs)
        }

        let startLoc = min(charRange.location, text.length)
        var idx = startLoc < text.length ? text.lineRange(for: NSRange(location: startLoc, length: 0)).location : startLoc
        var lineNumber = 1 + text.substring(to: idx).utf16.reduce(0) { $0 + ($1 == 10 ? 1 : 0) }
        let end = NSMaxRange(charRange)
        while idx < text.length && idx <= end {
            let lineRange = text.lineRange(for: NSRange(location: idx, length: 0))
            let glyph = lm.glyphIndexForCharacter(at: idx)
            drawNumber(lineNumber, lm.lineFragmentRect(forGlyphAt: glyph, effectiveRange: nil))
            lineNumber += 1
            let next = NSMaxRange(lineRange)
            if next <= idx { break }
            idx = next
        }
        if text.length == 0 || text.hasSuffix("\n") {
            let extra = lm.extraLineFragmentRect
            drawNumber(lineNumber, extra == .zero ? CGRect(x: 0, y: 0, width: 10, height: LuauTheme.font.lineHeight) : extra)
        }
    }
}

enum LuauHighlighter {
    private static let keywords = ["and", "break", "do", "else", "elseif", "end", "false", "for", "function", "if", "in",
                                   "local", "nil", "not", "or", "repeat", "return", "then", "true", "until", "while",
                                   "continue", "export", "type", "self"]
    private static let builtins = ["game", "workspace", "script", "Instance", "Vector3", "Vector2", "CFrame", "Color3",
                                   "BrickColor", "UDim2", "UDim", "Enum", "task", "print", "warn", "error", "require",
                                   "pairs", "ipairs", "math", "string", "table", "typeof", "type", "tostring", "tonumber",
                                   "wait", "spawn", "delay", "tick", "os", "coroutine", "TweenInfo", "Ray", "RaycastParams",
                                   "pcall", "xpcall", "setmetatable", "getmetatable", "select", "unpack", "buffer"]

    private static let rules: [(NSRegularExpression, UIColor)] = {
        func re(_ p: String, _ opts: NSRegularExpression.Options = []) -> NSRegularExpression {
            try! NSRegularExpression(pattern: p, options: opts)
        }
        return [
            (re("\\b(" + builtins.joined(separator: "|") + ")\\b"), LuauTheme.builtin),
            (re("\\b(" + keywords.joined(separator: "|") + ")\\b"), LuauTheme.keyword),
            (re("\\b(0x[0-9a-fA-F_]+|\\d[\\d_]*(\\.\\d+)?([eE][+-]?\\d+)?)\\b"), LuauTheme.number),
            (re("\"(\\\\.|[^\"\\\\\\n])*\"|'(\\\\.|[^'\\\\\\n])*'|`(\\\\.|[^`\\\\])*`"), LuauTheme.string),
            (re("\\[(=*)\\[[\\s\\S]*?\\]\\1\\]"), LuauTheme.string),
            (re("--\\[(=*)\\[[\\s\\S]*?\\]\\1\\]|--[^\\n]*"), LuauTheme.comment),
        ]
    }()

    static func highlight(_ storage: NSTextStorage) {
        let full = NSRange(location: 0, length: storage.length)
        let text = storage.string
        storage.beginEditing()
        storage.setAttributes([.font: LuauTheme.font, .foregroundColor: LuauTheme.text], range: full)
        for (regex, color) in rules {
            regex.enumerateMatches(in: text, range: full) { m, _, _ in
                if let r = m?.range { storage.addAttribute(.foregroundColor, value: color, range: r) }
            }
        }
        storage.endEditing()
    }
}
