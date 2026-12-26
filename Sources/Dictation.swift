import AppKit
import AVFoundation

/// One recording at a time, from the first tap to the finished text.
final class Dictation {
    private enum State { case idle, early, waitingForClaude, listening, finishing, writing, discarding }
    private var state = State.idle { didSet {
        guard state != oldValue else { return }
        Log.write("\(state)")
        keys.take(state == .listening || state == .finishing || state == .writing)
        switch state {
        case .early: indicator.prepare()
        case .listening: break          // shown once the microphone is really on
        case .finishing: indicator.show(.finishing)
        default: indicator.show(nil)
        }
        if state == .idle {
            returnWanted = false
            if againWanted { againWanted = false; DispatchQueue.main.async { self.typeAgain() } }
            else if nextWanted {
                DispatchQueue.main.async { [self] in
                    guard nextWanted, state == .idle else { return }
                    nextWanted = false
                    hold()
                }
            }
        }
    } }
    private let keys = KeyGuard()
    private let indicator = Indicator()
    private var returnWanted = false    // you pressed Return before the text was complete
    private var lastText: String?       // for Option+V: in memory only, until the next dictation
    private var nextWanted = false      // fn is held down already, while the last recording is still being finished
    private var boxIsFull = false       // /voice can't start before the add-on has emptied its box
    private var againWanted = false     // Option+V while a recording was still being thrown away
    private let session = HiddenClaude()
    private var sessionIsReady = false
    private let typer = LiveTyper()
    private var recording = 0           // tells a late timer that its recording is over

    init() {
        session.onEnd = { [weak self] in self?.sessionEnded() }
        session.onScreen = { [weak self] in self?.screenChanged() }
        keys.onReturn = { [weak self] in self?.returnPressed() }
        keys.onEscape = { [weak self] in self?.discard(removingWords: true) }
    }

    /// Shows the wave for four seconds without recording, to look at it: `make wave`.
    func preview() {
        guard state == .idle else { return }
        indicator.show(.listening, preview: true)
        DispatchQueue.main.asyncAfter(deadline: .now() + 4) { if self.state == .idle { self.indicator.show(nil) } }
    }

    func warmUp() { if !session.isRunning { sessionIsReady = false; session.start() } }
    func shutDown() { session.stop() }

    private var askingTrust = false
    /// Outside the screen callback, as the question waits for your answer.
    private func trustOnce() {
        guard !askingTrust else { return }
        askingTrust = true
        DispatchQueue.main.async { [self] in
            if Setup.mayTrustFolder() { session.trustFolder() }
            else { session.stop(); if state != .idle { fail(.needsYou("Claude Dictate needs that folder to work. Open it again to allow it.")) } }
            askingTrust = false
        }
    }

    func toggle() {
        switch state {
        case .idle: begin()
        case .listening: finish()
        case .waitingForClaude: cancel()
        case .early, .finishing, .writing, .discarding: NSSound.beep()
        }
    }

    /// Return ends a recording. Pressed after that, it is passed on once the text is complete.
    func returnPressed() {
        if state == .listening { if startedSound == recording { finish() } }
        else if state != .idle { returnWanted = true }
    }

    // MARK: The fn key

    private var held = false            // this recording lasts as long as fn is down

    /// fn just went down. The microphone goes on now, so your first word isn't lost, but silently:
    /// hold() makes it a dictation, dropEarly() throws it away.
    func startEarly() {
        guard state == .idle, sessionIsReady, !boxIsFull, AVCaptureDevice.authorizationStatus(for: .audio) == .authorized else { return }
        recording += 1
        openMicrophone(.early)
    }

    func dropEarly() {
        guard state == .early else { return }
        session.type("\u{1B}")          // /voice is ready again at once
        state = .idle
    }

    func hold() {
        if state == .early {
            held = true
            state = .listening
            typer.begin()
            if startedSound == recording { showListening() }
            return
        }
        if [.finishing, .writing, .discarding].contains(state) { nextWanted = true; return }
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
        nextWanted = false
        guard held else { return }
        held = false
        // Let go before the microphone was on: nothing was heard.
        if state == .listening, !drop, startedSound == recording { finish() }
        else if state == .listening || state == .waitingForClaude { cancel() }
    }

    func cancel() {
        if state == .waitingForClaude { state = .idle; Sound.stop.play() } else { discard(removingWords: false) }
    }

