import AppKit
import Carbon.HIToolbox

extension NSEvent {
    /// ASCII input as typed; non-Latin input (Hangul, Cyrillic, ...) resolved by physical key
    /// through the current ASCII-capable layout, so shortcuts work under any input source.
    var shortcutCharacter: Character? {
        guard let typed = charactersIgnoringModifiers, typed.count == 1, let character = typed.first else {
            return nil
        }
        return character.isASCII ? character : asciiLayoutCharacter
    }

    private var asciiLayoutCharacter: Character? {
        guard let source = TISCopyCurrentASCIICapableKeyboardLayoutInputSource()?.takeRetainedValue(),
              let layoutData = TISGetInputSourceProperty(source, kTISPropertyUnicodeKeyLayoutData),
              let layout = CFDataGetBytePtr(Unmanaged<CFData>.fromOpaque(layoutData).takeUnretainedValue())
        else { return nil }

        let shift = modifierFlags.contains(.shift) ? UInt32(shiftKey >> 8) : 0
        var deadKeyState: UInt32 = 0
        var units = [UniChar](repeating: 0, count: 4)
        var length = 0
        let status = layout.withMemoryRebound(to: UCKeyboardLayout.self, capacity: 1) {
            UCKeyTranslate($0, keyCode, UInt16(kUCKeyActionDown), shift, UInt32(LMGetKbdType()),
                           OptionBits(kUCKeyTranslateNoDeadKeysMask), &deadKeyState,
                           units.count, &length, &units)
        }
        guard status == noErr, length == 1, let scalar = Unicode.Scalar(units[0]), scalar.isASCII else {
            return nil
        }
        return Character(scalar)
    }
}
