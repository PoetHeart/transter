import AppKit
import TransterCore

public struct TooltipLayout {
    public let frame: CGRect
    public let labelFrame: CGRect
    public static let maximumLines = 4

    public init(text: NSAttributedString, word: CGRect, screen: CGRect, maximumLines: Int = Self.maximumLines) {
        // Reserve the text field cell's horizontal drawing insets as well as the panel padding.
        let cellInset: CGFloat = 6
        let width = min(max(1, screen.width - 32), 520, ceil(text.size().width) + 24 + cellInset)
        let textWidth = max(1, width - 24 - cellInset)
        let bounds = text.boundingRect(with: CGSize(width: textWidth, height: CGFloat.greatestFiniteMagnitude),
                                       options: [.usesLineFragmentOrigin, .usesFontLeading])
        // Measure the four-line limit using the actual glyphs, including fallback fonts for IPA and CJK.
        let container = NSTextContainer(size: CGSize(width: textWidth, height: CGFloat.greatestFiniteMagnitude))
        container.lineFragmentPadding = 0
        container.maximumNumberOfLines = maximumLines
        container.lineBreakMode = .byWordWrapping
        let storage = NSTextStorage(attributedString: text)
        let manager = NSLayoutManager()
        storage.addLayoutManager(manager)
        manager.addTextContainer(container)
        let glyphs = manager.glyphRange(for: container)
        let visibleHeight = manager.usedRect(for: container).height
        let labelHeight = ceil(glyphs.length < manager.numberOfGlyphs ? visibleHeight : max(visibleHeight, bounds.height)) + 4
        let height = min(screen.height, labelHeight + 14)
        let x = min(max(screen.minX, word.midX - width / 2), screen.maxX - width)
        let above = word.maxY + 6
        let y = above + height <= screen.maxY ? above : word.minY - 6 - height
        frame = CGRect(x: x, y: min(max(y, screen.minY), screen.maxY - height), width: width, height: height)
        labelFrame = CGRect(x: 12, y: 7, width: max(1, width - 24), height: max(1, height - 14))
    }
}

package enum TooltipTextFormatter {
    package static func attributedText(word: String, translation: String, style: OverlayStyle) -> NSAttributedString {
        let text = NSMutableAttributedString(string: word + "  ", attributes: [
            .font: NSFont.systemFont(ofSize: style.fontSize, weight: .medium),
            .foregroundColor: NSColor(calibratedRed: 0.84, green: 0.9, blue: 1, alpha: 1)
        ])
        let gloss = NSMutableAttributedString(string: translation, attributes: [
            .font: NSFont.systemFont(ofSize: style.fontSize),
            .foregroundColor: NSColor.white
        ])
        if let ipa = translation.range(of: #"^/[^/]+/(?=\s|$)"#, options: .regularExpression) {
            gloss.addAttribute(.foregroundColor, value: NSColor.lightGray, range: NSRange(ipa, in: translation))
        }
        text.append(gloss)
        return text
    }
}
