import AppKit
import TransterCore

extension RecentTranslation {
    @MainActor
    package func copy(to pasteboard: NSPasteboard) -> String {
        copy { value in
            pasteboard.clearContents()
            return pasteboard.setString(value, forType: .string)
        }
    }
}
