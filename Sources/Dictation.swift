import AppKit
import AVFoundation

/// One recording at a time, from the first tap to the pasted text.
final class Dictation {
    private enum State { case idle, waitingForClaude, listening, finishing, writing }
    private var state = State.idle { didSet {
        guard state != oldValue else { return }
        Log.write("\(state)")
        returnKey.take(state == .listening || state == .finishing || state == .writing)
        if state == .idle { returnWanted = false }
    } }
    private let returnKey = ReturnKey()
    private var returnWanted = false    // you pressed Return before the text was complete
    private let session = HiddenClaude()
    private var sessionIsReady = false
    private let typer = LiveTyper()
    private var recording = 0           // tells a late timer that its recording is over

    init() {
        session.onEnd = { [weak self] in self?.sessionEnded() }
        session.onScreen = { [weak self] in self?.screenChanged() }
        returnKey.onPress = { [weak self] in self?.returnPressed() }
    }

    func warmUp() { if !session.isRunning { sessionIsReady = false; session.start() } }
    func shutDown() { session.stop() }

    func toggle() {
        switch state {
        case .idle: begin()
        case .listening: finish()
        case .waitingForClaude: cancel()
        case .finishing, .writing: NSSound.beep()
        }
    }

    /// Return ends a recording. Pressed after that, it is passed on once the text is complete.
    func returnPressed() {
        if state == .listening { if startedSound == recording { finish() } }
        else if state != .idle { returnWanted = true }
    }

    // MARK: The fn key

    private var held = false            // this recording lasts as long as fn is down

    func hold() {
        guard state == .idle else { NSSound.beep(); return }
        held = true
        begin()
    }

    /// fn tapped twice: listens until fn, Return or the button is pressed.
    func keepListening() {
        guard state == .idle else { NSSound.beep(); return }
        held = false
        begin()
    }

    /// fn pressed while listening without holding it. True when there was such a recording.
    func stopListening() -> Bool {
        guard !held, state == .listening || state == .waitingForClaude else { return false }
        if state == .waitingForClaude { cancel() } else if startedSound == recording { finish() }
        return true
    }

    func letGo(andDrop drop: Bool = false) {
        guard held else { return }
        held = false
        // Let go before the microphone was on: nothing was heard.
        if state == .listening, !drop, startedSound == recording { finish() }
        else if state == .listening || state == .waitingForClaude { cancel() }
    }

    func cancel() {
        guard state != .idle else { return }
        if state == .listening { session.type("\u{1B}") }
        state = .idle
        typer.end()
        Sound.stop.play()
    }

    // MARK: Start

    private func begin() {
        let byKey = held
        switch AVCaptureDevice.authorizationStatus(for: .audio) {
        case .authorized: break
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .audio) { ok in
                DispatchQueue.main.async {
                    if ok, byKey, !self.held { return }     // fn was let go to answer macOS
                    ok ? self.begin() : self.fail("Allow the microphone for ClaudeDictate in Privacy & Security.")
                }
            }
            return
        default: fail("Allow the microphone for ClaudeDictate in Privacy & Security."); return
        }
        recording += 1
        guard sessionIsReady else {
            state = .waitingForClaude
            warmUp()
            after(25, while: .waitingForClaude) { $0.fail("Claude didn't start. Run `make trust` in the claude-dictate folder.") }
            return
        }
        listen()
    }

    private func listen() {
        session.clearScreen()
        updates = 0
        typer.begin()
        state = .listening
        session.type(" ")
        // Claude shows "tap to send" once the microphone is really on.
        after(4, while: .listening) { me in
            if me.startedSound != me.recording { me.session.type("\u{1B}"); me.fail(me.session.problem ?? "Claude's /voice didn't start.") }
        }
    }

    func sessionReady() {
        // The prompt box appears a moment after the session starts.
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
            guard self.session.isRunning else { return }
            self.sessionIsReady = true
            Log.write("session ready")
            if self.state == .waitingForClaude { self.listen() }
        }
    }

    private var startedSound = 0
    private func screenChanged() {
        if session.asksForTrust { session.stop(); if state != .idle { fail("Run `make trust` in the claude-dictate folder first.") }; return }
        guard state == .listening else { return }
        if startedSound != recording, session.shows("taptosend") { startedSound = recording; Sound.start.play() }
        // /voice stops by itself after a minute of silence or ten minutes, and keeps the words unsent.
        if session.shows("dictationstopped") { state = .finishing; session.type("\r"); giveUpLater() }
    }

    // MARK: Stop

    private func finish() {
        state = .finishing
        Sound.stop.play()
        session.type(" ")
        // /voice sends three words or more by itself. Shorter ones wait for Return.
        after(3, while: .finishing) { $0.session.type("\r") }
        giveUpLater()
    }

    private func giveUpLater() {
        after(7, while: .finishing) { if $0.updates == 0 { $0.fail($0.session.problem ?? "No words were heard.") } }
        after(15, while: .finishing) { $0.fail($0.session.problem ?? "No words were heard.") }
    }

    private var updates = 0

    /// The words so far, while you are still talking.
    func hearing(_ text: String) {
        guard state == .listening || state == .finishing else { return }
        updates += 1
        let soFar = Self.oneLine(Romanise.text(text))
        if !soFar.isEmpty { typer.show(soFar) }
    }

    private static func oneLine(_ s: String) -> String {
        s.split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }

    func heard(_ text: String) {
        guard state == .finishing || state == .listening else { return }
        state = .writing
        let clean = Self.oneLine(Paster.inEnglishLetters(text))
        guard !clean.isEmpty else { fail("No words were heard."); return }
        Log.write("live updates: \(updates)")
        if !typer.typed.isEmpty {
            // Words are already at the cursor: only correct them.
            typer.show(clean)
            typer.whenDone { [typer] in
                typer.end()
                if self.returnWanted, !typer.interrupted { typer.pressReturn() }
                self.state = .idle
                guard typer.interrupted else { return }
                Log.write("stopped typing: you clicked, typed or switched apps")
                Paster.copy(clean)
                Notice.show("You clicked or typed, so I stopped. The full text is copied: press Cmd+V.")
            }
            return
        }
        typer.end()
        let wanted = returnWanted
        state = .idle
        if Paster.paste(clean) { if wanted { DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { self.typer.pressReturn() } } }
        else { fail("The text is copied: press Cmd+V. To paste by itself, allow ClaudeDictate in Accessibility.") }
    }

    // MARK: Trouble

    private func sessionEnded() {
        sessionIsReady = false
        if state == .listening || state == .finishing { fail("Claude closed. Tap Dictate to try again.") }
    }

    private func fail(_ why: String) {
        state = .idle
        held = false
        typer.end()
        Log.write("problem: \(why)")
        Sound.problem.play()
        Notice.show(why)
    }

    private func after(_ seconds: Double, while expected: State, _ work: @escaping (Dictation) -> Void) {
        let mine = recording
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds) { [weak self] in
            guard let self, self.recording == mine, self.state == expected else { return }
            work(self)
        }
    }
}
