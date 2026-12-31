// Checks the Swift side without a window and without Xcode: chat history, reading files, and the way to the engine.
import AppKit
import SwiftUI

var failed = 0
func check(_ name: String, _ ok: @autoclosure () throws -> Bool) {
    let good = (try? ok()) ?? false
    print(good ? "ok    " : "FAIL  ", name)
    if !good { failed += 1 }
}
func refuses(_ work: () throws -> Void) -> Bool {
    do { try work() } catch { return true }
    return false
}
func picture(_ words: String) -> NSImage {
    NSImage(size: NSSize(width: 900, height: 200), flipped: false) { r in
        NSColor.white.setFill()
        r.fill()
        (words as NSString).draw(
            at: NSPoint(x: 40, y: 70), withAttributes: [.font: NSFont.systemFont(ofSize: 56), .foregroundColor: NSColor.black])
        return true
    }
}

@main struct Checks {
    static func main() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: dir) }
        func file(_ name: String, _ data: Data) throws -> URL {
            let url = dir.appendingPathComponent(name)
            try data.write(to: url)
            return url
        }
        func read(_ url: URL, vision: Bool = false) throws -> Attachment {
            var a = Attachment()
            try a.add(url, vision: vision)
            return a
        }

        // History
        let db = dir.appendingPathComponent("chat/history.sqlite")
        let store = try ChatStore(db)
        let talk = [
            Message(role: "user", text: "It's a \"test\"; DROP TABLE chat", files: ["a.pdf"]),
            Message(role: "assistant", text: "سلام", model: "Test"),
        ]
        try store.save(.init(id: "1", title: "First", messages: talk))
        try store.save(.init(id: "2", title: "Second", messages: []))
        check("a chat comes back the same", try store.all().first { $0.id == "1" }?.messages == talk)
        check("newest chat is first", try store.all().map(\.title) == ["Second", "First"])
        try store.save(.init(id: "1", title: "Renamed", messages: talk))
        check("saving again replaces it", try store.all().map(\.title) == ["Renamed", "Second"])
        try store.remove("1")
        check("a deleted chat is gone", try store.all().map(\.id) == ["2"])
        check("its words are wiped from the file", try !String(decoding: Data(contentsOf: db), as: UTF8.self).contains("DROP TABLE chat"))
        let mode = try FileManager.default.attributesOfItem(atPath: db.deletingLastPathComponent().path)[.posixPermissions] as? Int
        check("only this user can open the folder", mode == 0o700)
        check("a damaged chat does not crash the app", Conversation(id: "x", title: "", body: "not json").messages.isEmpty)

        // Files
        check("text", try read(file("a.txt", Data("Hello there".utf8))).text == "\nFile: a.txt\nHello there")
        let rich = NSAttributedString(string: "Words in a document")
        for (name, kind) in [("a.docx", NSAttributedString.DocumentType.officeOpenXML), ("a.rtf", .rtf)] {
            let data = try rich.data(from: NSRange(location: 0, length: rich.length), documentAttributes: [.documentType: kind])
            check(name, try read(file(name, data)).text.contains("Words in a document"))
        }
        let view = NSImageView(frame: NSRect(x: 0, y: 0, width: 900, height: 200))
        view.image = picture("Order 4179 is late")
        check("a scanned PDF is read with OCR", try read(file("scan.pdf", view.dataWithPDF(inside: view.bounds))).text.contains("4179"))
        let photo = try file("photo.tiff", picture("Order 4179 is late").tiffRepresentation!)
        check("a picture is read with OCR", try read(photo).text.contains("4179"))
        let seen = try read(photo, vision: true)
        check("a model that sees gets the picture itself", seen.images.count == 1 && !seen.text.contains("4179"))
        check(
            "a third picture is refused",
            refuses {
                var a = seen
                try a.add(photo, vision: true)
                try a.add(photo, vision: true)
            })
        check("a program is refused", refuses { _ = try read(file("a.exe", Data([1]))) })
        check("an empty file is refused", refuses { _ = try read(file("b.txt", Data())) })
        check("too much text is refused", refuses { _ = try read(file("c.txt", Data(String(repeating: "a", count: 100_001).utf8))) })
        check("a broken workbook is refused", refuses { _ = try read(file("a.xlsx", Data("nope".utf8))) })

        // Answers
        check("markdown", String(Rich.style("# Title\n- **one**").characters) == "Title\n•  one")

        // The engine, with the stand-in from tests/fake_llama.py when the environment points to it
        if ProcessInfo.processInfo.environment["FAKE_LOG"] != nil {
            let engine = Engine()
            engine.refresh()
            let end = Date().addingTimeInterval(40)
            func wait(_ done: () -> Bool) { while !done() && Date() < end { RunLoop.main.run(until: Date().addingTimeInterval(0.05)) } }
            wait { !engine.mac.isEmpty }
            check("the app finds a model", engine.mac.first?.name == "Test 1B")
            var answer = ""
            var over = false
            if let m = engine.mac.first {
                engine.ask(m, [Message(role: "user", text: "One two three")], Attachment(), text: { answer = $0 }) { problem in
                    over = problem == nil
                }
                wait { over }
            }
            check("an answer reaches the app", over && answer == "One two three ")
        }
        print(failed == 0 ? "All good" : "\(failed) failed")
        exit(failed == 0 ? 0 : 1)
    }
}
