import Foundation

/// Reads the contribution calendar out of GitHub's public profile page.
enum GitHubParser {
    struct Day: Equatable { let date: String; let level: Int }

    static func parse(_ html: String) -> [Day] {
        html.components(separatedBy: "<td").compactMap { cell in
            guard let date = attribute("data-date", in: cell), let level = attribute("data-level", in: cell).flatMap(Int.init) else { return nil }
            return Day(date: date, level: level)
        }
        .sorted { $0.date < $1.date }
    }

    private static func attribute(_ name: String, in text: String) -> String? {
        guard let start = text.range(of: name + "=\"") else { return nil }
        return text[start.upperBound...].split(separator: "\"", maxSplits: 1, omittingEmptySubsequences: false).first.map(String.init)
    }
}
