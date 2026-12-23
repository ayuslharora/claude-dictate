import AppKit
import Carbon.HIToolbox

/// Option+V types the last dictation again. Kept apart from fn, which starts listening while it's held.
/// macOS tells us only about this one shortcut, so no other key is seen.
final class AgainKey {
    var onPress: (() -> Void)?
    private var key: EventHotKeyRef?

    @discardableResult
    func start() -> Bool {
        var pressed = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, _, me in
            Unmanaged<AgainKey>.fromOpaque(me!).takeUnretainedValue().whenLetGo()
            return noErr
        }, 1, &pressed, Unmanaged.passUnretained(self).toOpaque(), nil)
        let id = EventHotKeyID(signature: OSType(LiveTyper.mark), id: 1)
        let status = RegisterEventHotKey(UInt32(kVK_ANSI_V), UInt32(optionKey), id, GetApplicationEventTarget(), 0, &key)
        if status != noErr { Log.write("problem: Option+V can't be used (\(status))") }
        return status == noErr
    }

    /// Typing starts once Option is up, so no letter turns into a shortcut.
    private func whenLetGo(tries: Int = 100) {
        if tries > 0, NSEvent.modifierFlags.contains(.option) {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.02) { self.whenLetGo(tries: tries - 1) }
        } else { onPress?() }
    }
}
