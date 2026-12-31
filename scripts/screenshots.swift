// Takes pictures of the real window with the made-up chats from benchmark.py, for the pictures in the docs.
// Usage: screenshots OUT_FOLDER
import SwiftUI

/// Only ever this program's own window. The call is hidden from newer SDKs, so it is looked up by name.
func capture(_ window: NSWindow) -> CGImage? {
    typealias Call = @convention(c) (CGRect, UInt32, UInt32, UInt32) -> Unmanaged<CGImage>?
    guard let f = dlsym(UnsafeMutableRawPointer(bitPattern: -2), "CGWindowListCreateImage") else { return nil }
    return unsafeBitCast(f, to: Call.self)(.null, 1 << 3, UInt32(window.windowNumber), 1 << 0)?.takeRetainedValue()  // this window, no shadow
}

@main struct Screenshots {
    static func main() {
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        app.applicationIconImage = NSImage(contentsOfFile: "build/AppIcon.icns")
        for (title, name) in [("Explain what a load balancer does, like I'm new to it. ", "chat"), ("Where is the spare key?", "file")] {
            let host = NSHostingController(rootView: ChatView(opening: title))
            let window = NSWindow(contentViewController: host)
            window.appearance = NSAppearance(named: .aqua)
            window.setContentSize(NSSize(width: 1000, height: 640))
            window.center()
            window.makeKeyAndOrderFront(nil)
            RunLoop.main.run(until: Date().addingTimeInterval(4))
            guard let image = capture(window) else { exit(1) }
            let url = URL(fileURLWithPath: CommandLine.arguments[1]).appendingPathComponent(name + ".png")
            try! NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])!.write(to: url)
            window.close()
        }
    }
}
