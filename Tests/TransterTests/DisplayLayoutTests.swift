import SwiftUI
import Testing
@testable import TransterCore
@testable import TransterPlatform

@Test func cardUsesCurrentMeasurementAndAvailableSide() {
    let screen = CGRect(x: -1000, y: 100, width: 1000, height: 600)
    for (point, side) in [(CGPoint(x: -520, y: 620), "below"), (CGPoint(x: -520, y: 150), "above"),
                          (CGPoint(x: -990, y: 390), "right"), (CGPoint(x: -60, y: 390), "left")] {
        let region = CGRect(origin: point, size: CGSize(width: 50, height: 20))
        let frame = OverlayLayout.cardFrame(region: region, screen: screen, measuredHeight: 119.3)
        #expect(frame.size == CGSize(width: 360, height: 120))
        #expect(screen.contains(frame))
        switch side {
        case "below": #expect(frame.maxY == region.minY)
        case "above": #expect(frame.minY == region.maxY)
        case "right": #expect(frame.minX == region.maxX)
        default: #expect(frame.maxX == region.minX)
        }
    }
    let large = OverlayLayout.cardFrame(region: screen, screen: screen, measuredHeight: 1000)
    #expect(large.size == CGSize(width: 968, height: 568))
    #expect(screen.contains(large))
}

@Test func wrappedBlocksExpandAndMoveLaterTextClear() {
    let rects = [CGRect(x: 10, y: 10, width: 50, height: 18),
                 CGRect(x: 180, y: 40, width: 20, height: 25)]
    let frames = OverlayLayout.blockFrames(rects: rects, width: 240, idealWidth: { _ in 300 }) { i, width in
        #expect(width == (i == 0 ? 230 : 60))
        return i == 0 ? 81 : 12
    }
    #expect(frames == [CGRect(x: 10, y: 10, width: 230, height: 81),
                       CGRect(x: 180, y: 91, width: 60, height: 25)])
    let screen = CGRect(x: -640, y: 50, width: 640, height: 460)
    for y in [60, 300] {
        let region = CGRect(x: -400, y: y, width: 240, height: 80)
        let frame = OverlayLayout.overlayFrame(region: region, screen: screen, measuredHeight: frames[1].maxY)
        #expect(frame.height == 116)
        #expect(frame.minY == max(screen.minY, region.maxY - 116))
        #expect(screen.contains(frame))
    }
}

@Test func tooltipWrapsDefinitionsAndStaysOnScreen() {
    let font = NSFont.systemFont(ofSize: 13)
    for width in [340, 900] {
        let screen = CGRect(x: -900, y: 100, width: width, height: 600)
        let word = CGRect(x: screen.minX, y: screen.maxY - 15, width: 40, height: 15)
        func layout(_ value: String) -> TooltipLayout {
            TooltipLayout(text: NSAttributedString(string: value, attributes: [.font: font]),
                          word: word, screen: screen)
        }
        let short = layout("word  单词")
        let long = layout("translation  " + String(repeating: "词义和用法。", count: 10))
        let fourLines = layout(Array(repeating: "中文释义", count: 4).joined(separator: "\n"))
        let fiveLines = layout(Array(repeating: "中文释义", count: 5).joined(separator: "\n"))
        #expect(abs(fourLines.labelFrame.height - fiveLines.labelFrame.height) <= 1)
        #expect(short.frame.width < 140)
        #expect(long.frame.width == min(520, screen.width - 32))
        #expect(long.labelFrame.height > short.labelFrame.height)
        #expect(long.labelFrame.width == long.frame.width - 24)
        #expect(screen.contains(long.frame))
        #expect(long.frame.maxY < word.minY)
    }
}

