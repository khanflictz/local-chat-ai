import AppKit
import SwiftUI

struct ChatView: View {
    @StateObject var engine = Engine()
    @State var db: ChatStore?
    @State var items = [Conversation]()
    @State var selected = UUID().uuidString
    @State var messages = [Message]()
    @State var search = ""
    @State var draft = ""
    @State var issue = ""
    @State var title = ""
    @State var chosen = [URL]()
    @State var target: Conversation?
    @State var renaming = false
    @State var deleting = false
    @State var loading = false
    @FocusState var typing: Bool
    @AppStorage("pcAddress") var pcAddress = ""
    /// Title of a chat to open at the start. Only the picture script uses it.
    var opening: String?
    @AppStorage("chatModel") var modelID = ""
    var locked: Bool { engine.busy || loading }
    var model: Model? { engine.all.first { $0.id == modelID } }
    var canSend: Bool { !locked && model != nil && !(draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && chosen.isEmpty) }
    var groups: [(String, [Conversation])] {
        let hits = items.filter {
            search.isEmpty || $0.title.localizedCaseInsensitiveContains(search)
                || $0.messages.contains { $0.text.localizedCaseInsensitiveContains(search) }
        }
        let cal = Calendar.current
        let week = Date().addingTimeInterval(-7 * 86400)
        return [
            ("Today", hits.filter { cal.isDateInToday($0.stamp) }),
            ("This week", hits.filter { !cal.isDateInToday($0.stamp) && $0.stamp > week }), ("Earlier", hits.filter { $0.stamp <= week }),
        ].filter { !$0.1.isEmpty }
    }
    func load() {
        do {
            let store = try ChatStore(Place.data.appendingPathComponent("history.sqlite"))
            db = store
            items = try store.all()
        } catch { issue = error.localizedDescription }
        engine.refresh()
        typing = true
        if let c = items.first(where: { $0.title == opening }) { open(c) }
    }
    func open(_ c: Conversation?) {
        guard !locked else { return }
        selected = c?.id ?? UUID().uuidString
        messages = c?.messages ?? []
        title = c?.title ?? ""
        chosen = []
        issue = ""
        typing = true
    }
    func save() {
        do {
            guard let store = db else { throw ChatError("Chat history is unavailable.") }
            try store.save(.init(id: selected, title: title, messages: messages))
            items = try store.all()
        } catch { issue = error.localizedDescription }
    }
    func attach() {
        let p = NSOpenPanel()
        p.allowsMultipleSelection = true
        p.canChooseDirectories = false
        if p.runModal() == .OK { add(p.urls) }
    }
    func add(_ urls: [URL]) { for u in urls where !chosen.contains(u) { chosen.append(u) } }
    func send() {
        guard canSend, let model else { return }
        let q = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        let files = chosen
        loading = true
        issue = ""
        DispatchQueue.global(qos: .userInitiated).async {
            do {
                var payload = Attachment()
                for url in files { try payload.add(url, vision: model.vision) }
                DispatchQueue.main.async {
                    loading = false
                    if title.isEmpty { title = String((q.isEmpty ? files[0].lastPathComponent : q).prefix(55)) }
                    messages.append(
                        .init(
                            role: "user", text: q.isEmpty ? "Describe the attachment." : q,
                            files: files.isEmpty ? nil : files.map(\.lastPathComponent)))
                    draft = ""
                    chosen = []
                    save()
                    let past = messages
                    messages.append(.init(role: "assistant", text: "", model: model.name))
                    let at = messages.count - 1
                    engine.ask(model, past, payload, text: { messages[at].text = $0 }) { problem in
                        if let problem {
                            if messages[at].text.isEmpty {
                                messages[at].text = problem
                                messages[at].failed = true
                            } else {
                                issue = problem
                            }
                        } else if messages[at].text.isEmpty {
                            messages[at].text = "Stopped."
                            messages[at].failed = true
                        }
                        save()
                        typing = true
                    }
                }
            } catch {
                DispatchQueue.main.async {
                    loading = false
                    issue = error.localizedDescription
                }
            }
        }
    }
    func chooseDefault() {
        if model == nil && !modelID.hasPrefix("pc:"), let m = engine.mac.first { modelID = m.id }
    }

