import Foundation

/// The sound families Switchtone distinguishes. Each has its own press and release samples.
/// Shift has no recordings of its own: it uses the modifier samples with a stabilizer rattle.
enum KeyClass: String, CaseIterable, Sendable {
    case key, space, enter, backspace, modifier, shift

    init(keyCode: Int64) {
        switch keyCode {
        case 49: self = .space
        case 36, 76: self = .enter            // return, keypad enter
        case 51, 117: self = .backspace       // delete, forward delete
        case 56, 60: self = .shift            // left and right shift
        case 54...63: self = .modifier
        default: self = .key
        }
    }

    /// A fixed slot number, for tables the key path reads.
    var index: Int {
        switch self {
        case .key: return 0
        case .space: return 1
        case .enter: return 2
        case .backspace: return 3
        case .modifier: return 4
        case .shift: return 5
        }
    }

    /// Long keys sit on a wire stabilizer, which adds a faint metallic rattle.
    var isStabilized: Bool {
        switch self {
        case .space, .enter, .backspace, .shift: return true
        case .key, .modifier: return false
        }
    }

    /// The recorded family a class plays from.
    var sampleFamily: String {
        self == .shift ? KeyClass.modifier.rawValue : rawValue
    }
}

enum Profile: String, CaseIterable, Sendable, Identifiable {
    case linear, tactile, clicky

    var id: String { rawValue }

    var title: String {
        switch self {
        case .linear: return "Linear"
        case .tactile: return "Tactile"
        case .clicky: return "Clicky"
        }
    }

    var character: String {
        switch self {
        case .linear: return "Creamy"
        case .tactile: return "Thocky"
        case .clicky: return "Crisp"
        }
    }

    var accessibilityDescription: String {
        switch self {
        case .linear: return "Linear switches, a deep, short and muted sound"
        case .tactile: return "Tactile switches, a rounder bump with a mid-range knock"
        case .clicky: return "Clicky switches, a bright click over a solid body"
        }
    }
}

/// Device-dependent modifier bits (IOLLEvent.h, NX_DEVICE*KEYMASK) plus the
/// device-independent bits for caps lock and fn, keyed by the modifier keycode.
/// A flagsChanged event is a press when the key's bit is set afterwards.
enum ModifierBits {
    static func mask(forKeyCode code: Int64) -> UInt64? {
        switch code {
        case 59: return 0x0000_0001   // left control
        case 56: return 0x0000_0002   // left shift
        case 60: return 0x0000_0004   // right shift
        case 55: return 0x0000_0008   // left command
        case 54: return 0x0000_0010   // right command
        case 58: return 0x0000_0020   // left option
        case 61: return 0x0000_0040   // right option
        case 62: return 0x0000_2000   // right control
        case 57: return 0x0001_0000   // caps lock (state, not key position)
        case 63: return 0x0080_0000   // fn
        default: return nil
        }
    }
}

/// Where each key sits on a MacBook ANSI keyboard, in key units: the column is the key's centre from the
/// left edge, the row counts from the function row (0) to the space row (5). Keys of external keyboards that
/// a MacBook lacks (keypad, navigation block) sit to the right of the main block. The drawn keyboard and the
/// 3D scene read the same table, so a key is seen where it is heard.
enum KeyLayout {
    struct Spot: Equatable, Sendable {
        var column: Double
        var row: Double
    }

    /// One key of the main block as it is drawn: its left edge, width and height in key units.
    struct Cap: Equatable, Sendable {
        var code: Int64
        var x: Double
        var width: Double
        var row: Double
        var height = 1.0
    }

    /// Width of the main block in key units; its centre is the keyboard's centre.
    static let width = 14.5
    static let center = Spot(column: width / 2, row: 2.5)
    /// The Touch ID key makes no sound.
    static let touchID: Int64 = -1

