import SwiftUI

@main struct LocalChat: App {
    init() {
        umask(0o077)  // files made by the app are readable by this user only
        signal(SIGPIPE, SIG_IGN)  // stopping an answer early must not take the app down with it
    }
    var body: some Scene {
        Window("Local Chat AI", id: "chat") { ChatView() }.defaultSize(width: 1000, height: 700)
        Settings { SettingsView() }
    }
}
