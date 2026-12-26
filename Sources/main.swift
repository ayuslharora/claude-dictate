import AppKit

/// ClaudeDictate has no window, Dock icon or menu bar icon. The "Dictate" Quick Action sends
/// it "toggle": the first starts Claude Code's /voice in a hidden session, the next stops it
/// and types what it heard into the app in front. Holding fn does the same.
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let server = Server()
    private let dictation = Dictation()
    private let fnKey = FnKey()
    private let againKey = AgainKey()

    func applicationDidFinishLaunching(_ note: Notification) {
        server.onMessage = { [weak self] m in
            switch m["type"] as? String {
            case "toggle": self?.dictation.toggle()
            case "cancel": self?.dictation.cancel()
            case "ready": self?.dictation.sessionReady(); DispatchQueue.main.async { Setup.offerLogin() }
            case "live": self?.dictation.hearing(m["text"] as? String ?? "")
            case "text": self?.dictation.heard(m["text"] as? String ?? "")
            case "cleared": self?.dictation.boxCleared()
            case "wave": self?.dictation.preview()
            case "quit": NSApp.terminate(nil)
            default: break
            }
        }
        guard server.start() else { Log.write("could not open the socket"); NSApp.terminate(nil); return }
        LiveTyper.requestAccess()
        dictation.warmUp()
        fnKey.onDown = { [weak self] in self?.dictation.startEarly() }
        fnKey.onNothing = { [weak self] in self?.dictation.dropEarly() }
        fnKey.onHold = { [weak self] in self?.dictation.hold() }
        fnKey.onDoubleTap = { [weak self] in self?.dictation.keepListening() }
        fnKey.onPress = { [weak self] in self?.dictation.stopListening() ?? false }
        fnKey.onRelease = { [weak self] in self?.dictation.letGo() }
        fnKey.onOtherKey = { [weak self] in self?.dictation.letGo(andDrop: true) }
        fnKey.start()
        againKey.onPress = { [weak self] in self?.dictation.typeAgain() }
        againKey.start()
        if CommandLine.arguments.contains("--toggle") { dictation.toggle() }
    }

    func applicationWillTerminate(_ note: Notification) {
        dictation.shutDown()
        server.stop()
    }
}

signal(SIGPIPE, SIG_IGN)
// A second copy would take over the first one's socket.
let others = NSRunningApplication.runningApplications(withBundleIdentifier: Bundle.main.bundleIdentifier ?? "")
if others.contains(where: { $0.processIdentifier != getpid() }) { exit(0) }

let app = NSApplication.shared
app.setActivationPolicy(.accessory)
let delegate = AppDelegate()
app.delegate = delegate
app.run()
