# How Loppy is built

Swift 6, SwiftPM, no dependencies. Six modules, so that most of the app can be tested without a screen:

| Module | What it does | Knows about |
|---|---|---|
| `PetCore` | Appearance, behavior planner (`PetBrain`), survival (`Life`), saving (`PetStore`) | nothing else, no AppKit |
| `PetArt` | Draws cats, dogs and rabbits and moves them (`PetLayer`) | `PetCore` |
| `PetPhoto` | Reads colors, markings and body type from photos with Vision | `PetCore` |
| `PetDesktop` | Transparent window, Dock, mouse, bowls, hiding (`PetController`) | `PetCore`, `PetArt` |
| `PetUpdate` | Asks GitHub for a new version, checks it and swaps the app; the only network code (`Downloads.swift`) | nothing else |
| `Loppy` | Menu bar, wizard, settings, when to update | all of them |

## Ideas worth knowing

**One step at a time.** `PetBrain` plans one step (a hop, a walk, a rest). The whole step is handed to Core Animation as keyframes,
so the process sleeps until it is over. No code runs per frame.

**A still window.** The animal's layers move inside a transparent strip that does not move itself. Moving a window costs about ten
times as much. Clicks go through the strip; only a small invisible panel at the animal takes them.

**Window levels.** On the ground the animal is just below ordinary windows (level −1), so they cover it. On the Dock and while it is
carried it is exactly at the Dock's level. Never between the Dock's level and the menus' level: other programs take such windows for
open menus.

**Drawing.** Every animal is a set of parts with joints. A part is painted once per look into a bitmap; poses only change transforms.
Sizes are in rig units with the feet at the origin; everything outside `PetArt` goes through `PetShape`.

**Survival time** counts only while the Mac is awake and unlocked (`ActiveClock`). `Life` gives the same result however the time is
split up.

**Several animals.** `AppModel` holds what they share (time, pause, hiding), a `Companion` is one of them: its file, its figure and its
life. Each has a numbered folder (`pets/1/pet.json`), a window and a planner of its own, so one never breaks another. They know of each
other only so much that they do not settle down on top of each other, and that two can meet.

**Playing.** `PetBrain` has a queue of errands: go somewhere, then do a few things there. A `Game` (ball, treat) and a `Meeting` (two
animals) in `Play.swift` only add the next errands when the queue is empty. Anything the owner does ends them at once (`stopPlay`).

**Accessories** are parts like any other (`Wear`). What is saved is the owner's choice (`Outfit`); the hat for a special day (`Feast`) is
only added when the animal is shown.

**Saved files are never thrown away.** A file that cannot be understood is set aside, one from a newer version is left alone.

**Updates.** A release is accepted only with the owner's Ed25519 signature over the whole disk image; the public key is in
`UpdateSource.swift`. Nothing in the image is run. Old and new app change places in one renaming, when the owner is away.

## Tools

| Command | What for |
|---|---|
| `scripts/check.sh` | Build without warnings, tests, translations, pose sheets, no unexpected network code |
| `scripts/release.sh 0.2.0` | Everything for a release into `dist/`; needs the owner's signing key |
| `scripts/perf.sh` | CPU and memory of all species, about a minute; shows animals on your desktop |
| `scripts/render.sh .build/release/Loppy --sheet out.png --species dog` | All poses in one picture |
| `… --wardrobe out.png`, `… --habits out.png` | Accessories, and the poses for habits and playing |
| `… --portraits out.png`, `… --ui out.png` | Sample coats, all windows |
| `… --analyze photo.jpg --species cat --out out.png` | What the photo analysis sees |
| `.build/release/Loppy --demo normal --species cat --seconds 20` | An animal without the app around it |
