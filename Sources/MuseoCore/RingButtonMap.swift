import Foundation

/// What a click gesture does on the ring (one action byte in the button map, Treaty `0x2B`).
public enum RingButtonAction: UInt8, CaseIterable, Sendable {
    /// Nothing on the ring, and no media key.
    case none = 0
    /// The play or pause media key.
    case playPause = 1
    /// The next track media key.
    case nextTrack = 2
    /// Start or stop a memory recording (amber light), like today's double click.
    case memory = 3
    /// Start or stop streaming (white light), like a hold that stays on after the click.
    /// It stops by itself after `RingButtonMap.streamMinutes`.
    case stream = 4
}

/// A click gesture the button map covers. The raw value is its slot in the map.
///
/// Hold (streaming), 6 clicks (forget) and 10 clicks (restart) are fixed in firmware and
/// never mappable.
public enum RingButtonGesture: Int, CaseIterable, Sendable {
    case click = 0
    case doubleClick = 1
    case tripleClick = 2
    case fourClicks = 3
    /// Mappable in firmware, but best left on `.none`: it sits next to 6 clicks (forget),
    /// so a miscounted press could land on it.
    case fiveClicks = 4

    /// How many clicks make the gesture.
    public var clicks: Int { rawValue + 1 }
}

/// The ring's button map, as it stores it (Treaty `0x2B` to set, `0x2C` to read, answered
/// by `0x2D`). Eight bytes on the wire:
///
///     [version] [stream minutes] [click] [double] [triple] [four] [five] [unused]
///
/// From firmware 20261118A (`app_led_ui_0.c`, `treaty_001_littlefs.c` of 2026-11-18). One map
/// on the ring for every phone and Mac; it survives a restart.
public struct RingButtonMap: Equatable, Sendable {
    /// The map's format version, as the ring stores it. The firmware doesn't check it.
    public var version: UInt8
    /// How long a click-started stream runs before it stops by itself, 1 to 30 minutes.
    public var streamMinutes: UInt8
    /// The six action bytes, raw, so a value this kit doesn't know survives a read and write.
    public var slots: [UInt8]

    public static let streamMinutesRange: ClosedRange<UInt8> = 1...30
    public static let wireLength = 8

    public init(version: UInt8 = 1, streamMinutes: UInt8 = 5, slots: [UInt8]) {
        self.version = version
        self.streamMinutes = streamMinutes
        var six = Array(slots.prefix(6))
        while six.count < 6 { six.append(0) }
        self.slots = six
    }

    /// What the ring did before the button map: click plays or pauses, double click records
    /// to memory, three clicks skip.
    public static let classic = RingButtonMap(slots: [
        RingButtonAction.playPause.rawValue,
        RingButtonAction.memory.rawValue,
        RingButtonAction.nextTrack.rawValue,
        0, 0, 0,
    ])

    /// The action for a gesture, or nil when the ring holds a value this kit doesn't know.
    public subscript(gesture: RingButtonGesture) -> RingButtonAction? {
        get { RingButtonAction(rawValue: slots[gesture.rawValue]) }
        set { slots[gesture.rawValue] = (newValue ?? .none).rawValue }
    }

    /// Why the ring would refuse this map, or nil when it's fine.
    public var problem: String? {
        guard Self.streamMinutesRange.contains(streamMinutes) else { return "stream minutes must be 1 to 30" }
        guard slots.prefix(5).allSatisfy({ RingButtonAction(rawValue: $0) != nil }) else { return "unknown action" }
        return nil
    }

    // MARK: - Wire

    /// Parses the ring's `0x2D` answer. Nil when it's short.
    init?(payload: Data) {
        let bytes = [UInt8](payload)
        guard bytes.count >= Self.wireLength else { return nil }
        self.init(version: bytes[0], streamMinutes: bytes[1], slots: Array(bytes[2..<8]))
    }

    var payload: Data {
        Data([version, streamMinutes] + slots)
    }

    /// The eight bytes as hex, for logs and consoles: "01 05 01 03 02 00 00 00".
    public var hex: String {
        payload.map { String(format: "%02X", $0) }.joined(separator: " ")
    }
}

