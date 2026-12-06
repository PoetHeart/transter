import Foundation

public struct TextParagraph: Sendable, Equatable {
    public let text: String
    public let rectInRegion: CGRect
}
public enum LineMerger {
    public static func merge(_ lines: [RecognizedLine]) -> [TextParagraph] {
        let sorted = lines.sorted { a, b in
            (a.rectInRegion.minY, a.rectInRegion.minX) < (b.rectInRegion.minY, b.rectInRegion.minX)
        }
        var groups: [[RecognizedLine]] = []
        for line in sorted {
            let rect = line.rectInRegion
            let match = groups.indices.reversed().first { index in
                guard let last = groups[index].last?.rectInRegion else { return false }
                let height = min(last.height, rect.height)
                let gap = rect.minY - last.maxY
                let overlap = min(last.maxX, rect.maxX) - max(last.minX, rect.minX)
                return gap >= -height * 0.4 && gap < height * 1.5 && (overlap > 0 || abs(last.minX - rect.minX) < height)
            }
            if let match { groups[match].append(line) } else { groups.append([line]) }
        }
        return groups.map { group in
            var text = ""
            var bounds = CGRect.null
            for line in group {
                if !text.isEmpty && !(isCJK(text.last) && isCJK(line.text.first)) { text += " " }
                text += line.text
                bounds = bounds.union(line.rectInRegion)
            }
            return TextParagraph(text: text, rectInRegion: bounds)
        }
    }
    private static func isCJK(_ character: Character?) -> Bool {
        guard let value = character?.unicodeScalars.first?.value else { return false }
        return (0x3000...0x30ff).contains(value) || (0x3400...0x9fff).contains(value) ||
            (0xac00...0xd7af).contains(value) || (0xff00...0xffef).contains(value)
    }
}
