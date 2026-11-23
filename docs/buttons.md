# the button map

From firmware 1.73 (20261118A) the ring lets an app choose what each click does. This page is for anyone, person or agent, adding that to an iphone or Mac app on MuseoKit. museo build's Mac app (`mac/Sources/MuseoMac/RingButtonsSection.swift`) is a whole working example.

## What the ring does

| On the ring | What it does | Mappable |
|---|---|---|
| hold | streams while held, sends on let go (white light) | no, always streams |
| click | your pick (classic: play or pause) | yes |
| double click | your pick (classic: memory, amber light) | yes |
| three clicks | your pick (classic: next track) | yes |
| four clicks | your pick (classic: nothing) | yes |
| five clicks | your pick, best left on nothing | yes, but don't offer it |
| six clicks | forget (unpair) | no |
| ten clicks | restart | no |

The actions a click can take (`RingButtonAction`):

| Action | What it does |
|---|---|
| `.none` | nothing, and no media key |
| `.playPause` | the play or pause media key |
| `.nextTrack` | the next track media key |
| `.memory` | starts or stops a memory recording (amber), the same as the classic double click |
| `.stream` | starts or stops a stream (white). A click starts it, a click stops it, and it **stops by itself after `streamMinutes`** (1 to 30; a map the kit makes starts at 5) |

- **One map per ring.** It lives on the ring and survives a restart, so every phone and Mac that links to it sees the same map. Write it only from a person's pick.
- **Five clicks** sits next to six (forget), so a miscounted press could land on it. Keep it on `.none` and leave it out of your picker.
- **The ring doesn't say which click it was.** Your app sees the result (a stream starting, a memory recording, a media key), not the click itself.

## Streams started with a click

A stream started with a click arrives exactly like a hold: `.liveStarted`, the audio through `Museo.liveAudio()`, then `.liveEnded` and the finished recording through `Museo.onCapture` with `capture.source == .stream`. Your pipeline needs nothing new.

The difference is how it ends. A hold ends when the finger lets go. A click-started stream ends on the next click, or **by itself** once `streamMinutes` pass: the ring closes the stream, the kit sees the audio stop, and you get `.liveEnded` and the capture as usual. Nothing in the app has to time it or stop it.

What to show:
- While `ring.status.isLive`, show it streaming, as for a hold.
- If any gesture is mapped to `.stream`, show the minutes next to it ("a stream stops after 5 min") so the person knows it will end on its own.
- A stream needs the phone or Mac in range (about 10 ft, 3 m). Out of range, the ring can't stream; memory always works.

## Reading the map

The kit reads the map once per connection, on firmware 1.73 and up. Views read it from `RingStatus`:

```swift
import MuseoKit
import SwiftUI

struct ClicksLine: View {
    @Environment(RingModel.self) private var ring

    var body: some View {
        if let map = ring.status.buttonMap {             // nil on older firmware, or before it answers
            Text("double click: \(map[.doubleClick].map(String.init(describing:)) ?? "unknown")")
        } else if ring.status.firmwareIsBehind {
            Text("update the ring to choose your clicks")   // older firmware has no map
        }
    }
}
```

- `ring.status.buttonMap` is nil until the ring answers, and always nil on firmware before 1.73. Show the picker only when it's there.
- `map[gesture]` is a `RingButtonAction?`: nil when the ring holds a value this kit doesn't know. Show it as unknown and keep it: `slots` carries raw bytes, so a read then write never loses one.
- `map.streamMinutes` is the stream's limit. `RingButtonMap.streamMinutesRange` is 1...30.
- `RingButtonMap.classic` is what the ring did before the map: click plays or pauses, double click records to memory, three clicks skip. Offer it as "back to the usual".
- `RingActions.refresh()` reads the map again (a ring sheet calls it on appear).

## Writing the map

Change one gesture and write the whole map. `RingActions.setButtonMap` writes it, reads it back, and tells you how it went.