/// How writing a button map went.
public enum RingButtonMapWrite: Equatable, Sendable {
    /// Saved, and the ring read back the same map.
    case saved(RingButtonMap)
    /// Not sent: the reason, in plain words.
    case refused(String)
    /// The ring said no, with its error code (`0x01` a bad value, `0x16` the save failed).
    case rejected(UInt8)
    /// The ring said yes, but read back a different map.
    case mismatch(RingButtonMap)
    /// No answer came.
    case timedOut
}

/// A button map write waiting on the ring's answer and the read back.
struct PendingButtonMapWrite {
    let map: RingButtonMap
    let completion: (RingButtonMapWrite) -> Void
    let timer: Timer
}

extension RingBLEManager {
    /// The first firmware with the button map: 1.73 (20261118A).
    static let buttonMapFirmware = (major: 1, minor: 73)

    /// Whether the ring's firmware has the button map: it is 1.73 or newer, or it has
    /// answered a read. False until the ring says its version.
    public var supportsButtonMap: Bool {
        if buttonMap != nil { return true }
        guard let parts = firmwareVersion?.split(separator: "."), parts.count == 2,
              let major = Int(parts[0]), let minor = Int(parts[1]) else { return false }
        return (major, minor) >= Self.buttonMapFirmware
    }

    /// Asks the ring for its button map (`0x2C`). It answers with `0x2D`, which lands in
    /// `buttonMap`. Older firmware doesn't answer, and `buttonMap` stays nil.
    public func requestButtonMap() {
        guard isProtocolReady else { return }
        send(.getButtonMap)
    }

    /// Writes `map` to the ring (`0x2B`), then reads it back (`0x2C`) to be sure it was saved.
    /// The ring's own "ok" can't be trusted alone: other commands answer on the same code.
    public func setButtonMap(_ map: RingButtonMap, completion: @escaping (RingButtonMapWrite) -> Void) {
        setButtonMap(map, waits: 12, completion: completion)
    }

    /// `waits`: how many more half seconds to wait for a delete in flight (the tidy's) to
    /// answer first, since both answer on `0xE0`.
    private func setButtonMap(_ map: RingButtonMap, waits: Int, completion: @escaping (RingButtonMapWrite) -> Void) {
        isButtonMapWriteQueued = false
        guard isProtocolReady else { completion(.refused("ring not connected")); return }
        guard supportsButtonMap else { completion(.refused("this firmware has no button map")); return }
        guard pendingButtonMapWrite == nil else { completion(.refused("a write is already waiting")); return }
        if let problem = map.problem { completion(.refused(problem)); return }
        if pendingDeletion != nil {
            guard waits > 0 else { completion(.refused("the ring is busy")); return }
            isButtonMapWriteQueued = true
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
                self?.setButtonMap(map, waits: waits - 1, completion: completion)
            }
            return
        }
        let timer = Timer.scheduledTimer(withTimeInterval: 4, repeats: false) { [weak self] _ in
            self?.finishButtonMapWrite(.timedOut)
        }
        pendingButtonMapWrite = PendingButtonMapWrite(map: map, completion: completion, timer: timer)
        print("[muse][buttons] writing \(map.hex) (0x2B)")
        send(.setButtonMap, payload: map.payload)
    }

    /// `0x2D`: the ring's map. Finishes a waiting write when there is one.
    func handleButtonMap(_ payload: Data) {
        guard let map = RingButtonMap(payload: payload) else {
            print("[muse][buttons] short map answer: \(payload.count) bytes")
            return
        }
        print("[muse][buttons] ring map \(map.hex)")
        if buttonMap != map { buttonMap = map }
        guard let pending = pendingButtonMapWrite else { return }
        finishButtonMapWrite(map == pending.map ? .saved(map) : .mismatch(map))
    }

    /// The ring's answer to a write (`0xE0`), when one is waiting. True when it was one.
    func handleButtonMapReply(_ code: UInt8) -> Bool {
        guard pendingButtonMapWrite != nil else { return false }
        if code == 0x00 {
            send(.getButtonMap)
        } else {
            finishButtonMapWrite(.rejected(code))
        }
        return true
    }

    func finishButtonMapWrite(_ result: RingButtonMapWrite) {
        guard let pending = pendingButtonMapWrite else { return }
        pending.timer.invalidate()
        pendingButtonMapWrite = nil
        print("[muse][buttons] write: \(result)")
        pending.completion(result)
    }
}
