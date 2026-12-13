import SwiftUI
import TransterCore
import TransterPlatform

@MainActor
final class WordBook: ObservableObject {
    @Published private(set) var words: [SavedWord] = []
    @Published private(set) var saving = true
    @Published var message: String?
    private let storage = WordBookStore()
    private lazy var speaker = WordSpeaker()
    private var notice: Task<Void, Never>?

    init() {
        Task {
            defer { saving = false }
            do { words = try await storage.load() }
            catch { message = "单词本读取失败，未改动原文件。" }
        }
    }

    func contains(_ word: String) -> Bool {
        words.contains { $0.id == SavedWord.key(for: word) }
    }

    func toggle(_ word: SavedWord) {
        guard !saving else { return }
        saving = true
        Task {
            defer { saving = false }
            do {
                words = try await storage.toggle(word)
                feedback(contains(word.word) ? "已收藏" : "已取消收藏")
            } catch { feedback("单词本保存失败") }
        }
    }

    func speak(_ word: String, british: Bool) {
        if !speaker.speak(word, british: british) { feedback("请在系统设置中安装英语语音") }
    }

    func copy(_ text: String) {
        NSPasteboard.general.clearContents()
        feedback(NSPasteboard.general.setString(text, forType: .string) ? "已复制" : "复制失败")
    }

    private func feedback(_ text: String) {
        notice?.cancel()
        message = text
        notice = Task {
            try? await Task.sleep(for: .seconds(1.6))
            if !Task.isCancelled { message = nil }
        }
    }
}

struct AccentPicker: View {
    @AppStorage("britishPronunciation") private var british = false
    var body: some View {
        Picker("发音", selection: $british) {
            Text("美式").tag(false)
            Text("英式").tag(true)
        }.pickerStyle(.segmented).labelsHidden().frame(width: 106)
    }
}

struct WordBookView: View {
    @ObservedObject var book: WordBook
    @AppStorage("britishPronunciation") private var british = false
    @State private var query = ""
    @State private var selection: String?

    var body: some View {
        let filtered = book.words.filter { $0.matches(query) }
        HSplitView {
            VStack(alignment: .leading, spacing: 0) {
                TextField("搜索单词或中文释义", text: $query)
                    .textFieldStyle(.roundedBorder).padding(12)
                List(filtered, selection: $selection) { item in
                    VStack(alignment: .leading, spacing: 4) {
                        Text(verbatim: item.word).font(.headline)
                        Text(verbatim: item.meaning).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                    }.padding(.vertical, 4).tag(item.id)
                }.listStyle(.sidebar)
                Divider()
                Text("共 \(filtered.count) 个单词").font(.caption).foregroundStyle(.secondary).padding(12)
            }
            .frame(minWidth: 195, idealWidth: 226, maxWidth: 300)
            .background(.quaternary.opacity(0.35))
            if let item = filtered.first(where: { $0.id == selection }) ?? filtered.first {
                VStack(alignment: .leading, spacing: 16) {
                    HStack {
                        AccentPicker()
                        Button("朗读", systemImage: "speaker.wave.2") { book.speak(item.word, british: british) }
                        Spacer()
                        Button("复制", systemImage: "doc.on.doc") { book.copy(item.meaning) }
                        Button("取消收藏", systemImage: "star.fill") { book.toggle(item) }.disabled(book.saving)
                    }
                    Divider()
                    ScrollView {
                        VStack(alignment: .leading, spacing: 13) {
                            Text(verbatim: item.word).font(.largeTitle.bold())
                            if let pronunciation = item.pronunciation {
                                Text(verbatim: pronunciation).foregroundStyle(.secondary)
                            }
                            Text(verbatim: item.meaning).lineSpacing(5).font(.title3)
                            if !item.examples.isEmpty {
                                Divider()
                                Text("例句").font(.headline)
                                ForEach(item.examples, id: \.english) { example in
                                    VStack(alignment: .leading, spacing: 4) {
                                        Text(verbatim: example.english)
                                        Text(verbatim: example.chinese).foregroundStyle(.secondary)
                                    }
                                }
                            }
                        }.textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading)
                    }
                    if let message = book.message { Text(message).foregroundStyle(.secondary) }
                }.padding(22).frame(minWidth: 460, maxWidth: .infinity)
            } else {
                ContentUnavailableView(query.isEmpty ? "还没有收藏" : "未找到匹配的单词",
                                       systemImage: query.isEmpty ? "bookmark" : "magnifyingglass",
                                       description: Text(book.message ?? (query.isEmpty ? "悬停查词时轻按 ⇧ 固定卡片，再点击收藏。" : "请尝试其他关键词。")))
                    .frame(minWidth: 460, maxWidth: .infinity)
            }
        }
        .frame(minWidth: 700, idealWidth: 800, minHeight: 420, idealHeight: 500)
    }
}
