import SwiftUI

struct ComponentLabelVisibility: Codable, Equatable {
    var showsDesignation = true
    var showsValue = true
}

enum RKMNotation {
    static func resistance(_ value: Double, unit: ResistanceUnit) -> String {
        let ohms = value * unit.multiplier
        let scale: Double
        let marker: String
        switch ohms {
        case 1_000_000...: (scale, marker) = (1_000_000, "M")
        case 1_000...: (scale, marker) = (1_000, "K")
        default: (scale, marker) = (1, "R")
        }

        let magnitude = value * (unit.multiplier / scale)
        let format = FloatingPointFormatStyle<Double>.number.locale(Locale(identifier: "en_US_POSIX"))
            .grouping(.never).precision(.significantDigits(1...12))
        // Keep extreme values legible without a long run of zeros.
        guard (0.000_001..<1_000_000_000).contains(magnitude) else {
            return "\(ohms.formatted(format.notation(.scientific))) Ω"
        }
        let pieces = magnitude.formatted(format).split(separator: ".", maxSplits: 1)
        let whole = String(pieces[0])
        if pieces.count == 1 { return whole + marker }
        return (whole == "0" ? "" : whole) + marker + pieces[1]
    }
}

enum CapacitorLettering {
    static func value(for capacitor: Capacitor) -> String {
        switch capacitor.kind {
        case .small: ceramicValue(nanofarads: capacitor.value)
        case .polarized: "\(decimal(capacitor.value)) µF"
        }
    }

    static func ceramicValue(nanofarads: Double) -> String {
        let marker: String
        let shift: Int
        switch nanofarads {
        case 0.001..<1: (marker, shift) = ("p", 3)
        case 1..<1_000: (marker, shift) = ("n", 0)
        case 1_000..<1_000_000: (marker, shift) = ("u", -3)
        case 1_000_000..<1_000_000_000: (marker, shift) = ("m", -6)
        case 1_000_000_000..<1_000_000_000_000: (marker, shift) = ("F", -9)
        default: return "\(decimal(nanofarads))n"
        }

        // Shift the shortest round-trippable decimal without introducing binary rounding.
        let pieces = decimal(nanofarads).split(separator: ".")
        let digits = String(pieces.joined())
        let split = pieces[0].count + shift
        let whole = split > 0 ? String(digits.prefix(split)) + String(repeating: "0", count: max(0, split - digits.count)) : "0"
        let fraction = String(repeating: "0", count: max(0, -split)) + digits.dropFirst(max(0, split))
        let trimmedFraction = String(fraction.reversed().drop(while: { $0 == "0" }).reversed())
        let trimmedWhole = String(whole.drop(while: { $0 == "0" }))
        return (trimmedWhole.isEmpty && trimmedFraction.isEmpty ? "0" : trimmedWhole) + marker + trimmedFraction
    }

    static func ceramicMarking(nanofarads: Double) -> String {
        for exponent in 0...9 {
            let scaled = nanofarads / pow(10, Double(exponent - 3))
            let digits = scaled.rounded()
            guard (10...99).contains(digits),
                  Double("\(Int(digits))e\(exponent - 3)") == nanofarads else { continue }
            return "\(Int(digits))\(exponent)"
        }
        return ceramicValue(nanofarads: nanofarads)
    }

    private static func decimal(_ value: Double) -> String {
        let text = String(value).replacingOccurrences(of: ".0e", with: "e")
        return text.hasSuffix(".0") ? String(text.dropLast(2)) : text
    }
}

extension WorkbenchPart {
    var componentLetteringValue: String? {
        switch component {
        case let resistor as Resistor: RKMNotation.resistance(resistor.value, unit: resistor.unit)
        case let capacitor as Capacitor: CapacitorLettering.value(for: capacitor)
        case is LED3mm: "LED"
        case is Diode1N4148: "1N4148"
        case is TwoN7000: TwoN7000.partNumber
        case let transistor as Transistor: transistor.designation.rawValue
        default: nil
        }
    }
}

struct ComponentLetteringLayout {
    let designation: CGPoint
    let value: CGPoint
    let localTextAngle: Double

    init(bounds: CGRect, axis: CGPoint, turns: Int) {
        let halfThickness = (abs(axis.x) >= abs(axis.y) ? bounds.height : bounds.width) / 2
        self.init(center: CGPoint(x: bounds.midX, y: bounds.midY), axis: axis,
                  bodyHalfThickness: halfThickness, turns: turns)
    }

    init(uprightIn bounds: CGRect, turns: Int) {
        let offset = CGPoint(x: 0, y: bounds.height / 2 + 9).schematicRotated(-turns)
        designation = CGPoint(x: bounds.midX - offset.x, y: bounds.midY - offset.y)
        value = CGPoint(x: bounds.midX + offset.x, y: bounds.midY + offset.y)
        localTextAngle = -Double(turns * 90)
    }

    init(center: CGPoint, axis: CGPoint, bodyHalfThickness: CGFloat, turns: Int) {
        let visibleAxis = axis.schematicRotated(turns)
        let isVertical = abs(visibleAxis.y) > abs(visibleAxis.x)
        let spacing = bodyHalfThickness + 10
        let normal = isVertical ? CGPoint(x: spacing, y: 0) : CGPoint(x: 0, y: spacing)
        let localOffset = normal.schematicRotated(-turns)
        designation = CGPoint(x: center.x - localOffset.x, y: center.y - localOffset.y)
        value = CGPoint(x: center.x + localOffset.x, y: center.y + localOffset.y)
        // The Workbench rotates the entire part, including these two text views.
        localTextAngle = (isVertical ? -90 : 0) - Double(turns * 90)
    }
}

struct ComponentLettering: View {
    let part: WorkbenchPart
    let value: String?
    let layout: ComponentLetteringLayout

    var body: some View {
        Group {
            if part.labelVisibility.showsDesignation, let reference = part.reference {
                label(reference, at: layout.designation, weight: .semibold)
            }
            if part.labelVisibility.showsValue, let value {
                label(value, at: layout.value, weight: .regular)
            }
        }
        .allowsHitTesting(false)
    }

    private func label(_ text: String, at point: CGPoint, weight: Font.Weight) -> some View {
        Text(text)
            .font(.system(size: 10, weight: weight, design: .monospaced))
            .foregroundStyle(Color.primary)
            .fixedSize()
            .rotationEffect(.degrees(layout.localTextAngle))
            .position(point)
    }
}

struct ComponentLabelMenu: View {
    let part: WorkbenchPart
    let bench: Workbench

    var body: some View {
        Menu("Component Labels") {
            Toggle("Show Designation", isOn: visibility(\.showsDesignation))
            Toggle("Show Value", isOn: visibility(\.showsValue))
        }
    }

    private func visibility(_ field: WritableKeyPath<ComponentLabelVisibility, Bool>) -> Binding<Bool> {
        Binding(get: {
            part.labelVisibility[keyPath: field]
        }, set: { visible in
            guard var labels = bench.parts.first(where: { $0.id == part.id })?.labelVisibility else { return }
            labels[keyPath: field] = visible
            bench.setComponentLabelVisibility(labels, for: part.id)
        })
    }
}
