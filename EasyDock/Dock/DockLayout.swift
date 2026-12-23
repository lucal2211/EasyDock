import Foundation

/// The geometry of the Dock along its axis, without any views, so it can be tested.
/// Positions are measured from the middle of the Dock (which is the middle of the screen edge).
struct DockLayout: Equatable {
    /// Length of every tile, magnification included.
    var lengths: [CGFloat] = []
    /// Scale of every tile's icon (1 = normal).
    var scales: [CGFloat] = []
    var spacing: CGFloat = 0
    var total: CGFloat = 0
    /// How far the Dock moves so that the point under the pointer stays where it is while tiles grow.
    var shift: CGFloat = 0

    init() {}

    init(base: [CGFloat], magnifies: [Bool], spacing: CGFloat, pointer: CGFloat?, maxScale: CGFloat) {
        self.spacing = spacing
        let baseTotal = Self.sum(base, spacing)
        scales = Array(repeating: 1, count: base.count)
        lengths = base
        total = baseTotal
        guard let pointer, maxScale > 1, !base.isEmpty else { return }

        let reach = (base.max() ?? 0) > 0 ? 2.6 * (zip(base, magnifies).filter(\.1).map(\.0).max() ?? 0) : 0
        let position = min(max(pointer + baseTotal / 2, 0), baseTotal)
        var start: CGFloat = 0
        for index in base.indices {
            let distance = abs(start + base[index] / 2 - position)
            if magnifies[index], distance < reach {
                let wave = cos(distance / reach * .pi / 2)
                scales[index] = 1 + (maxScale - 1) * wave * wave
                lengths[index] = base[index] * scales[index]
            }
            start += base[index] + spacing
        }
        total = Self.sum(lengths, spacing)

        // Where the point under the pointer ends up in the grown Dock
        var baseStart: CGFloat = 0, grownStart: CGFloat = 0, grown = total
        for index in base.indices {
            let end = baseStart + base[index]
            if position <= end {
                grown = grownStart + (base[index] > 0 ? (position - baseStart) / base[index] : 0) * lengths[index]
                break
            }
            if position <= end + spacing {
                grown = grownStart + lengths[index] + (position - end)
                break
            }
            baseStart = end + spacing
            grownStart += lengths[index] + spacing
        }
        shift = (position - baseTotal / 2) + total / 2 - grown
    }

    /// Middle of a tile, measured from the middle of the screen edge.
    func center(of index: Int) -> CGFloat {
        guard lengths.indices.contains(index) else { return 0 }
        let before = lengths[..<index].reduce(0) { $0 + $1 + spacing }
        return before + lengths[index] / 2 - total / 2 + shift
    }

    func contains(_ position: CGFloat, padding: CGFloat) -> Bool {
        abs(position - shift) <= total / 2 + padding
    }

    static func sum(_ lengths: [CGFloat], _ spacing: CGFloat) -> CGFloat {
        lengths.reduce(0, +) + spacing * CGFloat(max(0, lengths.count - 1))
    }

    /// The largest tile size up to `wanted` at which everything fits into `available`.
    static func fittingTile(units: [CGFloat], wanted: CGFloat, spacing: CGFloat, available: CGFloat) -> CGFloat {
        let sum = units.reduce(0, +)
        guard sum > 0 else { return wanted }
        let space = available - spacing * CGFloat(max(0, units.count - 1))
        return min(wanted, max(20, (space / sum).rounded(.down)))
    }
}
