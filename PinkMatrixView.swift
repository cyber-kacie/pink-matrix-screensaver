// MARK: - Imports
// ScreenSaver gives us the screen saver base class; AppKit handles drawing.
import ScreenSaver
import AppKit

// MARK: - Settings
// Change these numbers to adjust the look.
private enum Settings {
    static let fontSize: CGFloat = 22          // size of each 0 and 1
    static let dropsPerColumn = 2              // higher = denser rain
    static let trail = 12...30                 // length of each falling line
    static let speed = 5.0...9.0               // rows per second (slow fall)
    static let stallChance = 0.08              // glitch: chance a line freezes for a frame
    static let flickerChance = 0.04            // chance a digit changes each frame
    static let flashesPerSecond = 1.5          // how often a white head appears
    static let flashSeconds = 0.35             // how long it stays white
    static let pink = NSColor(red: 1.0, green: 0.18, blue: 0.62, alpha: 1)
    static let lightPink = NSColor(red: 1.0, green: 0.60, blue: 0.82, alpha: 1)
}

// MARK: - Falling line
// The information we track for one stream of digits.
private struct Drop {
    var column: Int
    var head: Double      // row of the leading digit
    var length: Int
    var speed: Double
    var flash = 0.0       // seconds of white flash remaining
}

// MARK: - Screen saver view
// macOS creates this object and asks it to animate and draw.
@objc(PinkMatrixView)
final class PinkMatrixView: ScreenSaverView {
    private var drops: [Drop] = []
    private var digits: [[Int]] = []           // [column][row], each 0 or 1
    private var columns = 0
    private var rows = 0
    private var cell = CGSize.zero
    private var builtSize = NSSize.zero        // screen size the grid was made for
    private var pinkGlyphs: [NSImage] = []
    private var headGlyphs: [NSImage] = []
    private var flashGlyphs: [NSImage] = []

    // MARK: Setup
    // Sets the frame rate. 20 fps keeps the motion a little choppy on purpose.
    override init?(frame: NSRect, isPreview: Bool) {
        super.init(frame: frame, isPreview: isPreview)
        setUp()
    }
    required init?(coder: NSCoder) {
        super.init(coder: coder)
        setUp()
    }
    private func setUp() {
        animationTimeInterval = 1.0 / 20.0
        // Newer macOS can leave screen savers running in the background,
        // so quit when the system says the screen saver is stopping.
        if !isPreview {
            DistributedNotificationCenter.default().addObserver(
                self, selector: #selector(quit),
                name: Notification.Name("com.apple.screensaver.willstop"), object: nil)
        }
    }
    @objc private func quit() { exit(0) }

    // Makes (0,0) the top-left corner, so "down" means a bigger row number.
    override var isFlipped: Bool { true }

    // MARK: Build the grid
    // Prepares digit pictures, fills the screen with random digits, creates lines.
    private func buildGrid() {
        // Judge by width: some macOS versions wrongly report full screen as a preview.
        let size = bounds.width < 500 ? Settings.fontSize / 3 : Settings.fontSize
        builtSize = bounds.size
        cell = CGSize(width: size * 0.75, height: size)
        columns = Int(bounds.width / cell.width) + 1
        rows = Int(bounds.height / cell.height) + 1
        pinkGlyphs = glyphs(size, Settings.pink, glow: 0)
        headGlyphs = glyphs(size, Settings.lightPink, glow: size * 0.3)
        flashGlyphs = glyphs(size, .white, glow: size * 0.8)
        digits = (0..<columns).map { _ in (0..<rows).map { _ in Int.random(in: 0...1) } }
        drops = (0..<columns * Settings.dropsPerColumn).map { i in
            var d = newDrop(column: i % columns)
            d.head = Double.random(in: 0..<Double(rows + d.length))
            return d
        }
    }

    // Draws "0" and "1" once and saves them, which is much faster than redrawing text.
    private func glyphs(_ size: CGFloat, _ color: NSColor, glow: CGFloat) -> [NSImage] {
        ["0", "1"].map { text in
            let box = NSSize(width: size * 2.5, height: size * 2.5)
            return NSImage(size: box, flipped: false) { _ in
                let shadow = NSShadow()
                shadow.shadowColor = color
                shadow.shadowBlurRadius = glow
                let attrs: [NSAttributedString.Key: Any] = [
                    .font: NSFont.monospacedSystemFont(ofSize: size, weight: .bold),
                    .foregroundColor: color,
                    .shadow: shadow]
                let s = text as NSString
                let t = s.size(withAttributes: attrs)
                let p = NSPoint(x: (box.width - t.width) / 2, y: (box.height - t.height) / 2)
                s.draw(at: p, withAttributes: attrs)
                if glow > 0 { s.draw(at: p, withAttributes: attrs) }  // twice = brighter
                return true
            }
        }
    }

    // A fresh line that starts somewhere above the top of the screen.
    private func newDrop(column: Int) -> Drop {
        Drop(column: column,
             head: -Double.random(in: 0...Double(max(rows, 1))),
             length: Int.random(in: Settings.trail),
             speed: Double.random(in: Settings.speed))
    }

    // MARK: Animation
    // Runs every frame: move lines, flicker digits, trigger white flashes.
    override func animateOneFrame() {
        // Wait for a real screen size, and rebuild if it changes.
        if bounds.width < 1 || bounds.height < 1 { return }
        if bounds.size != builtSize { buildGrid() }
        let dt = animationTimeInterval
        for i in drops.indices {
            if Double.random(in: 0..<1) > Settings.stallChance {
                drops[i].head += drops[i].speed * dt
            }
            drops[i].flash = max(0, drops[i].flash - dt)
            if Int(drops[i].head) - drops[i].length > rows {
                drops[i] = newDrop(column: drops[i].column)
            }
        }
        for c in 0..<columns {
            for r in 0..<rows where Double.random(in: 0..<1) < Settings.flickerChance {
                digits[c][r] = Int.random(in: 0...1)
            }
        }
        if Double.random(in: 0..<1) < Settings.flashesPerSecond * dt {
            let visible = drops.indices.filter { drops[$0].head >= 0 && drops[$0].head < Double(rows) }
            if let i = visible.randomElement() { drops[i].flash = Settings.flashSeconds }
        }
        needsDisplay = true
    }

    // MARK: Drawing
    // Paints a black background, then each line, fading toward its tail.
    override func draw(_ rect: NSRect) {
        NSColor.black.setFill()
        bounds.fill()
        for d in drops {
            let head = Int(floor(d.head))
            for i in 0..<d.length {
                let r = head - i
                if r < 0 || r >= rows { continue }
                let set = i > 0 ? pinkGlyphs : (d.flash > 0 ? flashGlyphs : headGlyphs)
                let image = set[digits[d.column][r]]
                let x = CGFloat(d.column) * cell.width + cell.width / 2 - image.size.width / 2
                let y = CGFloat(r) * cell.height + cell.height / 2 - image.size.height / 2
                let alpha = i == 0 ? 1 : 1 - CGFloat(i) / CGFloat(d.length)
                image.draw(in: NSRect(origin: NSPoint(x: x, y: y), size: image.size),
                           from: .zero, operation: .sourceOver, fraction: alpha,
                           respectFlipped: true, hints: nil)
            }
        }
    }
}
