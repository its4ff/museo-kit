# museo kit changelog

## 0.6.0

**Two links: the iphone and a computer at once** (firmware from 2026-12-01)
- `RingBLEManager.claimsAudioAs` (`.phone` or `.computer`): claim the ring's streamed audio as soon as the ring links, before the button map is read (Treaty `0x2F`, one byte role). Nil never claims, which is right for the iphone: the ring streams to it whenever no computer has claimed.
- The ring's claim note (`0x31`) lands in `audioIsHere` and `RingStatus.audioIsHere`: true when holds stream to this device. `claimAudio()` and `requestClaim()` (`0x30`) for apps that claim again later.
- On this firmware a computer's `0x2B` / `0x2C` read and write its own button map, in use while it has the claim. The iphone's map stays as it is.

## 0.5.1

**Clearer about sharing one ring** (docs only)
- `docs/mac.md` and the README say plainly that handoff between a Mac and an iphone isn't solved: keep the ring linked to one home device and bring recordings in there. museo build's `RingHandoff.swift` is marked as an experiment.
- Making room on the ring is written up for apps: the tidy (`setAutoClear`, one saved recording at a time) and `clearStorage` (everything, behind a confirm).
- `Museo.start(clearsRingAfterSync:)` says it turns the tidy on, not a wipe.

## 0.5.0

**Firmware 1.73** (11.18, `20261118A`)
- `Resources/MuseRing.zip` is the 1.73 image: MCUboot version 1.73.0+0, 436,068 bytes, the same `manifest.json` plus signed, encrypted image as before. The first firmware with the button map.
- `BundledFirmware.stamp` is `20261118`, so `BundledFirmware.version` says "11.18". `BundledFirmware.imageVersion` is "1.73", so a ring on 1.67 shows `firmwareIsBehind` until it takes the update.
- On a Mac, an update holds off idle sleep and App Nap until it settles (on an iphone it already kept the screen on and asked for background time).

**Guides for apps** (people and agents)
- `docs/buttons.md`: the button map, streams that stop by themselves, a picker for iphone and Mac.
- `docs/firmware.md`: firmware updates from an iphone or a Mac, one screen for both, one device at a time, shipping a new image.
- `docs/mac.md`: a Mac app on the kit: entitlements, sharing the ring with the iphone, the Mac's microphone as a hold.
- The README links them, and its install line says 0.5.0.

