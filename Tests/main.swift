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
