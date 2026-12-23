import AppKit

/// Switchtone's mark: a keyboard with one key pressed, and its sound rising from it.
enum BrandMark {
    static let share: CGFloat = 0.7

    private static func key(_ column: Int, _ row: Int) -> CGPath {
        Mark.rounded(2.65 + CGFloat(column) * 3.95, 11.4 + CGFloat(row) * 4, 2.9, 2.9, 0.75)
    }

    private static var board: CGPath { Mark.rounded(0.6, 9.2, 22.8, 14.2, 3.2) }
    private static var sound: CGPath {
        Mark.joined([(3.9, 2.1), (7.95, 4.4), (12, 7), (16.05, 4.4), (20.1, 2.1)].map { Mark.rounded($0.0 - 1.05, 7.6 - $0.1, 2.1, $0.1, 1.05) })
    }

    static let layers: [MarkLayer] = {
        let keys = (0..<2).flatMap { row in (0..<5).map { key($0, row) } } + [Mark.rounded(7.3, 19.4, 9.4, 2.2, 0.75)]
        return [MarkLayer(name: "key", path: key(2, 0), tone: .accent),
                MarkLayer(name: "sound", path: sound),
                MarkLayer(name: "board", path: board.cutting(Mark.joined(keys)))]
    }()

    private static func smallKey(_ column: Int, _ row: Int) -> CGPath {
        Mark.rounded(2.9 + CGFloat(column) * 4.85, 11.2 + CGFloat(row) * 5.4, 3.65, 3.9, 0.8)
    }

    /// The same drawing for 18 points, with the detail that size can carry.
    static let menuLayers: [MarkLayer] = {
        let keys = (0..<2).flatMap { row in (0..<4).map { smallKey($0, row) } }
        let sound = Mark.joined([(4.7, 2.6), (9.6, 6.6), (14.4, 4.4), (19.3, 2.6)].map { Mark.rounded($0.0 - 1.15, 7 - $0.1, 2.3, $0.1, 1.15) })
        return [MarkLayer(name: "key", path: smallKey(1, 0), tone: .accent),
                MarkLayer(name: "sound", path: sound),
                MarkLayer(name: "board", path: Mark.rounded(0.4, 8.8, 23.2, 14.4, 3).cutting(Mark.joined(keys)))]
    }()

    static func menuBarImage(description: String) -> NSImage { Mark.menuBarImage(menuLayers, description: description) }

    // MARK: The menu bar's other states

    private static var smallBoard: CGPath { Mark.rounded(0.4, 8.8, 23.2, 14.4, 3) }

    /// The same keyboard with no key down and no sound.
    static let quietMenuLayers: [MarkLayer] = {
        let keys = (0..<2).flatMap { row in (0..<4).map { smallKey($0, row) } }
        return [MarkLayer(name: "board", path: smallBoard.cutting(Mark.joined(keys)))]
    }()

    /// The same keyboard with an exclamation mark cut out of it.
    static let attentionMenuLayers: [MarkLayer] = [
        MarkLayer(name: "board", path: smallBoard.cutting(Mark.rounded(10.8, 10.9, 2.4, 6.2, 1.2), Mark.rounded(10.8, 18.4, 2.4, 2.5, 1.2))),
    ]

    // MARK: Switch profiles

    /// One keycap, on a 16-unit grid. Each switch profile draws a wave on it that tells its character.
    static var keycap: CGPath { CGPath(roundedRect: CGRect(x: 4.5, y: 4.5, width: 7, height: 7), cornerWidth: 1.5, cornerHeight: 1.5, transform: nil) }

    /// A smooth wave, for Linear.
    static var smoothWave: CGPath {
        let path = CGMutablePath()
        path.move(to: CGPoint(x: 5.8, y: 8))
        path.addCurve(to: CGPoint(x: 8, y: 8), control1: CGPoint(x: 6.8, y: 5.5), control2: CGPoint(x: 7, y: 5.5))
        path.addCurve(to: CGPoint(x: 10.2, y: 8), control1: CGPoint(x: 9, y: 10.5), control2: CGPoint(x: 9.2, y: 10.5))
        return path
    }

    /// One round bump, for Tactile.
    static var bumpWave: CGPath {
        let path = CGMutablePath()
        path.move(to: CGPoint(x: 5.6, y: 9))
        path.addLine(to: CGPoint(x: 6.6, y: 9))
        path.addCurve(to: CGPoint(x: 8, y: 6.2), control1: CGPoint(x: 7.3, y: 9), control2: CGPoint(x: 7.2, y: 6.2))
        path.addCurve(to: CGPoint(x: 9.4, y: 9), control1: CGPoint(x: 8.8, y: 6.2), control2: CGPoint(x: 8.7, y: 9))
        path.addLine(to: CGPoint(x: 10.4, y: 9))
        return path
    }

    /// A sharp click, for Clicky.
    static var clickWave: CGPath {
        let path = CGMutablePath()
        path.addLines(between: [(5.6, 8), (6.9, 8), (7.7, 6), (8.5, 10), (9.3, 8), (10.4, 8)].map { CGPoint(x: $0.0, y: $0.1) })
        return path
    }
}
