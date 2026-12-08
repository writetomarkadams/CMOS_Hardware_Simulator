final class CD4071: QuadLogicChip {
    init() {
        super.init(kind: .or)
    }
}

/// TI CD4071BE (PDIP-14), SCHS056D, functional diagram on page 1.
/// https://www.ti.com/lit/ds/symlink/cd4071b.pdf
final class CD4071B: QuadLogicChip {
    init() {
        super.init(kind: .or)
    }
}
