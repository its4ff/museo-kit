# a Mac app on the kit

MuseoKit builds for macOS 26 as it does for iOS 26. This page is what a Mac app needs beyond the README, learned building museo build's menu bar app (`mac/` in its repo, where every piece below runs).

## Start

Once, at launch (`applicationDidFinishLaunching`), before anything reads the ring:

```swift
import MuseoKit

let ring = Museo.start(name: "museo")
ring.syncsNewestFirst = true            // a fresh memory recording lands in seconds, older ones follow
ring.bringsInOnlyNewRecordings = true   // the iphone already has the ones from before this Mac
RingActions.live(openFirmware: {}).setAutoSync(false)   // optional: bring recordings in only when asked
```

- **Setup is a plain bluetooth scan.** There's no accessory sheet on a Mac. `RingActions.setUp()` finds the closest ring with "Muse" in its name. `RingSetup.isEnabled` and `canRename` are false.
- **The kit never asks a Mac to pair** (Treaty `0x19`). macOS keeps its own pairing for the ring's media keys (click to play or pause); unpairing happens in System Settings › Bluetooth.
- **Auto sync off** is a choice: a transfer ties up the ring, and on a Mac's slower link a hold would wait behind it. `RingActions.syncNow()` and `bringInEverything()` bring recordings in when the person asks.

Entitlements and Info.plist:

```xml
<!-- museo.entitlements: the hardened runtime blocks bluetooth unless the app says it uses it -->
<key>com.apple.security.device.bluetooth</key><true/>
<!-- only if you use the Mac's microphone (below) -->
<key>com.apple.security.device.audio-input</key><true/>

<!-- Info.plist -->
<key>NSBluetoothAlwaysUsageDescription</key>
<string>museo uses bluetooth to link your ring.</string>
<key>NSMicrophoneUsageDescription</key>
<string>museo hears this mac's microphone while you hold a key.</string>
```

## Sharing one ring with the iphone

The ring holds one link at a time. On a Mac that lives beside an iphone, borrow it:

- **While the ring is set up and away,** ask for it every few seconds (`RingActions.lookForIt()`), so it links moments after the iphone lets it go.
- **When the Mac sleeps or its screen locks,** let it go (`RingActions.disconnect()`), so the iphone has it back without a tap. Leave it alone while `isRecordingOnRing && !isLive` (a memory recording) or `isFirmwareUpdating`.
- **A ring the person disconnected by hand stays disconnected.** `ring.status.userDisconnected` says so; only reconnect what your app let go itself.

museo build's `mac/Sources/MuseoMac/RingHandoff.swift` is the whole thing in 100 lines.

## Holds, streams and the button map

- **A hold** streams to whichever device holds the link, through `Museo.liveAudio()` and `Museo.onCapture`, the same on a Mac as on an iphone.
- **The button map** (firmware 1.73) can put a stream on a click that stops by itself after a few minutes, and memory on any click. A Mac app picks the map the same way an iphone does: `docs/buttons.md`. The map lives on the ring, so a pick on the Mac is the map on the iphone too.
- **A click-started stream** comes in as `.liveStarted`, audio, `.liveEnded` and a capture, like a hold, and ends on the next click or when its minutes are up. Nothing in the app times it.

## The Mac's own microphone as a hold

`LiveAudioChunk(samples:)` is public, so audio from anywhere in the ring's format (16 kHz mono 16-bit) can go down the same path as a hold: a key held on the keyboard, for when the ring isn't on you. Convert with `AVAudioConverter` to `LiveAudioChunk.format()` and hand each piece to whatever reads your hold audio. museo build's `MicHold.swift` and `TalkKey.swift` do it with right option.

## Firmware

`Museo.firmware.start()` works on a Mac too, and holds off sleep while it runs. `docs/firmware.md` has the screen and the one-device-at-a-time rule.

## Rules, the same as on an iphone

- The ring is sealed: `import MuseoKit` only. No `CoreBluetooth` in the app, no `RingBLEManager` of your own, no Treaty frames.
- Return true from `Museo.onCapture` only once the recording is on disk.
- One ring app per device. Two copies of the same app on one Mac (a release and a dev build) share the ring and the library: quit the other one at launch, or give the dev build its own bundle id.
- Recording is always 24 kbps.
