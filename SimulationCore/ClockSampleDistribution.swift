import Foundation

/// The stream identifies one lifetime of a resolved electrical island. Its
/// ordinal identifies an observation, independently of simulated time.
struct SharedClockSampleID: Equatable, Hashable {
    let stream: UUID
    let ordinal: UInt64
}

struct SharedClockSample: Equatable {
    let id: SharedClockSampleID
    let level: LogicState
    let driveObservations: [ObjectIdentifier: ClockDriveObservation]
}

/// Owns the latest immutable sample. Pins read it synchronously at evaluation
/// boundaries, so provisional resolutions and stale deliveries cannot replay.
final class ClockSampleStream {
    private let id = UUID()
    private(set) var sample: SharedClockSample?
    weak var distribution: ClockSampleDistribution?

    @discardableResult
    func observe(_ pin: Pin) -> SharedClockSample {
        let level = pin.state
        let observations = pin.clockDriveObservations
        if let sample, sample.level == level && sample.driveObservations == observations { return sample }

        let next = SharedClockSample(
            id: SharedClockSampleID(stream: id, ordinal: (sample?.id.ordinal ?? 0) + 1),
            level: level,
            driveObservations: observations
        )
        sample = next
        return next
    }

    func driverDidPublish(_ pin: Pin) {
        // Only the winning uncertain tier (or potential floating drivers)
        // can change the current observation without changing a drive symbol.
        if sample?.driveObservations[ObjectIdentifier(pin)] != nil {
            distribution?.hasPendingPublication = true
        }
    }
}

final class ClockSampleDistribution {
    private struct Island {
        let pins: [Pin]
        let receiver: Pin
        let stream: ClockSampleStream
    }

    private var islands: [Set<ObjectIdentifier>: Island]
    private(set) var needsTopology = true
    var hasPendingPublication = false

    init(preserving previous: ClockSampleDistribution? = nil) {
        islands = previous?.islands ?? [:]
    }

    func invalidateTopology() {
        needsTopology = true
    }

    func bind(_ groups: [[Pin]]) {
        var next: [Set<ObjectIdentifier>: Island] = [:]
        for pins in groups {
            guard let receiver = pins.first(where: \.tracksClockProvenance) else { continue }
            let key = Set(pins.map(ObjectIdentifier.init))
            let stream = islands[key]?.stream ?? ClockSampleStream()
            stream.distribution = self
            for pin in pins { pin.clockStream = stream }
            next[key] = Island(pins: pins, receiver: receiver, stream: stream)
        }

        for (key, island) in islands where next[key] == nil {
            for pin in island.pins where pin.clockStream === island.stream {
                pin.clockStream = nil
            }
        }
        islands = next
        needsTopology = false
    }

    func capture() {
        for island in islands.values {
            island.stream.observe(island.receiver)
        }
        hasPendingPublication = false
    }
}
