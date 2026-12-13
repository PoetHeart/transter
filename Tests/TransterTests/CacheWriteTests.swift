import Foundation
import Testing
@testable import TransterCore

@Test func cacheWriteBurstHasOneDeadlineAndBoundedDelay() {
    var batch = CacheWriteBatch()
    let first = ContinuousClock.now
    batch.changed(at: first)
    #expect(batch.deadline == first.advanced(by: .seconds(2)))
    for second in 1...14 {
        batch.changed(at: first.advanced(by: .seconds(second)))
        #expect(batch.deadline == first.advanced(by: .seconds(min(15, second + 2))))
    }
}

@Test func cacheFlushSkipsCleanAndIdenticalValuesButSavesPendingChanges() async throws {
    let url = URL.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: url) }
    let cache = TranslationCache(storageURL: url)
    try await cache.flush()
    #expect(!FileManager.default.fileExists(atPath: url.path))
    for i in 0..<100 { await cache.set("译\(i)", for: "row \(i)", target: "zh") }
    try await cache.flush()
    let old = Date(timeIntervalSince1970: 1_700_000_000)
    try FileManager.default.setAttributes([.modificationDate: old], ofItemAtPath: url.path)
    await cache.set("译99", for: "row  99", target: "zh")
    try await cache.flush()
    #expect(try url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate == old)
    #expect(await TranslationCache(storageURL: url).count == 100)
    await cache.set("更新", for: "row 99", target: "zh")
    try await cache.flush()
    #expect(await TranslationCache(storageURL: url).get("row 99", target: "zh") == "更新")
}
