import Foundation

enum Difficulty: String, CaseIterable, Hashable, Sendable {
    case easy = "Easy", medium = "Medium", hard = "Hard"
    var order: Int {
        switch self {
        case .easy: return 0
        case .medium: return 1
        case .hard: return 2
        }
    }
}

/// A page's identity, printed layer, guide and size always travel together.
/// Only identifiers from the fixed, bundled catalogue ever become paths.
struct Artwork: Identifiable, Hashable, Sendable {
    enum Kind: Sendable { case illustration, lineIllustration, drawing }
    let id: String
    let title: String
    let description: String
    let collection: String?
    let category: String
    let difficulty: Difficulty
    let keywords: [String]
    let kind: Kind
    let heightPoints: Int
    let sourceRegions: Int
    let guideHash: String
    let rasterChecksum: UInt64

    static let scale = 3
    static let corner: CGFloat = 10
    var paper: CGRect { CGRect(x: 0, y: 0, width: 360, height: CGFloat(heightPoints)) }
    var illustration: CGRect { kind == .drawing ? paper : paper.insetBy(dx: 11, dy: 13) }
    var pixelWidth: Int { 360 * Self.scale }
    var pixelHeight: Int { heightPoints * Self.scale }
    var guideVersion: String { guideHash + "/apple-1" }
    var imageExtension: String { kind == .drawing ? "png" : "jpg" }
    var hasStarter: Bool { kind == .illustration }
    var isBonus: Bool { id == Self.moonriseCove.id }
    var groupName: String { collection ?? category }

    // This edition credits the studio. Collection names are not artist names.
    var artistCredit: String { "Beyond Every Art" }

    // The four examples have a stable order, below any actual edit date.
    var starterOrder: Int {
        switch id {
        case "flower-shop": return 1
        case "pond-pals": return 2
        case "bread-day": return 3
        case "bakery-nap": return 4
        default: return 0
        }
    }
    var initiallyColored: Bool { starterOrder > 0 }
    static var free: [Artwork] { all.filter { !$0.isBonus } }
    static func page(id: String) -> Artwork? { all.first { $0.id == id } }
}
