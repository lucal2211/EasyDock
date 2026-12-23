import Foundation

// Logic tests that need no app around them. Run with Tests/run.sh (also in CI).
var failures = 0, passed = 0

func check(_ condition: Bool, _ message: String, line: Int = #line) {
    if condition { passed += 1 } else { failures += 1; print("✗ line \(line): \(message)") }
}
func near(_ a: CGFloat, _ b: CGFloat) -> Bool { abs(a - b) < 0.01 }

// MARK: Dock layout

let base = [CGFloat](repeating: 50, count: 10), all = [Bool](repeating: true, count: 10)
let resting = DockLayout(base: base, magnifies: all, spacing: 4, pointer: nil, maxScale: 1.6)
check(resting.total == 536, "10 tiles and 9 gaps: \(resting.total)")
check(resting.scales.allSatisfy { $0 == 1 } && resting.shift == 0, "nothing grows without the pointer")
check(near(resting.center(of: 0), -243), "first tile: \(resting.center(of: 0))")
check(near(resting.center(of: 9), 243), "last tile: \(resting.center(of: 9))")

for index in base.indices {
    let middle = resting.center(of: index)
    let grown = DockLayout(base: base, magnifies: all, spacing: 4, pointer: middle, maxScale: 1.6)
    check(near(grown.scales[index], 1.6), "tile \(index) under the pointer has full size")
    check(near(grown.center(of: index), middle), "tile \(index) stays under the pointer: \(grown.center(of: index)) vs \(middle)")
    check(grown.scales.max() == grown.scales[index], "no other tile is larger")
}
// Moving the pointer never makes tiles jump
var last: DockLayout?
var largestJump: CGFloat = 0
for step in stride(from: -268.0, through: 268, by: 1) {
    let layout = DockLayout(base: base, magnifies: all, spacing: 4, pointer: step, maxScale: 1.6)
    if let last { largestJump = max(largestJump, base.indices.map { abs(layout.center(of: $0) - last.center(of: $0)) }.max() ?? 0) }
    check(layout.contains(step, padding: 0.01), "the pointer stays on the Dock at \(step)")
    last = layout
}
check(largestJump < 3, "tiles move smoothly, largest step \(largestJump)")

let mixed = DockLayout(base: [50, 170, 50], magnifies: [true, false, true], spacing: 4, pointer: 0, maxScale: 2)
check(mixed.lengths[1] == 170, "widgets keep their size")
check(DockLayout(base: [], magnifies: [], spacing: 4, pointer: 5, maxScale: 2).total == 0, "an empty Dock is fine")
check(DockLayout.fittingTile(units: [1, 1, 1], wanted: 56, spacing: 4, available: 1000) == 56, "wanted size if there is room")
let tight = DockLayout.fittingTile(units: Array(repeating: 1, count: 30), wanted: 56, spacing: 4, available: 1000)
check(tight * 30 + 4 * 29 <= 1000, "shrinks to fit: \(tight)")

// MARK: Keeping windows clear of the Dock

let screen = CGRect(x: 0, y: 0, width: 2560, height: 1440)
let below = WindowFitRules.Space(side: .bottom, edge: 1440, depth: 84, screen: screen)
let maximized = CGRect(x: 0, y: 30, width: 2560, height: 1410)
check(WindowFitRules.fitted(maximized, in: below) == CGRect(x: 0, y: 30, width: 2560, height: 1326), "maximized window ends at the Dock")
check(WindowFitRules.fitted(maximized, in: below).map { WindowFitRules.extended($0, in: below) } == maximized, "and gets its size back")
check(WindowFitRules.fitted(WindowFitRules.fitted(maximized, in: below)!, in: below) == nil, "a fitted window isn't shortened again")
check(WindowFitRules.fitted(CGRect(x: 8, y: 38, width: 1268, height: 1394), in: below)?.maxY == 1356, "tiled with margins")
check(WindowFitRules.fitted(CGRect(x: 300, y: 200, width: 900, height: 700), in: below) == nil, "normal window stays")
check(WindowFitRules.fitted(CGRect(x: 300, y: 900, width: 900, height: 700), in: below) == nil, "window pushed off the screen stays")
check(WindowFitRules.fitted(CGRect(x: 2560, y: 30, width: 1920, height: 1410), in: below) == nil, "window on another display stays")
check(WindowFitRules.adopted(CGRect(x: 0, y: 30, width: 2560, height: 1318), in: below)?.maxY == 1356, "fitted window is recognized after a restart")
check(WindowFitRules.adopted(CGRect(x: 0, y: 30, width: 2560, height: 1326), in: below)?.maxY == 1356, "also if it already ends at the Dock")
check(WindowFitRules.adopted(CGRect(x: 300, y: 200, width: 900, height: 1150), in: below) == nil, "window in the middle isn't adopted")
check(WindowFitRules.adopted(CGRect(x: 0, y: 30, width: 1200, height: 900), in: below) == nil, "short window isn't adopted")
let beside = WindowFitRules.Space(side: .left, edge: 0, depth: 84, screen: screen)
check(WindowFitRules.fitted(maximized, in: beside) == CGRect(x: 84, y: 30, width: 2476, height: 1410), "Dock on the left")
check(WindowFitRules.fitted(maximized, in: WindowFitRules.Space(side: .right, edge: 2560, depth: 84, screen: screen))?.maxX == 2476, "Dock on the right")

// MARK: Lyrics, GitHub, calculator, secrets, updates

let html = "<td data-date=\"2026-12-22\" class=\"x\" data-level=\"3\"></td><td data-date=\"2026-12-21\" data-level=\"0\"></td><td></td>"
let days = GitHubParser.parse(html)
check(days.map(\.date) == ["2026-12-21", "2026-12-22"] && days.map(\.level) == [0, 3], "contributions sorted by date")
check(GitHubParser.parse("<html>").isEmpty, "a page without a calendar")
check(Calculator.evaluate("2+3*4").map(Calculator.format) == "14", "precedence")
check(SecretDetector.looksLikeSecret("ghp_abcdefghijklmnopqrstuvwxyz0123456789"), "GitHub token")
check(!SecretDetector.looksLikeSecret("Hallo, wie geht's?"), "normal sentence")
check(Updater.isNewer("0.10", than: "0.9") && !Updater.isNewer("0.1", than: "0.1"), "versions")

print("\(passed) passed, \(failures) failed")
exit(failures == 0 ? 0 : 1)