    static let caps: [Cap] = {
        var caps: [Cap] = []
        func row(_ row: Double, _ keys: [(Int64, Double)]) {
            var x = 0.0
            for (code, width) in keys {
                caps.append(Cap(code: code, x: x, width: width, row: row))
                x += width
            }
        }
        func plain(_ codes: [Int64]) -> [(Int64, Double)] { codes.map { ($0, 1) } }
        row(0, [(53, 1.5)] + plain(functionKeys) + [(touchID, 1)])
        row(1, plain([50, 18, 19, 20, 21, 23, 22, 26, 28, 25, 29, 27, 24]) + [(51, 1.5)])
        row(2, [(48, 1.5)] + plain([12, 13, 14, 15, 17, 16, 32, 34, 31, 35, 33, 30, 42]))
        row(3, [(57, 1.75)] + plain([0, 1, 2, 3, 5, 4, 38, 40, 37, 41, 39]) + [(36, 1.75)])
        row(4, [(56, 2.25)] + plain([6, 7, 8, 9, 11, 45, 46, 43, 47, 44]) + [(60, 2.25)])
        row(5, [(63, 1), (59, 1), (58, 1), (55, 1.25), (49, 5), (54, 1.25), (61, 1)])
        // The arrows are half a key tall, along the bottom.
        caps.append(Cap(code: 123, x: 11.5, width: 1, row: 5.25, height: 0.5))
        caps.append(Cap(code: 126, x: 12.5, width: 1, row: 4.75, height: 0.5))
        caps.append(Cap(code: 125, x: 12.5, width: 1, row: 5.25, height: 0.5))
        caps.append(Cap(code: 124, x: 13.5, width: 1, row: 5.25, height: 0.5))
        return caps
    }()

    /// F1 to F12.
    static let functionKeys: [Int64] = [122, 120, 99, 118, 96, 97, 98, 100, 101, 109, 103, 111]

    private static let spots: [Int64: Spot] = {
        var map: [Int64: Spot] = [:]
        for cap in caps where cap.code != touchID { map[cap.code] = Spot(column: cap.x + cap.width / 2, row: cap.row) }
        func row(_ r: Double, _ keys: [(Int64, Double)]) { for (code, column) in keys { map[code] = Spot(column: column, row: r) } }
        // The keys other layouts add: beside 1 and beside the space bar.
        row(1, [(10, 0.5), (93, 12.5)])
        row(4, [(94, 12)])
        row(5, [(102, 4), (104, 9.5), (62, 11)])
        // External keyboards: F13 to F20, the navigation block and the keypad, to the right.
        row(0, [(105, 15.5), (107, 16.5), (113, 17.5), (106, 19), (64, 20), (79, 21), (80, 22), (90, 23)])
        row(1, [(114, 15.5), (115, 16.5), (116, 17.5), (71, 19), (81, 20), (75, 21), (67, 22)])
        row(2, [(117, 15.5), (119, 16.5), (121, 17.5), (89, 19), (91, 20), (92, 21), (78, 22)])
        row(3, [(86, 19), (87, 20), (88, 21), (69, 22)])
        row(4, [(83, 19), (84, 20), (85, 21), (76, 22)])
        row(5, [(82, 19.5), (65, 21)])
        return map
    }()

    static func spot(forKeyCode code: Int64) -> Spot { spots[code] ?? center }

    /// The top row sends other key codes while it controls the Mac (Mission Control, Spotlight, Dictation, Do
    /// Not Disturb). Each becomes the F key printed on the same cap, so it sounds from there. Nil for the
    /// extra event the Globe key sends after its own press and release: that is not a second key.
    static func physical(_ code: Int64) -> Int64? {
        switch code {
        case 145: 122                // brightness down
        case 144: 120                // brightness up
        case 160: 99                 // Mission Control
        case 130, 131, 177: 118      // Dashboard, Launchpad, Spotlight
        case 176: 96                 // Dictation
        case 178: 97                 // Do Not Disturb
        case 179: nil
        default: code
        }
    }

    /// The F key that carries a media key (`NX_KEYTYPE_*` in ev_keymap.h). Nil for one that is no key of its
    /// own, such as Caps Lock, which arrives as a modifier too.
    static func physical(mediaKey type: Int64) -> Int64? {
        switch type {
        case 3: 122                  // brightness down
        case 2: 120                  // brightness up
        case 22: 96                  // keyboard light down
        case 21: 97                  // keyboard light up
        case 18, 20: 98              // previous, rewind
        case 16: 100                 // play
        case 17, 19: 101             // next, fast forward
        case 7: 109                  // mute
        case 1: 103                  // volume down
        case 0: 111                  // volume up
        default: nil
        }
    }
}
