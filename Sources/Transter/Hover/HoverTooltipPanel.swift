import AppKit
import SwiftUI
import TransterCore
import TransterPlatform

@MainActor
private final class CardPanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

@MainActor
final class HoverTooltipPanel {
    private let panel = CardPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
    var windowID: CGWindowID { CGWindowID(panel.windowNumber) }
    var onClose: (() -> Void)?
    private let book: WordBook
    private let lineView = NSView()
    private let label = NSTextField(wrappingLabelWithString: "")
    private typealias CardHost = WordCardHost<WordCard, MeasurementKey>
    private var cardHost: CardHost?
    private struct MeasurementKey: Equatable {
        let word: String
        let translation: String
        let entry: DictionaryEntry?
        let stage: HoverCardStage
        let width: CGFloat
        let fontSize: CGFloat
    }
    private var displayed: (HoverWordResult, CGRect)?
    private var stage = HoverCardStage.compact
    private var expansion: Task<Void, Never>?
    var isPinned: Bool { stage == .pinned }
    var canPin: Bool { displayed?.0.granularity == .word }

    var style = OverlayStyle() {
        didSet { if style != oldValue { render() } }
    }

    init(book: WordBook) {
        self.book = book
        lineView.wantsLayer = true
        label.maximumNumberOfLines = 0
        label.lineBreakMode = .byWordWrapping
        lineView.layer?.cornerRadius = 10
        lineView.addSubview(label)
        panel.level = .statusBar
        panel.ignoresMouseEvents = true
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hidesOnDeactivate = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        panel.sharingType = .none
    }

    func show(_ result: HoverWordResult, in screen: CGRect) {
        cancelExpansion()
        stage = .compact
        displayed = (result, screen)
        render()
        if !panel.isVisible {
            panel.alphaValue = 0
            panel.orderFrontRegardless()
            NSAnimationContext.runAnimationGroup { context in
                context.duration = 0.09
                panel.animator().alphaValue = 1
            }
        }
        if result.entry != nil {
            expansion = Task { [weak self] in
                do { try await Task.sleep(for: .milliseconds(800)) } catch { return }
                guard let self, stage == .compact else { return }
                stage = .expanded
                render()
            }
        }
    }

    func cancelExpansion() {
        expansion?.cancel()
        expansion = nil
    }

    func pin() {
        guard canPin else { return }
        cancelExpansion()
        stage = .pinned
        render()
    }

    private func render() {
        guard let (result, screen) = displayed else { return }
        panel.ignoresMouseEvents = !isPinned
        panel.hasShadow = result.granularity == .word
        if result.granularity == .line {
            cardHost?.rootView = nil
            lineView.layer?.backgroundColor = NSColor.black.withAlphaComponent(style.opacity).cgColor
            let text = TooltipTextFormatter.attributedText(word: result.word, translation: result.translation, style: style)
            let layout = TooltipLayout(text: text, word: result.wordScreenRect, screen: screen, maximumLines: 0)
            label.attributedStringValue = text
            label.preferredMaxLayoutWidth = layout.labelFrame.width
            if panel.contentView !== lineView { panel.contentView = lineView }
            panel.setFrame(layout.frame, display: true)
            label.frame = layout.labelFrame
        } else {
            let layout = WordCardLayout(word: result.wordScreenRect, screen: screen, stage: stage, fontSize: style.fontSize)
            func card(_ limit: CGFloat?) -> WordCard {
                WordCard(result: result, stage: stage, style: style, width: layout.width, heightLimit: limit, book: book) {
                    [weak self] in self?.onClose?()
                }
            }
            let host = cardHost ?? CardHost(rootView: nil)
            cardHost = host
            let key = MeasurementKey(word: result.word, translation: result.translation, entry: result.entry,
                                     stage: stage, width: layout.width, fontSize: style.fontSize)
            let ideal = host.display(key: isPinned ? nil : key, maximumHeight: layout.maximumHeight, content: card)
            if panel.contentView !== host { panel.contentView = host }
            let frame = layout.frame(measuredHeight: ideal)
            let resized = panel.frame.size != frame.size
            if panel.frame != frame { panel.setFrame(frame, display: true) }
            if resized { panel.invalidateShadow() }
        }
    }

    func hide() {
        cancelExpansion()
        displayed = nil
        stage = .compact
        panel.ignoresMouseEvents = true
        panel.orderOut(nil)
        cardHost?.rootView = nil
        label.stringValue = ""
    }

    func releaseCachedViews() {
        cardHost?.resetMeasurement()
        guard displayed == nil else { return }
        panel.contentView = nil
        cardHost = nil
    }
}
