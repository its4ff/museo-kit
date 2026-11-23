# firmware updates

The kit carries the ring's newest firmware inside it (`Sources/MuseoKit/Resources/MuseRing.zip`) and sends it over bluetooth, from an iphone or a Mac, with the same call. An app adds a button and a progress line; the kit does the rest. This page is for anyone, person or agent, adding that to an app.

**Bundled now:** firmware 11.18 (`BundledFirmware.version`), which the ring reports as **1.73** (`BundledFirmware.imageVersion`). It adds the button map (`docs/buttons.md`).

## The whole flow

1. The ring is set up and linked, and says its version (`ring.status.firmwareVersion`, like "1.67").
2. `ring.status.firmwareIsBehind` turns true: the ring runs older firmware than the kit carries.
3. The person taps update. The app calls `Museo.firmware.start()`.
4. The kit drops its own link, opens the ring's update channel (MCUboot over SMP, Nordic's library), sends the image, confirms it, and restarts the ring. About 20 to 40 seconds.
5. The ring comes back, the kit links again by itself, reads the new version, and `firmwareIsBehind` goes false.

While it runs, `ring.status.isFirmwareUpdating` is true: syncing and streaming wait, and nothing else should ask for the ring.

## The updater

`Museo.firmware` is one `RingFirmwareUpdater`, an `ObservableObject`. Watch it with `@ObservedObject`.

| Property | What it says |
|---|---|
| `phase` | `.idle`, `.preparing`, `.sending(progress:)` (0 to 1), `.confirming`, `.resetting`, `.success`, `.failed(String)` |
| `phase.isBusy` | an update is running |
| `status` | a short lowercase line for the screen: "bring the ring close", "checking the ring", "sending firmware", "confirming image", "restarting ring", "firmware updated" |
| `estimatedFinishAt` | when it should be done, for a countdown. Learns this device's speed after the first update. Nil when idle |

| Call | What it does |
|---|---|
| `start()` | sends the bundled image. Does nothing while busy. Fails with "link your ring first" when no ring is set up |
| `resetIfSettled()` | back to `.idle` after success or a failure, for a screen that closes or retries |

| `BundledFirmware` | |
|---|---|
| `version` | the firmware's name, from its build date: "11.18" |
| `imageVersion` | what the ring reports once it runs it: "1.73" |
| `stamp` | the build date, yyyyMMdd: "20261118" |
| `isNewer(than:)` | whether the bundled image is newer than a version the ring reports |

## A firmware screen, iphone and Mac

No UIKit or AppKit in it, so one view serves both.

```swift
import MuseoKit
import SwiftUI

struct FirmwareView: View {
    @Environment(RingModel.self) private var ring
    @ObservedObject private var updater = Museo.firmware

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("firmware.")
            Text(versionLine)

            switch updater.phase {
            case .idle:
                if ring.status.firmwareIsBehind {
                    Button("update to \(BundledFirmware.version)") { updater.start() }
                        .disabled(!ring.status.isLinked)
                    Text("keep the ring close and on its charger if you can.")
                } else {
                    Text("up to date.")
                }
            case .sending(let progress):
                ProgressView(value: progress)
                Text(updater.status)
                if let end = updater.estimatedFinishAt {
                    Text(end, style: .timer)   // or your own "about 20 s left"
                }
            case .preparing, .confirming, .resetting:
                ProgressView()
                Text(updater.status)
            case .success:
                Text("updated. the ring is back in a moment.")
                Button("done") { updater.resetIfSettled() }
            case .failed(let why):
                Text("didn't update: \(why)")
                Button("try again") { updater.resetIfSettled(); updater.start() }
            }
        }
        .interactiveDismissDisabled(updater.phase.isBusy)   // iphone sheets: don't swipe away mid-send
    }

    private var versionLine: String {
        let now = ring.status.firmwareVersion ?? "unknown"
        return "the ring runs \(now) · this app carries \(BundledFirmware.imageVersion)"
    }
}
```

- Show a dot or a line wherever the ring lives (a ring icon, a menu bar item) while `ring.status.firmwareIsBehind`. `ring.status.accessibilityLabel` already says "firmware update ready".
- `RingActions.live(openFirmware:)` takes the closure that opens this screen, so ring sheets can link to it.
- A failure is safe: the ring keeps running its old firmware until a new image is confirmed. Retry from the same screen.

## On an iphone

- The kit keeps the screen awake and asks iOS for background time while it sends, so a phone that locks mid-update finishes.
- Nothing extra in Info.plist beyond what the kit already needs (`README.md`, App setup).

## On a Mac

- The same `Museo.firmware.start()`. The kit holds off idle sleep and App Nap until the update settles.
- A sandboxed or hardened app needs `com.apple.security.device.bluetooth` in its entitlements, and `NSBluetoothAlwaysUsageDescription` in Info.plist, as for everything else on the ring.
- If your app lets the ring go when the Mac sleeps or locks (museo build's `RingHandoff.swift` does, so the iphone gets it back), skip that while `ring.status.isFirmwareUpdating`.

## One device at a time

The ring holds one bluetooth link. The kit drops its own link to open the update channel, and if another device grabs the ring in that gap, the update can't connect ("couldn't find the ring").

- **Updating from a Mac with the iphone nearby:** quit the iphone app, or turn its bluetooth off, for the minute it takes.
- **Updating from the iphone with a Mac app nearby:** disconnect the ring in the Mac app first, or quit it.
- Apps can say this on the firmware screen: "your other devices let go of the ring for a minute."

## Shipping a newer image (kit maintainers)

1. Drop the new zip in as `Sources/MuseoKit/Resources/MuseRing.zip`. It holds `manifest.json` and `MuseRing.signed.encrypted.bin` at the top level.
2. Set `BundledFirmware.stamp` to the manifest's `time` as yyyyMMdd, and `BundledFirmware.imageVersion` to its `version_MCUBOOT` major and minor (`1.73.0+0` is "1.73").
3. Update the firmware lines in this page, the README and `CHANGELOG.md`.
4. Tag a minor version (a new image is a minor bump), and pin apps to it. Apps carry the image they were built with, so people get it once the app they use updates.
