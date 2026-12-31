import SwiftUI

struct Model: Codable, Identifiable, Hashable {
    var id: String, name: String, size: Int64, vision: Bool, where_: String
    enum CodingKeys: String, CodingKey {
        case id, name, size, vision
        case where_ = "where"
    }
    var onMac: Bool { where_ == "mac" }
    var detail: String { ByteCountFormatter.string(fromByteCount: size, countStyle: .file) }
}
struct Message: Codable, Identifiable, Equatable {
    var id = UUID().uuidString
    var role: String
    var text: String
    var model: String?
    var files: [String]?
    var failed: Bool?
    var mine: Bool { role == "user" }
}
extension Conversation {
    init(id: String, title: String, messages: [Message]) {
        self.init(id: id, title: title, body: String(decoding: (try? JSONEncoder().encode(messages)) ?? Data(), as: UTF8.self))
    }
    var messages: [Message] { (try? JSONDecoder().decode([Message].self, from: Data(body.utf8))) ?? [] }
}
/// Where the app keeps its things. LOCALCHAT_DATA moves it, for tests and pictures.
enum Place {
    static let data =
        ProcessInfo.processInfo.environment["LOCALCHAT_DATA"].map { URL(fileURLWithPath: $0) }
        ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support/LocalChatAI")
}
final class Engine: ObservableObject {
    @Published var mac = [Model]()
    @Published var pc = [Model]()
    @Published var pcState = ""
    @Published var busy = false
    private var proc: Process?
    private var stopped = false
    var all: [Model] { mac + pc }
    /// The PC, as typed in Settings. Empty means the app only uses this Mac.
    static var address: String { UserDefaults.standard.string(forKey: "pcAddress") ?? "" }
    private static func python(_ args: [String]) -> Process {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/python3")
        p.arguments = ["-I", "-B", Bundle.main.url(forResource: "engine", withExtension: "py")!.path] + args
        p.environment = ProcessInfo.processInfo.environment.merging(["LOCALCHAT_PC": address, "LOCALCHAT_DATA": Place.data.path]) { $1 }
        return p
    }
    func refresh() {
        pcState = Self.address.isEmpty ? "" : "Looking for your PC…"
        if Self.address.isEmpty { pc = [] }
        for place in Self.address.isEmpty ? ["mac"] : ["mac", "pc"] {
            DispatchQueue.global().async {
                let p = Self.python(["list", place])
                let out = Pipe()
                p.standardOutput = out
                p.standardError = FileHandle.nullDevice
                var found: [Model]?
                if (try? p.run()) != nil {
                    found = try? JSONDecoder().decode([Model].self, from: out.fileHandleForReading.readDataToEndOfFile())
                    p.waitUntilExit()
                }
                DispatchQueue.main.async {
                    if place == "mac" {
                        self.mac = found ?? []
                    } else if !Self.address.isEmpty {  // it may have been removed while we asked
                        self.pc = found ?? []
                        self.pcState = found == nil ? "Your PC is offline" : (found!.isEmpty ? "No models on your PC" : "")
                    }
                }
            }
        }
    }
    func cancel() {
        stopped = true
        if let p = proc, p.isRunning { p.terminate() }
    }
    /// `text` gets the whole answer so far. `done` gets an error to show, or nil.
    func ask(_ model: Model, _ messages: [Message], _ file: Attachment, text: @escaping (String) -> Void, done: @escaping (String?) -> Void)
    {
        guard !busy else { return }
        let p = Self.python([])
        let input = Pipe()
        let out = Pipe()
        let err = Pipe()
        p.standardInput = input
        p.standardOutput = out
        p.standardError = err
        let past = messages.filter { !$0.text.isEmpty && $0.failed != true }.map { ["role": $0.role, "content": $0.text] }
        do {
            let data = try JSONSerialization.data(withJSONObject: [
                "model": model.id, "messages": past, "attachment": file.text, "images": file.images,
            ])
            try p.run()
            busy = true
            stopped = false
            proc = p
            DispatchQueue.global(qos: .userInitiated).async {
                try? input.fileHandleForWriting.write(contentsOf: data)
                try? input.fileHandleForWriting.close()
                var got = Data()
                while true {
                    let piece = out.fileHandleForReading.availableData
                    if piece.isEmpty { break }
                    got.append(piece)
                    let now = String(decoding: got, as: UTF8.self)
                    DispatchQueue.main.async { text(now) }
                }
                let problem = String(decoding: err.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
                p.waitUntilExit()
                DispatchQueue.main.async {
                    self.busy = false
                    self.proc = nil
                    done(self.stopped || p.terminationStatus == 0 ? nil : (problem.isEmpty ? "The model stopped early." : problem))
                }
            }
        } catch { done(error.localizedDescription) }
    }
}
