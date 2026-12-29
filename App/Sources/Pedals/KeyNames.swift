import Carbon

/// How a page turner's key reads in Settings, named as it shows, not as
/// it was learned: "Page Down", "→", "F5", or the character the keyboard
/// layout in use types for it, "B", so a change of layout names it anew.
enum KeyNames {
    /// The name of the key with `keyCode`: "Key 50" for one the layout
    /// types nothing for.
    static func name(of keyCode: UInt16) -> String {
        named[keyCode] ?? typed(by: keyCode) ?? "Key \(keyCode)"
    }

    /// The keys a layout doesn't name by a character.
    private static let named: [UInt16: String] = [
        123: "←", 124: "→", 125: "↓", 126: "↑", 116: "Page Up", 121: "Page Down",
        115: "Home", 119: "End", 49: "Space", 36: "Return", 48: "Tab",
        122: "F1", 120: "F2", 99: "F3", 118: "F4", 96: "F5", 97: "F6", 98: "F7",
        100: "F8", 101: "F9", 109: "F10", 103: "F11", 111: "F12",
    ]

    /// The character the keyboard layout in use types for `keyCode`,
    /// unshifted and in capitals, as a keyboard's caps print it; nil where
    /// the layout gives none.
    private static func typed(by keyCode: UInt16) -> String? {
        guard let source = TISCopyCurrentKeyboardLayoutInputSource()?.takeRetainedValue(),
            let property = TISGetInputSourceProperty(source, kTISPropertyUnicodeKeyLayoutData)
        else { return nil }
        let layout = Unmanaged<CFData>.fromOpaque(property).takeUnretainedValue() as Data
        var deadKeys: UInt32 = 0
        var characters = [UniChar](repeating: 0, count: 4)
        var length = 0
        let status = layout.withUnsafeBytes { bytes -> OSStatus in
            guard let keys = bytes.baseAddress?.assumingMemoryBound(to: UCKeyboardLayout.self)
            else { return OSStatus(paramErr) }
            return UCKeyTranslate(
                keys, keyCode, UInt16(kUCKeyActionDisplay), 0, UInt32(LMGetKbdType()),
                OptionBits(kUCKeyTranslateNoDeadKeysBit), &deadKeys, characters.count, &length,
                &characters)
        }
        let typed = String(utf16CodeUnits: characters, count: length)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return status == noErr && !typed.isEmpty ? typed.uppercased() : nil
    }
}