@MainActor
@Test func hostingViewMeasuresUpdatedTranslationsSynchronously() {
    for mode in [DisplayMode.panel, .overlay] {
        var style = OverlayStyle()
        style.mode = mode
        func content(_ text: String) -> OverlayView {
            let block = TranslatedBlock(id: "same", sourceText: "", translatedText: text,
                                        rectInRegion: CGRect(x: 0, y: 0, width: 20, height: 16))
            return OverlayView(blocks: [block], style: style, width: 360, minimumHeight: 0)
        }
        let host = NSHostingController(rootView: content("短译文"))
        let proposal = CGSize(width: 360, height: CGFloat.greatestFiniteMagnitude)
        let short = host.sizeThatFits(in: proposal)
        host.rootView = content(String(repeating: "长译文应当完整换行。", count: 15))
        let long = host.sizeThatFits(in: proposal)
        #expect(short.width == 360)
        #expect(short.height >= 16 && short.height < 80)
        #expect(long.width == short.width)
        #expect(long.height > short.height * 2)
        host.rootView = content("短译文")
        #expect(host.sizeThatFits(in: proposal) == short)
    }
}

@MainActor
@Test func styledTooltipMeasuresTheDisplayedFontAndGloss() {
    func layout(size: CGFloat) -> TooltipLayout {
        var style = OverlayStyle()
        style.fontSize = size
        let text = TooltipTextFormatter.attributedText(word: "word", translation: "/wɜːd/ 中文释义", style: style)
        for index in [0, 6, text.length - 1] {
            #expect((text.attribute(.font, at: index, effectiveRange: nil) as? NSFont)?.pointSize == size)
        }
        #expect(text.attribute(.foregroundColor, at: 6, effectiveRange: nil) as? NSColor == .lightGray)
        #expect(text.attribute(.foregroundColor, at: text.length - 1, effectiveRange: nil) as? NSColor == .white)
        return TooltipLayout(text: text, word: .zero, screen: CGRect(x: 0, y: 0, width: 220, height: 400))
    }
    let small = layout(size: 11)
    let large = layout(size: 28)
    #expect(large.labelFrame.height > small.labelFrame.height * 2)
    #expect(large.labelFrame.width > small.labelFrame.width)
}

@MainActor
@Test func anyActiveTranslationLightsMenuIcon() {
    for hover in [false, true] {
        for region in [false, true] {
            for subtitles in [false, true] {
                #expect(StatusBarAppearance.iconAlpha(hover: hover, region: region, subtitles: subtitles)
                        == ([hover, region, subtitles].contains(true) ? 1 : 0.45))
            }
        }
    }
}

@MainActor @Test func wholeLineTooltipExpandsPastWordDefinitionLimit() {
    let text = TooltipTextFormatter.attributedText(word: "Read the entire line.", translation: String(repeating: "完整显示译文。", count: 20),
                                               style: OverlayStyle())
    let screen = CGRect(x: -600, y: 100, width: 240, height: 800)
    let word = CGRect(x: -500, y: 400, width: 56, height: 20)
    let definition = TooltipLayout(text: text, word: word, screen: screen)
    let line = TooltipLayout(text: text, word: word, screen: screen, maximumLines: 0)
    #expect(line.labelFrame.height > definition.labelFrame.height)
    #expect(screen.contains(line.frame))
}

@Test @MainActor func reusedWordCardMeasuresTheCurrentContentAndClampsAgain() {
    struct Card: View {
        let height: CGFloat
        var body: some View { Text("单词卡").frame(width: 324, height: height) }
    }
    let host = WordCardHost<Card, Int>(rootView: nil)
    let short = host.display(key: 1, maximumHeight: 300) { _ in Card(height: 112) }
    #expect(short == 112)
    host.rootView = nil
    let long = host.display(key: 2, maximumHeight: 300) { Card(height: $0 ?? 502) }
    #expect(long == 502)
    #expect(host.rootView?.height == 300)
    var calls = 0
    let again = host.display(key: 2, maximumHeight: 260) { limit in
        calls += 1
        return Card(height: limit ?? 502)
    }
    #expect(calls == 1 && again == 502 && host.rootView?.height == 260)
    host.resetMeasurement()
    let resized = host.display(key: 2, maximumHeight: 260) { _ in Card(height: 132) }
    #expect(resized == 132)
    let pinned = host.display(key: nil, maximumHeight: 600) { _ in Card(height: 500) }
    #expect(pinned == 500)
}