```swift
let actions = RingActions.live(openFirmware: {})

func pick(_ action: RingButtonAction, for gesture: RingButtonGesture, in map: RingButtonMap) {
    var next = map
    next[gesture] = action
    actions.setButtonMap(next) { result in
        switch result {
        case .saved:                 note = "saved on the ring."
        case .refused(let reason):   note = "not saved: \(reason)."           // not linked, older firmware, a bad value, busy
        case .rejected(let code):    note = String(format: "the ring said no (0x%02X).", code)
        case .mismatch:              note = "the ring kept something else. try again."
        case .timedOut:              note = "the ring didn't answer. try again."
        }
    }
}
```

- The completion runs on the main actor, once.
- Only one write at a time: disable the picker while one is out (`.refused("a write is already waiting")` otherwise).
- The kit checks the map first (`map.problem`): minutes out of 1 to 30, or an action it doesn't know, is refused before it's sent.
- A write waits a moment if the kit is deleting a recording from the ring, since both answer on the same code.
- When the write lands, `ring.status.buttonMap` updates too, so a view that reads it redraws by itself.

## A picker, start to finish

The Mac app's whole section, trimmed. It works the same in an iphone `Form` with `Picker`s.

```swift
struct RingButtonsSection: View {
    let ring: RingStatus
    let actions: RingActions
    @State private var note: String?
    @State private var isWriting = false

    private static let gestures: [RingButtonGesture] = [.click, .doubleClick, .tripleClick, .fourClicks]
    private static let minutes: [UInt8] = [1, 2, 5, 10, 15, 30]

    var body: some View {
        if let map = ring.buttonMap {
            VStack(alignment: .leading) {
                ForEach(Self.gestures, id: \.self) { gesture in
                    Picker(Self.name(gesture), selection: Binding(
                        get: { map[gesture] ?? .none },
                        set: { var next = map; next[gesture] = $0; write(next) }
                    )) {
                        ForEach(RingButtonAction.allCases, id: \.self) { Text(Self.name($0)).tag($0) }
                    }
                }
                if Self.gestures.contains(where: { map[$0] == .stream }) {
                    Picker("a stream stops after", selection: Binding(
                        get: { map.streamMinutes },
                        set: { var next = map; next.streamMinutes = $0; write(next) }
                    )) {
                        ForEach(Self.minutes, id: \.self) { Text("\($0) min").tag($0) }
                    }
                }
                Text(note ?? "hold always streams.")
            }
            .disabled(isWriting)
        }
    }

    private func write(_ map: RingButtonMap) {
        isWriting = true
        note = "saving to the ring…"
        actions.setButtonMap(map) { result in
            isWriting = false
            note = switch result {
            case .saved: "saved on the ring."
            case .refused(let reason): "not saved: \(reason)."
            case .rejected(let code): String(format: "the ring said no (0x%02X).", code)
            case .mismatch: "the ring kept something else. try again."
            case .timedOut: "the ring didn't answer. try again."
            }
        }
    }

    private static func name(_ gesture: RingButtonGesture) -> String {
        switch gesture {
        case .click: "click"
        case .doubleClick: "double click"
        case .tripleClick: "three clicks"
        case .fourClicks: "four clicks"
        case .fiveClicks: "five clicks"
        }
    }

    private static func name(_ action: RingButtonAction) -> String {
        switch action {
        case .none: "nothing"
        case .playPause: "play or pause"
        case .nextTrack: "next track"
        case .memory: "memory"
        case .stream: "stream"
        }
    }
}
```

Use it with `RingButtonsSection(ring: ringModel.status, actions: .live(openFirmware: {}))`, and in previews with `RingActions.preview`, whose `setButtonMap` answers `.refused("no ring")`.

## Lower down

`Museo.manager` (`RingBLEManager`) has the same as plain calls, for consoles and tools, never screens: `buttonMap`, `supportsButtonMap`, `requestButtonMap()`, `setButtonMap(_:completion:)`. The bytes on the wire are in `Sources/MuseoCore/RingButtonMap.swift`.
