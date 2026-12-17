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

## One ring, one home device

**On firmware from 2026-12-01 the ring keeps two links: the iphone and a computer at once.** What you hold streams to whichever link claimed last, and back to the iphone when the claimer drops.

- **A Mac claims as it links.** Set `Museo.manager?.claimsAudioAs = .computer` before the ring links. The iphone leaves it nil: the ring streams to it whenever no computer has claimed.
- **`RingStatus.audioIsHere`** says where holds go: true here, false on the other link, nil until the ring says and on older firmware.
- **To take the holds back later,** set `claimsAudioAs` and call `claimAudio()`. Do it when the person asks, not on your own: a claim pulls the ring away from the device in use.
- **To give them back,** a Mac disconnects (`RingActions.disconnect()`), and the ring falls back to the iphone.

Two links cost the ring more standby power than one, so let go of the second link when it isn't in use.

**On older firmware, handoff isn't solved.** The ring holds one bluetooth link at a time, and the kit has no way to pass it from one device to the other on its own. So there:

- **Pick one home device** and keep the ring linked to it: the iphone or the Mac.
- **Bring in recordings on the device the ring is linked to.** Memory recordings wait on the ring and come in wherever it's linked next, so the library you keep is the one on that device. Syncing libraries between devices is up to your app; the kit doesn't do it.
- **To use the other device,** disconnect the ring on the first one (`RingActions.disconnect()`), then link it on the second (`RingActions.lookForIt()`).

What the kit does help with when a Mac and an iphone share one ring:
- `bringsInOnlyNewRecordings` (above) leaves the recordings from before this Mac on the ring for the iphone, and `RingActions.bringInEverything()` brings them in when asked.
- With the tidy on (`setAutoClear(true)`, below), each device deletes only the recordings it has saved, so neither takes what the other hasn't brought in. Whichever device saves a recording first takes it off the ring.

museo build's Mac app tries one more step, as an experiment: it lets the ring go when the Mac sleeps or locks, and keeps asking for it while it's away (`mac/Sources/MuseoMac/RingHandoff.swift`). It works when one device is clearly in use, but the two devices can still race for the ring. Leave it alone while `isRecordingOnRing && !isLive` (a memory recording) or `isFirmwareUpdating`, and never reconnect a ring the person disconnected by hand (`ring.status.userDisconnected`).

## Recordings on the ring

The ring keeps every memory recording until something deletes it, about 3 hours of room. Two ways to make room, the same on a Mac and an iphone:

- **One at a time, after they're saved** (the tidy): `RingActions.setAutoClear(true)`, or `Museo.start(clearsRingAfterSync: true)` for the first launch. After each sync, file list or save, each recording saved on this device leaves the ring by itself, oldest first. Recordings this device hasn't saved stay. Fewer files also keep the ring quick: at about 80 a double click took seconds to light amber. Off by default.
- **Everything at once:** `RingActions.clearStorage()` wipes every recording on the ring, saved or not. It can't be undone, so only behind a person's confirm ("clear the ring?"), never from code that runs on its own.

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
