import AppKit
import Carbon.HIToolbox

// The system calls a plain C function for hotkey events, so the handler lives
// out here. It is only touched on the main thread, where those events arrive.
private nonisolated(unsafe) var hotkeyChanged: (@MainActor (Bool) -> Void)?

private func hotkeyEvent(_: EventHandlerCallRef?, _ event: EventRef?, _: UnsafeMutableRawPointer?) -> OSStatus {
    guard let event else { return OSStatus(eventNotHandledErr) }
    let pressed = GetEventKind(event) == UInt32(kEventHotKeyPressed)
    MainActor.assumeIsolated { hotkeyChanged?(pressed) }
    return noErr
}

/// The global shortcut: Control + Option + Space. It reports both the press
/// and the release, so hold and tap can mean different things.
/// Needs no permission, and the keys are not passed on to the app in front.
@MainActor
final class Hotkey {
    static let name = "⌃⌥Space"
    private var ref: EventHotKeyRef?

    /// Returns false if another app already holds these keys.
    func start(onChange: @escaping @MainActor (_ pressed: Bool) -> Void) -> Bool {
        hotkeyChanged = onChange
        var kinds = [
            EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed)),
            EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyReleased)),
        ]
        InstallEventHandler(GetApplicationEventTarget(), hotkeyEvent, kinds.count, &kinds, nil, nil)
        let id = EventHotKeyID(signature: OSType(0x4F435450), id: 1)  // "OCTP"
        let status = RegisterEventHotKey(
            UInt32(kVK_Space), UInt32(controlKey | optionKey), id, GetApplicationEventTarget(), 0, &ref
        )
        return status == noErr
    }
}
