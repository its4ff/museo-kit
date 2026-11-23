# museo kit, for agents

You're most likely building an app on this kit, not changing it. Read in this order:

1. `README.md`: what an app gets (`Museo.start`, `onCapture`, `onEvent`, `liveAudio`, `RingModel.status`, `RingActions`, `Museo.firmware`), install, Info.plist, the rules.
2. The guide for what you're adding:
   - `docs/buttons.md`: what each click does (firmware 1.73), streams that stop by themselves, a picker
   - `docs/firmware.md`: updating the ring from an iphone or a Mac
   - `docs/mac.md`: a Mac app on the kit
3. `CHANGELOG.md`: what changed in the version you pin.

## Rules for apps

- `import MuseoKit` is the only way in. No `CoreBluetooth`, no `RingBLEManager` of your own, no Treaty frames, never the manager's `on…` callbacks. Need something the kit doesn't do? Say so and stop: it's a kit change.
- Return true from `Museo.onCapture` only once the recording is saved. Never clear the ring from code that runs on its own.
- Write the button map only from a person's pick.
- Recording is always 24 kbps. There's no setting.
- Screens read `RingModel.status`, never `Museo.manager`.
- Pin an exact version: any 0.x release can change the API.

## Changing the kit itself

Only in this repo, with a reason. New public API or a new firmware image is a minor version, a fix is a patch, and every change goes in `CHANGELOG.md`. A new firmware image: `docs/firmware.md`, "shipping a newer image".