**The button map** (firmware 1.73, 20261118A)
- `RingButtonMap`, `RingButtonGesture` and `RingButtonAction`: what click, double click, three, four and five clicks do. Actions are nothing, play or pause, next track, memory, and stream (click to start, click to stop, stopping by itself after `streamMinutes`). Hold, 6 clicks and 10 clicks stay fixed in firmware.
- `RingBLEManager.buttonMap` is read once per connection on firmware 1.73 and up (Treaty `0x2C`, answered by `0x2D`). `requestButtonMap()` asks again.
- `RingBLEManager.setButtonMap(_:completion:)` writes it (`0x2B`), then reads it back, and says how it went (`RingButtonMapWrite`). Nothing in the kit writes it on its own.
- `supportsButtonMap` says whether the ring's firmware has it.
- `RingStatus.buttonMap` for views, `RingActions.setButtonMap` for the pick, and `RingActions.refresh` reads the map again.
- Not yet: the ring telling the app about each click (the firmware doesn't send it yet).
- A map write waits for a delete in flight to answer first (both answer on `0xE0`).

**Audio from elsewhere**
- `LiveAudioChunk(samples:)` is public, so an app can hand its own microphone (16 kHz mono 16-bit) to whatever reads `LiveAudio`, like a hold with no ring.

**Recordings leave the ring one at a time**
- `autoClearRingStorage` (`RingActions.setAutoClear`) no longer wipes the ring after a clean sync. Each recording saved on this device leaves the ring by itself (Treaty `0x1B`), oldest first, after a sync, a file list or a save. Recordings another device hasn't brought in stay. The rules are in `RingTidy.swift`.
- Why: the ring's file system slows with every file it holds. At about 80 files a double click took several seconds to light amber.
- Still off by default (`Museo.start(clearsRingAfterSync:)`). With two devices on one ring, whichever saves a recording first takes it off.
- After a pass that deleted something, the kit lists the ring again so the counts are right.

## 0.4.0

**museo kit on the mac**
- `Package.swift` lists macOS 26 beside iOS 26. AccessorySetupKit compiles in on iOS only (`ACCESSORY_SETUP`), so on a Mac `RingSetup` sets the ring up with the plain scan. `isEnabled` and `canRename` are false there.
- A Mac never sends the pairing ask (Treaty `0x19`). The bond only carries play and pause; asking interrupted transfers, and a Mac's bond could cost the iphone its own.

**Sync for a second device** (all off by default, so an iphone app works as before)
- `RingBLEManager.syncsNewestFirst`: the newest recording comes in first.
- `RingBLEManager.bringsInOnlyNewRecordings`: the first whole file list draws a line, and only recordings made after it come in. `bringInEverything()` brings in the ones from before, once. `olderRingFiles` lists them.
- `stopAfterCurrentRecording()`: the recording coming in finishes, the rest stay on the ring.
- `RingActions.bringInEverything` and `RingActions.stopSync` for the buttons.
- `RingStatus` adds `olderWaiting`, `waitingBytes`, `syncTotal`, `syncBytesLeft` and `transferRate`.

**Steadier file lists**
- List entries are counted by their place in the list, so two entries with the same name no longer leave a list looking unfinished.
- When the ring holds files but no entry has come, the kit waits, then asks again, in turn (a Mac often sees 5 s and more before the first one).

**One recording off the ring**
- `RingBLEManager.deleteRingFile(_:completion:)` (Treaty `0x1B`) deletes one recording instead of formatting them all. It refuses unless the recording, and every listed recording sharing its number, is saved on this device or empty, and says why (`deletionRefusal(for:)`). Nothing in the kit calls it on its own.

## 0.3.2

**Firmware 10.26** (`museo_20261026`)
- `Resources/MuseRing.zip` is the 10.26 image: MCUboot version 1.67.0+0, 435,236 bytes, the same `manifest.json` plus signed, encrypted image as before.
- `BundledFirmware.stamp` is `20261026`, so `BundledFirmware.version` says "10.26". `BundledFirmware.imageVersion` is "1.67", so a ring on 1.64 shows `firmwareIsBehind` until it takes the update.

## 0.3.1

**The battery percent is the ring's own reading**
- `RingStatus.battery` was rounded to 5% steps, so a ring at 87% read 85%. It now carries the ring's exact percent (clamped to 0-100), as muse OS and muse 54 show it.
- `RingStatus.quantized(battery:)` stays for icons that draw in steps; nothing in the kit calls it now.

## 0.3.0

**The kit reads the ring's firmware version**
- On every connect the kit asks the ring which firmware it runs (Treaty `0x0B`, answered by `0x0C`, two bytes, major then minor), as muse 54 does. `RingBLEManager.firmwareVersion` holds it, like "1.64", kept while the ring is away and cleared when it's forgotten. Logs `[muse][ble] ring runs firmware 1.64`.
- `RingStatus.firmwareVersion` carries it to screens.
- `BundledFirmware.imageVersion` is what the bundled image reports once it runs: "1.64" (its MCUboot `1.64.0+0`). Update it with the zip, next to `stamp`.
- `BundledFirmware.isNewer(than:)` compares number by number ("1.9" is older than "1.64"). Unknown is never older.
- `RingStatus.firmwareIsBehind`: the ring runs older firmware than the bundled image, and no update is running. It joins `accessibilityLabel` as "firmware update ready".
- New fixture `RingStatus.updateReady` (linked, on 1.62). `.linked` now reports the bundled version.
- Not yet: the updater still sends the image to a ring that already runs it, or a newer one (`proposals/KIT-1.2.md`, item 2).

## 0.2.3

**Fix: firmware updates sent several times slower than muse OS**
- Nordic's library opens its own bluetooth central for SMP. Its first state is often "not ready", so the upload's request for the ring's buffer size failed, and the library quietly fell back to defaults: one small packet per round trip. On a ring, 7% took about as long as a whole muse OS update.
- The updater now asks the ring for its SMP parameters until that central is up and the ring answers (up to 8 tries, 250 ms apart), as muse OS does, then starts. It also sets the upload's reassembly buffer from the ring's answer, so big writes go even if the library's own request misses.
- Logs `[museo][fw] smp probe N: …` for each try.

## 0.2.2

**Setup finds both ring names again**
- The setup sheet matches "Muse" (`RingSetup.ringNameMatch`), so it lists `Museo_47cf` (firmware 10.14 and later) and `Muse_47cf` (earlier firmware), as muse 54 does. 0.2.0 matched "Museo" only.
- Apps list `Muse` in `NSAccessorySetupBluetoothNames`.
- The plain scan picks rings with "Muse" in the name. `RingStatus.advertisedName` takes names starting `Museo_` or `Muse_`.

## 0.2.1

**Firmware updates: time left, and the screen stays on**
- `RingFirmwareUpdater.estimatedFinishAt`: when the whole update should be done, sending through restart. It starts from this phone's last update speed (about 28 KB/s the first time), follows the measured speed while sending, and only creeps later a little at a time, so a countdown never jumps back. Nil when idle or settled. Ported from muse OS.
- The screen stays on while an update runs (`isIdleTimerDisabled`), so a phone that would lock mid-send doesn't suspend the app before the ring has the whole image.

## 0.2.0

**Firmware 10.14** (`museo_20261014A`)
- `Resources/MuseRing.zip` is the 10.14 image: MCUboot version 1.64.0+0, 434,500 bytes, the same `manifest.json` plus signed, encrypted image as before. `BundledFirmware.stamp` is `20261014`, so `BundledFirmware.version` says "10.14".
- From this image on, the ring advertises `Museo_47cf` instead of `Muse_47cf`.

**Only museo rings are set up**
- The setup sheet always matches the name `Museo` (`RingSetup.ringNameMatch`) with service `0004`. It no longer drops the name filter after an empty sheet, so a ring on older firmware never shows.
- Apps list `Museo` in `NSAccessorySetupBluetoothNames` (it was `Muse_`). iOS refuses the sheet when the two don't match.
- Without AccessorySetupKit, the plain scan picks only rings with `Museo` in the name.
- A ring that was set up before keeps linking (iOS reconnects it by id, not by name), so it can take the 10.14 update. `RingStatus.advertisedName` shows both `Museo_47cf` and `Muse_47cf`.

## 0.1.0

The ring kit leaves the muse build repo and becomes its own package.

**Layout**
- `MuseoCore`: the original ring kit (`RingBLEManager`, Treaty, Opus, offline sync), compiled as before (Swift 5 mode, no default actor).
- `MuseoKit`: what apps use.
  - `Museo.start(name:clearsRingAfterSync:)`
  - `Museo.onCapture`: save first, then the ring retires its copy.
  - `Museo.onEvent` / `Museo.events()`: any number of listeners. The kit owns the manager's single-slot callbacks.
  - `RingModel.status`, `RingActions`, `RingSetup` (AccessorySetupKit), and `RingFirmwareUpdater` with the firmware zip bundled.
- Apps import `MuseoKit` only; it re-exports the core types it hands out.
- The capture hand-off is in the kit:
  - the import ledger (`Application Support/MuseoKit/imported-keys.json`)
  - dropping presses under 1 s
  - handing known files back to the manager before a sync
- Recording is always 24 kbps. There is no setting for it.

**The ring's recording settings reply is read now** (`0x1E`)
- The ring answers `0x1C` with `0x1E`, which the kit dropped before (an unknown command). It's parsed now, so the once-per-connection bitrate check finally runs, and `RingBLEManager.recordingSound` shows the stored noise reduction and AGC values for tools like a console.
- **Noise reduction stays at 0.** A ring that reports another level is set back to 0 once per connection (`0x1D` with 24 kbps, 0, and the ring's own AGC byte unchanged). In testing on 2026-10-14, levels 0, 1 and 2 and AGC values from 50 to 255 changed nothing measurable: the same noise in the pauses (about −60 dB), the same hiss above 3 kHz, no gain. Apps get no setter.

**Setup sheet picture.** `MuseRingAccessory` is the ring render in its natural finish (from the render studio's setup export, 180 by 120 points at @1x to @3x) instead of a drawn circle. A ring set up before may keep the old picture in Settings until it's set up again.

**Live audio: words while you speak** (`Museo.liveAudio()`)
- A hold's audio as it arrives: `.began(Date)`, then `.samples(LiveAudioChunk)` (16 kHz mono 16-bit, about every 100 ms), then `.ended`. `chunk.buffer()` makes an `AVAudioPCMBuffer` for a recognizer.
- `LiveOpusStream` (MuseoCore) cuts frames the way a finished capture does (marker-led 24 kbps CBR frames, the 4-byte stream header stripped), but only from bytes not yet used, and decodes them with one converter for the whole hold. A long hold costs the same per notification as a short one.
- The manager's audio tap is `package` now, and only on while a `liveAudio()` stream is open. Decoding runs on its own queue.
- Verified on macOS: decoded in pieces of 1, 6 and 100 frames, the samples match the whole-capture decoder exactly; frames are all found in order, and one lost notification loses only its own frames. **Still to check with a ring.**
- The finished capture is untouched: it still decodes from all of its notifications and reaches `onCapture` as before.

**Fix: recordings of about 10 s hung the decoder forever** (`OpusWavDecoder.decodeBatch`).
- Apple's Opus decoder can spin forever when handed about 1,000 packets in one buffer. In a desktop test, 993 to 1,008 packets hung and 992 and 1,009 decoded.
- That wedged the decode queue. Offline sync stopped for good (the same file came back each launch and hung again), and live takes were lost for the rest of the session.
- The decoder now keeps one converter for the whole recording and feeds it 100 packets at a time, as museum's `MuseumRingDecoder` does since 2026-10-07.
- Verified on macOS: 993, 1,000, 1,008 and 4,000 packets decode in milliseconds where the old code hung at 993. **Still to check on an iPhone.**

**Safety fixes from review**
- The import ledger keys recordings by the ring's wall clock, not seconds since 1970 read in the iphone's time zone. A trip across time zones no longer brings deleted muses back or re-downloads the ring.
- A live capture the app couldn't save (`onCapture` returned false) is kept and offered again, since the ring has no copy of it.
- The import ledger never replaces itself with a partial one: when its file is there but can't be read yet (the ring woke the app before the iphone was first unlocked), it reads it again on the next use and merges what it learned meanwhile.
- Auto clear ("clear the ring once they're safe") no longer wipes a file that couldn't be decoded.
- A memory recording with no date from the ring gets the ring's file name in its own, so two decoded in the same second can't share one.
- `markOfflineSynced`, `drainCaptures` and the manager's `on…` callbacks are `package`: an app can't retire a ring copy without a save, or take a capture before `Museo.onCapture` sees it.
- The kit's copy says click, not tap ("click it to wake it").

**Battery and slow links (from the muse OS handoff, 10-09)**
- A recording that stops while the ring reports no files no longer triggers a file list (each list wakes the ring's fast link).
- The first list reply waits 4 s (was 2.5 s) and a download stall 3 s (was 1.5 s): right after a reconnect the ring needs about 4.5 s to get back to its fast link, and the old timers stalled healthy downloads into partial ones.

**Known, for the kit owner**
- `disconnect()` sends stop recording (`0x17 00`), so tapping disconnect ends a memory recording.
- The bundled firmware (9.06, `20260906`) is older than the build the 10-05 ring tests ran (`20260919B`, reports 1.62). The kit can't read the ring's version yet, so "update" may install an older image.
- Offline sync hardening from museum is not ported yet:
  - longer idle timeouts in the background
  - end-gap repair
  - file ids that include the timestamp
  - CRC and file-list retries
  - the UTC ring clock
- One-click and three-click are media keys handled by iOS. The key map commands (`0x1F` / `0x20`) exist, but what their byte values mean is undocumented.
