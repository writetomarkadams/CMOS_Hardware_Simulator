import Foundation

struct WorkbenchTextAnnotation: Codable, Equatable, Identifiable {
    enum Style: String, Codable, CaseIterable {
        case regular, bold, italic
    }

    enum Colour: String, Codable, CaseIterable {
        case automatic, blue, red, green, orange, purple
    }

    struct Content: Codable, Equatable {
        static let fontSizes = 8...72

        var text = ""
        var fontSize = 14
        var style: Style = .regular
        var colour: Colour = .automatic

        var isValid: Bool {
            !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && Self.fontSizes.contains(fontSize)
        }
    }

    let id: UUID
    var position: CGPoint
    var content: Content

    static func supportsPosition(_ point: CGPoint) -> Bool {
        abs(point.x) <= 10_000_000 && abs(point.y) <= 10_000_000
    }
}
