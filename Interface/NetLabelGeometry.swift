import SwiftUI

enum NetLabelDirection: Equatable {
    case left, right, up, down, junction

    static func pin(_ number: Int, on part: WorkbenchPart, appearance: ComponentAppearance,
                    turns: Int) -> Self {
        let outward: CGPoint
        if appearance == .physicalDIP, TO92Package(part: part) != nil {
            outward = CGPoint(x: 0, y: 1)
        } else if appearance == .physicalDIP, part.component is LED3mm {
            outward = LEDPhysicalPackage(appearance: part.ledPhysicalAppearance).outward(for: number)
        } else if appearance == .physicalDIP, part.component is CXO_DIP8 {
            outward = CXOPhysicalPackage().outward(for: number)
        } else if appearance == .physicalDIP, let package = DIPPackage(part: part) {
            outward = CGPoint(x: package.isLeft(number) ? -1 : 1, y: 0)
        } else if let drawing = part.importedSymbol, let pin = drawing.pins.first(where: { $0.id == number }) {
            outward = drawing.localReflection(CGPoint(x: pin.position.x - pin.end.x,
                                                      y: pin.position.y - pin.end.y), turns: turns)
        } else {
            let layout = SchematicPartGeometry(part: part, turns: turns, appearance: appearance)
            let terminal = layout.packageLayout?.units.lazy.compactMap { unit in
                unit.symbol.terminals.first { $0.id == number }
            }.first ?? part.librarySymbol(for: appearance)?.terminals.first { $0.id == number }

            if let terminal {
                outward = CGPoint(x: -terminal.inward.dx, y: -terminal.inward.dy)
            } else if let power = part.component as? WorkbenchPower {
                outward = CGPoint(x: 0, y: power.rail == .ground ? -1 : 1)
            } else if part.component is WorkbenchLED {
                outward = CGPoint(x: 0, y: 1)
            } else {
                outward = CGPoint(x: 1, y: 0)
            }
        }

        let rotated = outward.schematicRotated(turns)
        if abs(rotated.x) >= abs(rotated.y) {
            if rotated.x == 0 { return .junction }
            return rotated.x < 0 ? .left : .right
        }
        return rotated.y < 0 ? .up : .down
    }
}

/// Presentation offsets relative to the electrical terminal.
struct NetLabelGeometry {
    static let badgeHeight: CGFloat = 14
    private static let gap: CGFloat = 12
    private static let rowSpacing: CGFloat = 17

    let leader: [CGPoint]
    let badgePoint: CGPoint
    let badgeAnchor: UnitPoint
    let rotation: Double

    init(direction: NetLabelDirection, row: Int, terminalInset: CGFloat = 0) {
        let rowOffset = CGFloat(row) * Self.rowSpacing
        if direction == .junction {
            // The diagonal leaves orthogonal wire routes visibly distinct at the junction.
            badgePoint = CGPoint(x: Self.gap, y: -Self.gap - rowOffset)
            leader = [.zero, badgePoint]
            badgeAnchor = .leading
            rotation = 0
            return
        }

        let reverse = direction == .left || direction == .up
        let turns = direction == .up || direction == .down ? 1 : 0
        let elbow = CGPoint(x: reverse ? -Self.gap / 2 : Self.gap / 2, y: 0)
        let distance = Self.gap + terminalInset
        let end = CGPoint(x: reverse ? -distance : distance, y: -rowOffset)
        badgePoint = end.schematicRotated(turns)
        leader = [.zero, elbow.schematicRotated(turns), badgePoint]
        badgeAnchor = reverse ? .trailing : .leading
        rotation = Double(turns * 90)
    }
}
