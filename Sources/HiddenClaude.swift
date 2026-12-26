import Foundation

/// A Claude Code session nobody sees, used only for its /voice. It has no tools, loads none
/// of your hooks or plugins, and the add-on in mod/ stops every prompt before it is sent.
final class HiddenClaude {
    var onEnd: (() -> Void)?
    var onScreen: (() -> Void)?
    private var process: Process?
    private var master: FileHandle?
    private var screen = ""             // recent output, without spaces: redraws split words up

    var isRunning: Bool { process?.isRunning ?? false }
    func shows(_ text: String) -> Bool { screen.contains(text) }
    func clearScreen() { screen = "" }
    /// True when it was there; the next call tells whether it was shown again.
    func takeOff(_ text: String) -> Bool {
        guard shows(text) else { return false }
        screen = screen.replacingOccurrences(of: text, with: "")
        return true
    }
    var asksForTrust: Bool { shows("Yes,Itrustthisfolder") }
    private var answering = false

    /// Moves to "Yes" and presses Return only once Claude shows it as chosen: which answer comes first has changed before.
    func trustFolder() {
        guard !answering else { return }
        answering = true
        chooseYes(tries: 4)
    }

    private func chooseYes(tries: Int) {
        guard isRunning else { answering = false; return }
        let yes = screen.range(of: "❯Yes,Itrustthisfolder", options: .backwards)
        let no = screen.range(of: "❯No,exit", options: .backwards)
        if let yes, no.map({ $0.lowerBound < yes.lowerBound }) ?? true {
            Log.write("folder trusted, as you agreed")
            clearScreen(); type("\r")            // answered: never again in this session
            return
        }
        guard tries > 0 else { Log.write("could not choose Yes"); answering = false; stop(); return }
        type("\u{1B}[B")
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { [weak self] in self?.chooseYes(tries: tries - 1) }
    }

    /// What /voice itself says went wrong, in words.
    var problem: Trouble? {
        let known: [(String, Trouble)] = [("Microphoneaccessisdenied", .needsYou("Allow the microphone for Claude Dictate in Privacy & Security.")),
                     ("Noaudiodetected", .nothingSaid),
                     ("Nospeechdetected", .nothingSaid),
                     ("Voiceconnectionfailed", .hiccup("Couldn't reach Claude's speech service.")),
                     ("needsaClaude", .needsYou("Sign in to Claude Code with your claude.ai account.")),
                     ("Voicemode", .hiccup("Claude's /voice isn't available right now."))]
        return known.first { shows($0.0) }?.1
    }

    /// Claude Code writes its own type files into an add-on's folder. Inside the app that would break
    /// the app's signature, so it gets a fresh copy outside.
    private static func addOn() -> String {
        let inside = Bundle.main.resourcePath! + "/mod", copy = Server.dir + "/mod"
        do {
            if FileManager.default.fileExists(atPath: copy) { try FileManager.default.removeItem(atPath: copy) }
            try FileManager.default.copyItem(atPath: inside, toPath: copy)
            return copy
        } catch { Log.write("add-on not copied: \(error.localizedDescription)"); return inside }
    }

    func start() {
        guard !isRunning else { return }
        guard let claude = ClaudeFinder.path() else { Log.write("Claude Code not found"); Setup.claudeMissing(); return }
        var m: Int32 = -1, s: Int32 = -1
        var size = winsize(ws_row: 40, ws_col: 120, ws_xpixel: 0, ws_ypixel: 0)
        guard openpty(&m, &s, nil, nil, &size) == 0 else { Log.write("no terminal available"); return }
        _ = fcntl(m, F_SETFD, FD_CLOEXEC)
        let home = NSHomeDirectory()
        let p = Process()
        p.executableURL = URL(fileURLWithPath: claude)
        p.arguments = ["--plugin-dir", Self.addOn(),
                       "--setting-sources", "project", "--strict-mcp-config", "--tools", "", "--model", "haiku",
                       "--settings", #"{"voice":{"enabled":true,"mode":"tap"},"promptSuggestionEnabled":false}"#]
        p.currentDirectoryURL = URL(fileURLWithPath: Server.dir + "/session")
        p.environment = ["HOME": home, "USER": NSUserName(), "LOGNAME": NSUserName(), "TMPDIR": NSTemporaryDirectory(),
                         "TERM": "xterm-256color", "LANG": "en_US.UTF-8", "PATH": ClaudeFinder.searchPath(for: claude)]
        let end = FileHandle(fileDescriptor: s, closeOnDealloc: true)
        p.standardInput = end; p.standardOutput = end; p.standardError = end
        p.terminationHandler = { [weak self] p in
            DispatchQueue.main.async {
                Log.write("session ended (\(p.terminationStatus))")
                guard let self, self.process === p else { return }
                self.close(); self.onEnd?()
            }
        }
        let h = FileHandle(fileDescriptor: m, closeOnDealloc: true)
        h.readabilityHandler = { [weak self] h in
            var buf = [UInt8](repeating: 0, count: 65536)
            let n = read(h.fileDescriptor, &buf, buf.count)
            guard n > 0 else { h.readabilityHandler = nil; return }
            let text = HiddenClaude.plain(String(decoding: buf[0..<n], as: UTF8.self))
            DispatchQueue.main.async {
                guard let self, self.master === h else { return }
                self.screen = String((self.screen + text).suffix(6000))
                self.onScreen?()
            }
        }
        screen = ""; answering = false; master = h; process = p
        do { try p.run() } catch { Log.write("claude didn't run: \(error.localizedDescription)"); close(); onEnd?() }
    }

    func type(_ keys: String) {
        guard let m = master else { return }
        let bytes = Array(keys.utf8)
        _ = write(m.fileDescriptor, bytes, bytes.count)
    }

    func stop() { process?.terminate() }

    private func close() { master?.readabilityHandler = nil; master = nil; process = nil }

    private static let codes = try! NSRegularExpression(
        pattern: "\u{1B}\\][^\u{07}\u{1B}]*(\u{07}|\u{1B}\\\\)|\u{1B}\\[[0-9;?<>=]*[A-Za-z]|\u{1B}[()][A-Z0-9]|\u{1B}.|\\s")
    private static func plain(_ s: String) -> String {
        codes.stringByReplacingMatches(in: s, range: NSRange(s.startIndex..., in: s), withTemplate: "")
    }
}
