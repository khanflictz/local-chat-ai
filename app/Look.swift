import SwiftUI

extension Color {
    init(_ light: UInt32, _ dark: UInt32) {
        func ns(_ h: UInt32) -> NSColor {
            NSColor(srgbRed: CGFloat(h >> 16 & 255) / 255, green: CGFloat(h >> 8 & 255) / 255, blue: CGFloat(h & 255) / 255, alpha: 1)
        }
        self.init(nsColor: NSColor(name: nil) { $0.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? ns(dark) : ns(light) })
    }
    static let brand = Color(0x0F766E, 0x4FD1BE)  // buttons, highlights
    static let onBrand = Color(0xFFFFFF, 0x06231F)
    static let page = Color(0xFBFAF7, 0x161817)
    static let card = Color(0xFFFFFF, 0x212423)
    static let bubble = Color(0xDDEFEA, 0x1F3D38)
    static let line = Color(0xE3E0D8, 0x343836)
    static let soft = Color(0x5F6561, 0xA2A9A5)
    static let alert = Color(0xA8480F, 0xF2A56B)
}
/// The app's mark, also drawn into its icon.
struct Mark: View {
    var size: CGFloat
    var body: some View {
        Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: size, height: size).accessibilityHidden(true)
    }
}
/// Answers: headings, lists, bold, links and code blocks.
struct Rich: View {
    let text: String
    private var parts: [(code: Bool, text: String)] {
        text.components(separatedBy: "```").enumerated().compactMap { i, s in
            if i % 2 == 1 {
                let cut = s.firstIndex(of: "\n")
                let body = cut.map { String(s[s.index(after: $0)...]) } ?? s
                return (true, body.trimmingCharacters(in: .newlines))
            }
            let t = s.trimmingCharacters(in: .whitespacesAndNewlines)
            return t.isEmpty ? nil : (false, t)
        }
    }
    static func style(_ s: String) -> AttributedString {
        var out = AttributedString()
        for (i, raw) in s.components(separatedBy: "\n").enumerated() {
            if i > 0 { out += AttributedString("\n") }
            var line = raw
            var heading = false
            if let r = line.range(of: "^#{1,6} +", options: .regularExpression) {
                line.removeSubrange(r)
                heading = true
            } else if let r = line.range(of: "^( *)[-*] +", options: .regularExpression) {
                line.replaceSubrange(r, with: line.prefix { $0 == " " } + "•  ")
            }
            var a =
                (try? AttributedString(markdown: line, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace)))
                ?? AttributedString(line)
            if heading { a.font = .system(size: 16.5, weight: .semibold) }
            out += a
        }
        return out
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            ForEach(Array(parts.enumerated()), id: \.offset) { _, p in
                if p.code {
                    Code(text: p.text)
                } else {
                    Text(Self.style(p.text)).font(.system(size: 14.5)).lineSpacing(4.5).textSelection(.enabled).frame(
                        maxWidth: .infinity, alignment: .leading)
                }
            }
        }
    }
}
struct Code: View {
    let text: String
    var body: some View {
        ScrollView(.horizontal) {
            Text(text).font(.system(size: 13, design: .monospaced)).lineSpacing(3).textSelection(.enabled).padding(14)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.card, in: RoundedRectangle(cornerRadius: 10)).overlay(RoundedRectangle(cornerRadius: 10).stroke(Color.line))
        .overlay(alignment: .topTrailing) { CopyButton(text: text).padding(8) }
    }
}
struct CopyButton: View {
    let text: String
    @State private var copied = false
    var body: some View {
        Button {
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(text, forType: .string)
            copied = true
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.4) { copied = false }
        } label: {
            Image(systemName: copied ? "checkmark" : "doc.on.doc").font(.system(size: 12)).foregroundStyle(
                copied ? Color.brand : Color.soft
            ).frame(width: 24, height: 24).contentShape(Rectangle())
        }
        .buttonStyle(.plain).help("Copy").accessibilityLabel("Copy")
    }
}
struct Bubble: View {
    let m: Message
    var waiting = false
    var body: some View {
        if m.mine {
            HStack {
                Spacer(minLength: 90)
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(m.files ?? [], id: \.self) {
                        Label($0, systemImage: "paperclip").font(.system(size: 12.5)).foregroundStyle(Color.soft)
                    }
                    if !m.text.isEmpty { Text(m.text).font(.system(size: 14.5)).lineSpacing(4).textSelection(.enabled) }
                }.padding(.horizontal, 15).padding(.vertical, 10).background(Color.bubble, in: RoundedRectangle(cornerRadius: 17))
            }
        } else {
            VStack(alignment: .leading, spacing: 7) {
                Text(m.model ?? "Answer").font(.system(size: 12, weight: .semibold)).foregroundStyle(Color.brand)
                if waiting {
                    HStack(spacing: 9) {
                        ProgressView().controlSize(.small)
                        Text("Loading the model…").font(.system(size: 13.5)).foregroundStyle(Color.soft)
                    }
                } else if m.failed == true {
                    Label(m.text, systemImage: "exclamationmark.triangle").font(.system(size: 13.5)).foregroundStyle(Color.alert)
                        .textSelection(.enabled)
                } else {
                    Rich(text: m.text)
                    CopyButton(text: m.text).padding(.leading, -6)
                }
            }.frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}
