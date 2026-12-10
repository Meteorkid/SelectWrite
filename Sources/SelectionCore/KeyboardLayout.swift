import Foundation
import Carbon.HIToolbox
import CoreGraphics

/// Resolves the virtual key code that produces a character under the user's
/// current keyboard layout. Clipboard fallback previously assumed ANSI QWERTY
/// and sent `kVK_ANSI_C`; that key produces a different character on layouts
/// such as Dvorak, so the synthetic ⌘C copied nothing.
enum KeyboardLayout {
    /// Text Input Source Services assert that they are read on the main
    /// thread. Clipboard fallback runs on a detached task, so callers must
    /// resolve the key code before crossing that boundary.
    @MainActor
    static func keyCode(for character: Character) -> CGKeyCode? {
        guard let source = TISCopyCurrentKeyboardLayoutInputSource()?.takeRetainedValue() else {
            return nil
        }
        return keyCode(for: character, inputSource: source)
    }

    @MainActor
    static func keyCode(
        for character: Character,
        inputSource: TISInputSource
    ) -> CGKeyCode? {
        guard let property = TISGetInputSourceProperty(
            inputSource,
            kTISPropertyUnicodeKeyLayoutData
        ) else {
            return nil
        }

        let data = Unmanaged<CFData>.fromOpaque(property).takeUnretainedValue() as Data
        let wanted = String(character).lowercased()

        return data.withUnsafeBytes { buffer -> CGKeyCode? in
            guard let baseAddress = buffer.baseAddress else { return nil }
            let layout = baseAddress.assumingMemoryBound(to: UCKeyboardLayout.self)

            for code in 0..<128 {
                var deadKeyState: UInt32 = 0
                var characters = [UniChar](repeating: 0, count: 4)
                var length = 0
                let status = UCKeyTranslate(
                    layout,
                    UInt16(code),
                    UInt16(kUCKeyActionDown),
                    0,
                    UInt32(LMGetKbdType()),
                    OptionBits(kUCKeyTranslateNoDeadKeysBit),
                    &deadKeyState,
                    characters.count,
                    &length,
                    &characters
                )
                guard status == noErr, length > 0 else { continue }

                var produced = ""
                for scalar in characters.prefix(length) {
                    if let scalar = UnicodeScalar(scalar) {
                        produced.append(Character(scalar))
                    }
                }
                if produced.lowercased() == wanted {
                    return CGKeyCode(code)
                }
            }
            return nil
        }
    }

    /// Pure lookup used by tests and by callers that already have a mapping.
    static func keyCode(
        for character: Character,
        mapping: [Character: CGKeyCode]
    ) -> CGKeyCode? {
        mapping[Character(String(character).lowercased())]
    }
}
