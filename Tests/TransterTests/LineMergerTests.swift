import Foundation
import Testing
@testable import TransterCore

@Test func paragraphGrouping() {
    func line(_ text: String, _ x: Int, _ y: Int) -> RecognizedLine {
        RecognizedLine(text: text, rectInRegion: CGRect(x: x, y: y, width: 80, height: 10), confidence: 1)
    }
    let result = LineMerger.merge([line("world",0,14), line("Hello",0,0), line("另一",150,0),
                                   line("段落",150,14), line("Separate",0,60)])
    #expect(result.map(\.text) == ["Hello world", "另一段落", "Separate"])
    #expect(result.first?.rectInRegion.height == 24)
}
