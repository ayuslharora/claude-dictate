import AppKit

enum Sound: String {
    case start = "Tink", stop = "Pop", problem = "Basso"
    func play() { NSSound(named: rawValue)?.play() }
}

/// What can go wrong, by how much you need to know. All of it goes in the log.
enum Trouble {
    case nothingSaid            // no sound, no notification
    case hiccup(String)         // a sound: trying again is enough
    case needsYou(String)       // a notification: it won't work until you do this
}

/// A macOS notification, only for what you have to fix.
enum Notice {
    static func show(_ text: String) {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
        p.arguments = ["-e", "on run a", "-e", "display notification (item 1 of a) with title \"Dictate\"", "-e", "end run", text]
        try? p.run()
    }
}

/// What happened and when, never what you said: ~/.claude-dictate/log.txt, started afresh at each launch.
enum Log {
    private static let file: FileHandle? = {
        let path = Server.dir + "/log.txt"
        FileManager.default.createFile(atPath: path, contents: nil, attributes: [.posixPermissions: 0o600])
        return FileHandle(forWritingAtPath: path)
    }()
    static func write(_ s: String) { file?.write(Data("\(Date().formatted(date: .omitted, time: .standard)) \(s)\n".utf8)) }
}
