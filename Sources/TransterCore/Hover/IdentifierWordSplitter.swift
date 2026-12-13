import Foundation

public enum IdentifierWordSplitter {
    public static func phrase(_ word: String) -> String {
        let parts = word.replacingOccurrences(of: "([A-Z])([A-Z][a-z])", with: "$1 $2", options: .regularExpression)
            .replacingOccurrences(of: "([a-z])([A-Z])", with: "$1 $2", options: .regularExpression)
            .split { $0 == "_" || $0 == "-" || $0 == " " }
        guard parts.count > 1 else { return word }
        return parts.map { $0 == $0.uppercased() ? String($0) : $0.lowercased() }.joined(separator: " ")
    }
}