    /// Throws the recording away. Esc also takes back the words already typed.
    func discard(removingWords: Bool) {
        guard state == .listening || state == .finishing || state == .writing else { return }
        Sound.stop.play()
        dropped = true
        returnWanted = false
        if removingWords, !typer.typed.isEmpty { typer.show("") }
        if state == .writing { typer.whenDone { self.typer.end(); self.state = .idle }; return }
        let micOn = startedSound == recording
        if state == .listening { session.type(micOn ? " " : "\u{1B}") }
        typer.whenDone { [typer, recording] in if self.recording == recording { typer.end() } }
        guard micOn else { state = .idle; return }
        // /voice still hands over what it heard; wait for that, so it can't land in the next recording.
        state = .discarding
        after(updates == 0 ? 1.5 : 3, while: .discarding) { $0.session.type("\r") }
        after(updates == 0 ? 2.5 : 8, while: .discarding) { $0.state = .idle }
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
                    ok ? self.begin() : self.fail(.needsYou("Allow the microphone for Claude Dictate in Privacy & Security."))
                }
            }
            return
        default: fail(.needsYou("Allow the microphone for Claude Dictate in Privacy & Security.")); return
        }
        recording += 1
        guard sessionIsReady else {
            state = .waitingForClaude
            warmUp()
            after(25, while: .waitingForClaude) { $0.fail(.needsYou("Claude didn't start. Open Claude Code once and sign in, then try again.")) }
            return
        }
        if boxIsFull { state = .waitingForClaude; return }      // boxCleared() goes on from here
        listen()
    }

    func boxCleared() {
        guard boxIsFull else { return }
        boxIsFull = false
        if state == .waitingForClaude, sessionIsReady { listen() }
    }

    private func listen() {
        typer.begin()
        openMicrophone(.listening)
    }

    private func openMicrophone(_ first: State) {
        session.clearScreen()
        updates = 0
        words = 0
        transcribing = nil
        dropped = false
        state = first
        session.type(" ")
        // Claude shows "tap to send" once the microphone is really on.
        after(4, while: .listening) { me in     // by then an early start is a dictation, or gone
            if me.startedSound != me.recording { me.session.type("\u{1B}"); me.fail(me.session.problem ?? .hiccup("Claude's /voice didn't start.")) }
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

    private func showListening() { Sound.start.play(); indicator.show(.listening) }

    private var startedSound = 0            // the recording whose microphone is on
    private var micOnSince = Date()
    private var stopped = Date()
    private var transcribing: Date?     // when /voice last showed that it is working on this recording
    private func screenChanged() {
        if session.asksForTrust { trustOnce(); return }
        if state == .finishing { checkForNothing(); return }
        guard state == .listening || state == .early else { return }
        if startedSound != recording, session.shows("taptosend") {
            startedSound = recording
            micOnSince = Date()
            if state == .listening { showListening() }
        }
        guard state == .listening else { return }
        // /voice stops by itself after a minute of silence or ten minutes, and keeps the words unsent.
        if session.shows("dictationstopped") { state = .finishing; session.type("\r"); giveUpLater() }
    }

    // MARK: Stop

    private func finish() {
        // Nothing said: Esc makes /voice drop the recording, and the next one can start at once.
        // It never finds words in the first moment either, however loud.
        if updates == 0, indicator.heardSound == false || Date().timeIntervalSince(micOnSince) < 0.6 {
            Sound.stop.play()
            session.type("\u{1B}")
            fail(.nothingSaid)
            return
        }
        session.clearScreen()
        stopped = Date()
        state = .finishing
        Sound.stop.play()
        session.type(" ")
        // /voice doesn't even try with a very short recording, and is ready again after 0.8 seconds.
        after(1, while: .finishing) { if $0.updates == 0, $0.transcribing == nil { $0.fail(.nothingSaid) } }
        // /voice sends three words or more by itself. Shorter ones wait for Return: sendShort() presses it sooner.
        after(3, while: .finishing) { $0.session.type("\r") }
        giveUpLater()
    }

    /// Some noise, but no words. /voice usually says so within half a second, and is ready again 0.3 seconds
    /// later. Sometimes its "Transcribing…", redrawn several times a second, just goes away.
    private func checkForNothing() {
        if session.takeOff("Transcribing") {
            transcribing = Date()
            after(1, while: .finishing) { me in
                if me.updates == 0, let last = me.transcribing, Date().timeIntervalSince(last) > 0.95 { me.fail(.nothingSaid) }
            }
            after(0.5, while: .finishing) { $0.sendShort() }
        }
        let says = ["Nospeechdetected", "Noaudiodetected"].filter { session.takeOff($0) }
        // Any sooner, it is still the message about the recording before.
        guard !says.isEmpty, transcribing != nil, Date().timeIntervalSince(stopped) > 0.25 else { return }
        after(0.4, while: .finishing) { if $0.updates == 0 { $0.fail(.nothingSaid) } }
    }

    /// Presses Return for one or two words once /voice is done with them. For three or more it does so itself,
    /// and a second Return would hand them over twice.
    private func sendShort() {
        guard (1...2).contains(words), let last = transcribing, Date().timeIntervalSince(last) > 0.45 else { return }
        session.type("\r")
    }

    private func giveUpLater() {
        after(5, while: .finishing) { if $0.updates == 0 { $0.fail($0.session.problem ?? .nothingSaid) } }
        after(15, while: .finishing) { $0.fail($0.session.problem ?? .nothingSaid) }
    }

    private var updates = 0
    private var words = 0               // in the box now, as /voice counts them
    private var dropped = false
    private var fillings = 0

    /// The words so far, while you are still talking.
    func hearing(_ text: String) {
        guard state == .listening || state == .finishing else { return }
        updates += 1
        words = text.split(whereSeparator: \.isWhitespace).count
        let all = Self.oneLine(Romanise.text(text)), soFar = Fillers.removed(from: all)
        // Nothing but "um" so far: also take back what was typed for it.
        if !soFar.isEmpty || (!all.isEmpty && !typer.typed.isEmpty) { typer.show(soFar) }
    }

    private static func oneLine(_ s: String) -> String {
        s.split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }

    func heard(_ text: String) {
        boxIsFull = true
        fillings += 1
        let mine = fillings
        // Emptying takes 2.4 seconds at most.
        DispatchQueue.main.asyncAfter(deadline: .now() + 3) { if self.fillings == mine { self.boxCleared() } }
        if state == .discarding { state = .idle; return }
        guard state == .finishing || state == .listening else { return }
        state = .writing
        let clean = Fillers.removed(from: Self.oneLine(Romanise.lastResort(text)))
        guard !clean.isEmpty else {
            if !typer.typed.isEmpty { typer.show("") }
            fail(.nothingSaid)
            return
        }
        Log.write("live updates: \(updates)")
        lastText = clean
        // Nothing at the cursor yet: type it wherever the cursor is now.
        if typer.typed.isEmpty { typer.begin() }
        write(clean)
    }

    /// Option+V: the whole last dictation at the cursor, for when it had nowhere to go.
    func typeAgain() {
        if state == .discarding { againWanted = true; return }
        guard state == .idle, let lastText else { NSSound.beep(); return }
        recording += 1                  // timers of the last recording leave this alone
        dropped = false
        state = .writing
        Log.write("typing the last dictation again")
        typer.begin()
        write(lastText)
    }

    private func write(_ clean: String) {
        guard AXIsProcessTrusted() else {
            fail(.needsYou("To type your words, allow Claude Dictate in Privacy & Security, Accessibility."))
            return
        }
        typer.show(clean)               // where words were typed already, this only corrects them
        if typer.nowhere {
            typer.end()
            state = .idle
            Log.write("no text box to type in")
            Sound.problem.play()
            return
        }
        typer.whenDone { [typer] in
            if self.dropped { return }
            typer.end()
            if !typer.interrupted { typer.remember(sent: self.returnWanted) }
            if self.returnWanted, !typer.interrupted { typer.pressReturn() }
            self.state = .idle
            guard typer.interrupted else { return }
            Log.write("stopped typing: you clicked, typed or switched apps")
            Sound.problem.play()
        }
    }

    // MARK: Trouble

    private func sessionEnded() {
        sessionIsReady = false
        boxIsFull = false
        if state == .discarding || state == .early { state = .idle }
        if state == .listening || state == .finishing { fail(.hiccup("Claude closed.")) }
    }

    private func fail(_ trouble: Trouble) {
        state = .idle
        held = false
        typer.end()
        Log.write("\(trouble)")
        switch trouble {
        case .nothingSaid: break
        case .hiccup: Sound.problem.play()
        case .needsYou(let what): Sound.problem.play(); Notice.show(what)
        }
    }

    private func after(_ seconds: Double, while expected: State, _ work: @escaping (Dictation) -> Void) {
        let mine = recording
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds) { [weak self] in
            guard let self, self.recording == mine, self.state == expected else { return }
            work(self)
        }
    }
}