    var sidebar: some View {
        VStack(spacing: 0) {
            HStack(spacing: 7) {
                Image(systemName: "magnifyingglass").foregroundStyle(Color.soft).font(.system(size: 12))
                TextField("Search chats", text: $search).textFieldStyle(.plain)
            }.padding(.horizontal, 10).padding(.vertical, 7).background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 8))
                .padding(.horizontal, 12).padding(.bottom, 8)
            List {
                ForEach(groups, id: \.0) { name, chats in
                    Section(name) {
                        ForEach(chats) { c in
                            Button {
                                open(c)
                            } label: {
                                Text(c.title.isEmpty ? "Untitled" : c.title).lineLimit(1).font(.system(size: 13)).frame(
                                    maxWidth: .infinity, alignment: .leading
                                )
                                .padding(.horizontal, 9).padding(.vertical, 7).background(
                                    c.id == selected ? Color.brand.opacity(0.17) : .clear, in: RoundedRectangle(cornerRadius: 7)
                                ).contentShape(Rectangle())
                            }.buttonStyle(.plain).listRowInsets(EdgeInsets(top: 1, leading: 0, bottom: 1, trailing: 0))
                                .accessibilityAddTraits(c.id == selected ? .isSelected : [])
                                .contextMenu {
                                    Button("Rename…") {
                                        target = c
                                        renameText = c.title
                                        renaming = true
                                    }
                                    Button("Delete…", role: .destructive) {
                                        target = c
                                        deleting = true
                                    }
                                }
                        }
                    }
                }
            }.listStyle(.sidebar).scrollContentBackground(.hidden)
                .overlay {
                    if groups.isEmpty {
                        Text(search.isEmpty ? "Your chats show up here." : "No chats match.").font(.system(size: 12.5)).foregroundStyle(
                            Color.soft)
                    }
                }
        }.disabled(locked)
    }
    @State var renameText = ""
    var empty: some View {
        VStack(spacing: 14) {
            Mark(size: 84)
            Text("What's on your mind?").font(.system(size: 25, weight: .semibold))
            Text("Ask anything, or drop in a picture, PDF, Word or Excel file.").font(.system(size: 14)).foregroundStyle(Color.soft)
                .multilineTextAlignment(.center)
        }.padding(.horizontal, 24).frame(maxWidth: .infinity, maxHeight: .infinity).padding(.bottom, 30)
    }
    var thread: some View {
        ScrollViewReader { reader in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 26) {
                    ForEach(messages) { m in Bubble(m: m, waiting: engine.busy && m.id == messages.last?.id && m.text.isEmpty) }
                    Color.clear.frame(height: 1).id("end")
                }.frame(maxWidth: 740).padding(.horizontal, 28).padding(.vertical, 24).frame(maxWidth: .infinity)
            }
            .onChange(of: messages) { _, _ in reader.scrollTo("end", anchor: .bottom) }
            .onAppear { reader.scrollTo("end", anchor: .bottom) }
        }
    }
    func row(_ m: Model) -> some View {
        Button {
            modelID = m.id
        } label: {
            Text((m.id == modelID ? "✓ " : "") + m.name + "  ·  " + m.detail)
            if m.vision { Image(systemName: "eye") }
        }
    }
    var picker: some View {
        Menu {
            Section("On this Mac") {
                ForEach(engine.mac) { row($0) }
                if engine.mac.isEmpty { Text("No models yet. See the README.") }
            }
            Section("On your PC") {
                ForEach(engine.pc) { row($0) }
                if !engine.pcState.isEmpty { Text(engine.pcState) }
                if pcAddress.isEmpty { SettingsLink { Text("Use a PC…") } }
            }
            Divider()
            Button("Check for models again") { engine.refresh() }
        } label: {
            HStack(spacing: 6) {
                Image(systemName: modelID.hasPrefix("pc:") ? "desktopcomputer" : "laptopcomputer")
                Text(model?.name ?? (modelID.hasPrefix("pc:") ? String(modelID.dropFirst(3)) + " (offline)" : "Choose a model"))
                Image(systemName: "chevron.down").font(.system(size: 9, weight: .semibold))
            }.font(.system(size: 12.5, weight: .medium)).foregroundStyle(Color.soft)
        }.menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden).fixedSize().disabled(locked).accessibilityLabel("Model")
    }
    func tool(_ icon: String, _ name: String, _ on: Bool = false, _ act: @escaping () -> Void) -> some View {
        Button(action: act) {
            Image(systemName: icon).font(.system(size: 15)).foregroundStyle(on ? Color.alert : Color.soft).frame(width: 30, height: 30)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain).help(name).accessibilityLabel(name)
    }
    /// macOS keeps the old line width while a field is being edited, so text ran off the edge after a resize.
    func rewrap() {
        guard typing, !draft.isEmpty,
            let editor = NSApp.keyWindow?.firstResponder as? NSTextView
                ?? NSApp.windows.compactMap({ $0.firstResponder as? NSTextView }).first
        else { return }
        let caret = editor.selectedRange()
        typing = false
        DispatchQueue.main.async {
            typing = true
            DispatchQueue.main.async { (NSApp.windows.compactMap { $0.firstResponder as? NSTextView }.first)?.setSelectedRange(caret) }
        }
    }
    var composer: some View {
        VStack(alignment: .leading, spacing: 8) {
            if !issue.isEmpty {
                HStack(alignment: .top) {
                    Label(issue, systemImage: "exclamationmark.triangle").textSelection(.enabled)
                    Spacer()
                    Button {
                        issue = ""
                    } label: {
                        Image(systemName: "xmark")
                    }.buttonStyle(.plain).accessibilityLabel("Dismiss")
                }.font(.system(size: 12.5)).foregroundStyle(Color.alert).padding(.horizontal, 6)
            }
            VStack(alignment: .leading, spacing: 9) {
                if !chosen.isEmpty {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack {
                            ForEach(chosen, id: \.self) { url in
                                Button {
                                    chosen.removeAll { $0 == url }
                                } label: {
                                    HStack(spacing: 6) {
                                        Image(systemName: "paperclip")
                                        Text(url.lastPathComponent).lineLimit(1)
                                        Image(systemName: "xmark").font(.system(size: 9, weight: .bold))
                                    }
                                    .font(.system(size: 12.5)).padding(.horizontal, 10).padding(.vertical, 6).background(
                                        Color.bubble, in: Capsule())
                                }.buttonStyle(.plain).help("Remove")
                            }
                        }
                    }
                }
                TextField("Message", text: $draft, axis: .vertical).textFieldStyle(.plain).font(.system(size: 14.5)).lineLimit(1...9)
                    .focused($typing)
                    .onGeometryChange(for: CGFloat.self) {
                        $0.size.width
                    } action: { _ in
                        rewrap()
                    }
                    .padding(.horizontal, 5).padding(.top, 3)
                    .onKeyPress(keys: [.return]) { k in
                        if k.modifiers.contains(.shift) {
                            NSApp.sendAction(#selector(NSResponder.insertNewlineIgnoringFieldEditor(_:)), to: nil, from: nil)
                        } else {
                            send()
                        }
                        return .handled
                    }
                HStack(spacing: 3) {
                    tool("paperclip", "Attach files") { attach() }.disabled(locked)
                    if loading { Text("Reading the file…").font(.system(size: 12.5)).foregroundStyle(Color.soft) }
                    Spacer()
                    picker.padding(.trailing, 9)
                    Button {
                        engine.busy ? engine.cancel() : send()
                    } label: {
                        Image(systemName: engine.busy ? "stop.fill" : "arrow.up").font(.system(size: engine.busy ? 11 : 14, weight: .bold))
                            .foregroundStyle(Color.onBrand).frame(width: 30, height: 30)
                            .background(Color.brand.opacity(engine.busy || canSend ? 1 : 0.35), in: Circle())
                    }.buttonStyle(.plain).disabled(!engine.busy && !canSend).help(engine.busy ? "Stop" : "Send").accessibilityLabel(
                        engine.busy ? "Stop" : "Send")
                }
            }.padding(11).background(Color.card, in: RoundedRectangle(cornerRadius: 18)).overlay(
                RoundedRectangle(cornerRadius: 18).stroke(Color.line))
            Text(
                modelID.hasPrefix("pc:") ? "Messages and files go to your PC at \(pcAddress)." : "Stays on this Mac. Answers can be wrong."
            ).font(.system(size: 11.5)).foregroundStyle(Color.soft).frame(maxWidth: .infinity)
        }.frame(maxWidth: 740).padding(.horizontal, 28).padding(.bottom, 12).frame(maxWidth: .infinity)
    }
    var body: some View {
        NavigationSplitView {
            sidebar.navigationSplitViewColumnWidth(min: 200, ideal: 236, max: 330)
        } detail: {
            VStack(spacing: 0) {
                if messages.isEmpty { empty } else { thread.id(selected) }
                composer
            }.background(Color.page)
                .dropDestination(for: URL.self) { urls, _ in
                    add(urls.filter(\.isFileURL))
                    return true
                }
                .navigationTitle(title.isEmpty ? "New chat" : title)
                .toolbar {
                    ToolbarItem(placement: .primaryAction) {
                        Button {
                            open(nil)
                        } label: {
                            Label("New chat", systemImage: "square.and.pencil")
                        }.keyboardShortcut("n").disabled(locked).help("New chat")
                    }
                }
        }
        .tint(.brand).frame(minWidth: 680, minHeight: 460)
        .task { if db == nil { load() } }
        .onChange(of: engine.mac) { _, _ in chooseDefault() }
        .onDisappear { engine.cancel() }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.willTerminateNotification)) { _ in engine.cancel() }
        .onChange(of: pcAddress) { _, _ in engine.refresh() }
        .alert("Rename chat", isPresented: $renaming) {
            TextField("Name", text: $renameText)
            Button("Save") {
                guard let c = target, !renameText.isEmpty else { return }
                if c.id == selected {
                    title = renameText
                    save()
                } else {
                    do {
                        try db?.save(.init(id: c.id, title: renameText, body: c.body))
                        items = try db?.all() ?? []
                    } catch { issue = error.localizedDescription }
                }
            }
            Button("Cancel", role: .cancel) {}
        }
        .alert("Delete “\(target?.title ?? "")”?", isPresented: $deleting) {
            Button("Delete", role: .destructive) {
                guard let c = target else { return }
                do {
                    try db?.remove(c.id)
                    items = try db?.all() ?? []
                    if c.id == selected { open(nil) }
                } catch { issue = error.localizedDescription }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This can't be undone.")
        }
    }
}

struct SettingsView: View {
    @AppStorage("pcAddress") private var saved = ""
    @State private var typed = ""
    var body: some View {
        Form {
            TextField("Address of your PC", text: $typed, prompt: Text("my-pc:11434")).onSubmit(keep)
            Text(
                "Leave this empty to use only this Mac. With an address, you can also pick models from Ollama on that PC. Messages are sent as plain HTTP, so use a private network such as Tailscale."
            )
            .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            Button("Save", action: keep).disabled(typed == saved)
        }.padding(20).frame(width: 440).onAppear { typed = saved }
    }
    private func keep() {
        typed = typed.trimmingCharacters(in: .whitespaces)
        saved = typed
    }
}
