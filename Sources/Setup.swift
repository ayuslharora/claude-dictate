import AppKit
import ServiceManagement

/// The questions asked once, in windows, so that nobody needs Terminal to get started.
enum Setup {
    private static let agent = NSHomeDirectory() + "/Library/LaunchAgents/dev.local.ClaudeDictate.plist"

    private static func ask(_ title: String, _ text: String, _ yes: String, _ no: String?) -> Bool {
        let a = NSAlert()
        a.messageText = title; a.informativeText = text
        a.addButton(withTitle: yes)
        if let no { a.addButton(withTitle: no) }
        NSApp.activate(ignoringOtherApps: true)
        return a.runModal() == .alertFirstButtonReturn
    }

    /// Once, and not for those who chose with `make login` already.
    static func offerLogin() {
        let key = "askedAboutLogin"
        guard !UserDefaults.standard.bool(forKey: key), !FileManager.default.fileExists(atPath: agent) else { return }
        UserDefaults.standard.set(true, forKey: key)
        guard ask("Open Claude Dictate when you log in?",
                  "It has no window: hold fn and talk. Set System Settings > Keyboard > \"Press 🌐 key to\" to \"Do Nothing\" so that fn is free.\n\nYou can change this later in System Settings > General > Login Items.",
                  "Open at Login", "Not Now") else { return }
        do { try SMAppService.mainApp.register() } catch { Log.write("login item: \(error.localizedDescription)") }
    }

    private static var trustAnswer: Bool?
    /// Claude Code asks this about every new folder. This one is ClaudeDictate's own, and empty.
    static func mayTrustFolder() -> Bool {
        if let t = trustAnswer { return t }
        let yes = ask("Let Claude Code use Claude Dictate's folder?",
                      "Claude Dictate runs Claude Code out of sight to use its /voice. Claude Code asks whether you trust the folder it runs in:\n\n~/.claude-dictate/session\n\nClaude Dictate made this folder for itself and keeps it empty. If you agree, it answers \"Yes, I trust this folder\" for you.",
                      "Trust Folder", "Cancel")
        trustAnswer = yes
        return yes
    }

    private static var toldAboutClaude = false
    static func claudeMissing() {
        guard !toldAboutClaude else { return }
        toldAboutClaude = true
        if ask("Claude Code isn't installed", "Claude Dictate uses Claude Code's /voice. Install Claude Code, sign in with your claude.ai account, then open Claude Dictate again.", "Get Claude Code", "Quit") {
            NSWorkspace.shared.open(URL(string: "https://claude.com/claude-code")!)
        }
        NSApp.terminate(nil)
    }
}
