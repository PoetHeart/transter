import SwiftUI
import TransterCore

struct WordCard: View {
    let result: HoverWordResult
    let stage: HoverCardStage
    let style: OverlayStyle
    let width: CGFloat
    let heightLimit: CGFloat?
    @ObservedObject var book: WordBook
    let close: () -> Void
    @AppStorage("britishPronunciation") private var british = false
    @Environment(\.colorScheme) private var colorScheme

    private var entry: DictionaryEntry? { result.entry }
    private var compact: Bool { stage == .compact }
    private var pinned: Bool { stage == .pinned }
    private var size: CGFloat { style.fontSize }
    private var accent: Color {
        colorScheme == .dark ? Color(red: 0.54, green: 0.79, blue: 1) : Color(red: 0.08, green: 0.32, blue: 0.68)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: compact ? 9 : 12) {
            header
            if let heightLimit {
                ScrollView { definitions.padding(.trailing, 6) }
                    .scrollDisabled(!pinned)
                    .scrollIndicators(pinned ? .automatic : .hidden)
                    .frame(maxHeight: heightLimit)
            } else {
                definitions.fixedSize(horizontal: false, vertical: true)
            }
            Divider()
            if pinned { actions } else { hints }
        }
        .padding(.horizontal, 16).padding(.vertical, 13)
        .frame(width: width, height: heightLimit, alignment: .topLeading)
        .background(Color(nsColor: .windowBackgroundColor).opacity(pinned ? 1 : max(0.84, style.opacity)))
        .clipShape(RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(.primary.opacity(0.14)))
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline, spacing: 7) {
                Text(verbatim: result.word).font(.system(size: size + 4, weight: .bold))
                    .lineLimit(pinned ? 3 : 1).minimumScaleFactor(0.8).truncationMode(.middle)
                if let lemma = entry?.lemma {
                    Text(verbatim: "→ " + lemma).font(.system(size: size - 1)).foregroundStyle(.secondary).lineLimit(1)
                }
                Spacer(minLength: 0)
                if pinned {
                    Button(action: close) { Image(systemName: "xmark.circle.fill").font(.title3) }
                        .buttonStyle(.plain).foregroundStyle(.secondary).help("关闭卡片（⇧）")
                }
            }
            if let ipa = entry?.pronunciation {
                Text(verbatim: ipa).font(.system(size: max(12, size - 2))).foregroundStyle(.secondary).lineLimit(compact ? 1 : 2)
            }
        }.layoutPriority(1)
    }

    private var definitions: some View {
        VStack(alignment: .leading, spacing: compact ? 6 : 10) {
            if let entry {
                if let phrase = entry.matchedPhrase {
                    Text(verbatim: phrase.english + "  ·  " + phrase.chinese)
                        .fontWeight(.semibold).foregroundStyle(accent)
                        .padding(.horizontal, 9).padding(.vertical, 6)
                        .background(accent.opacity(0.1), in: RoundedRectangle(cornerRadius: 7))
                }
                if let recommended = entry.recommended {
                    Text("当前语境  \(recommended)").foregroundStyle(accent).fontWeight(.medium)
                }
                let groups = entry.groups
                let count = compact ? 3 : groups.count
                ForEach(Array(groups.prefix(count)), id: \.part) { group in
                    let limit = pinned ? group.meanings.count : (compact ? 3 : 7)
                    let more = group.meanings.count > limit
                    HStack(alignment: .firstTextBaseline, spacing: 7) {
                        Text(verbatim: group.part.rawValue).font(.system(size: max(11, size - 2), weight: .semibold))
                            .foregroundStyle(accent).frame(minWidth: max(36, size * 2.3), alignment: .leading)
                        Text(verbatim: group.meanings.prefix(limit).joined(separator: "；") + (more ? "…" : ""))
                            .lineLimit(pinned ? nil : (compact ? 2 : 3))
                    }
                }
                if !compact {
                    if !entry.forms.isEmpty {
                        section("词形变化") {
                            Text(verbatim: entry.forms.joined(separator: "  ·  "))
                        }
                    }
                    if !entry.phrases.isEmpty {
                        section("常用搭配") {
                            ForEach(entry.phrases, id: \.english) { phrase in
                                Text(verbatim: phrase.english + "   " + phrase.chinese)
                            }
                        }
                    }
                    if !entry.examples.isEmpty {
                        section("例句") {
                            ForEach(Array(entry.examples.prefix(pinned ? 3 : 1)), id: \.english) { example in
                                Text(verbatim: example.english)
                                Text(verbatim: example.chinese).foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            } else {
                Text(verbatim: result.translation).lineLimit(compact ? 3 : nil)
            }
        }
        .font(.system(size: size)).frame(maxWidth: .infinity, alignment: .leading)
    }

    private func section<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(verbatim: title).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
            content().font(.system(size: max(12, size - 1)))
        }
    }

    private var hints: some View {
        HStack {
            Label("⇧ 固定查看全部", systemImage: "pin")
            Spacer()
            Text("⌘ 整行翻译")
        }.font(.caption.weight(.medium)).foregroundStyle(.secondary).layoutPriority(1)
    }

    private var actions: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 13) {
                AccentPicker()
                Button { book.speak(result.word, british: british) } label: {
                    Image(systemName: "speaker.wave.2.fill").foregroundStyle(accent)
                }.help("朗读原词")
                Spacer(minLength: 0)
                Button { book.copy(result.translation) } label: { Label("复制", systemImage: "doc.on.doc") }
                let saved = book.contains(result.word)
                Button {
                    book.toggle(.init(word: result.word, translation: result.translation, entry: entry))
                } label: {
                    Label(saved ? "已收藏" : "收藏", systemImage: saved ? "star.fill" : "star")
                        .foregroundStyle(saved ? Color.orange : .primary)
                }.disabled(book.saving)
            }.buttonStyle(.plain)
            Text(book.message ?? "轻按 ⇧ 解除固定").foregroundStyle(.secondary).font(.caption)
        }.layoutPriority(1)
    }
}
