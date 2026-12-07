import SwiftUI
import Translation
import TransterCore
import TransterPlatform

/// The view owns its session for the entire asynchronous operation on macOS 15.
@MainActor
final class LanguagePackDownloadWindow: NSObject, NSWindowDelegate {
    private var operation = UUID()
    private var window: NSWindow?
    private var pending: CheckedContinuation<[String], Error>?

    func perform(source: Locale.Language, target: Locale.Language, texts: [String]? = nil) async throws -> [String] {
        try Task.checkCancellation()
        cancel()
        return try await withCheckedThrowingContinuation { continuation in
            let token = UUID()
            operation = token
            pending = continuation
            let view = Text(texts == nil ? "正在准备离线翻译语言包…" : "正在使用本地语言包翻译…")
                .padding().translationTask(source: source, target: target) { @Sendable [weak self] session in
                    do {
                        let result: [String]
                        if let texts { result = try await AppleTranslator.batch(texts, session: session) }
                        else { try await session.prepareTranslation(); result = [] }
                        guard !Task.isCancelled else { return }
                        await self?.complete(.success(result), token: token)
                    } catch {
                        guard !Task.isCancelled else { return }
                        await self?.complete(.failure(error), token: token)
                    }
                }
            let window = NSWindow(contentViewController: NSHostingController(rootView: view))
            window.title = "系统翻译"
            window.isReleasedWhenClosed = false
            window.delegate = self
            window.center()
            self.window = window
            if texts == nil {
                NSApp.activate(ignoringOtherApps: true)
                window.makeKeyAndOrderFront(nil)
            } else {
                window.alphaValue = 0
                window.ignoresMouseEvents = true
                window.orderBack(nil)
            }
        }
    }
    private func complete(_ result: Result<[String], Error>, token: UUID) {
        if operation == token { finish(result) }
    }
    func cancel() { finish(.failure(CancellationError())) }
    func windowWillClose(_ notification: Notification) { cancel() }
    private func finish(_ result: Result<[String], Error>) {
        window?.delegate = nil
        window?.orderOut(nil)
        window = nil
        pending?.resume(with: result)
        pending = nil
    }
}
