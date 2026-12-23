# Contributing to Loppy

Thank you for helping! You do not have to write code: a clear bug report or a better translation is just as useful.
Please be kind to each other; the short rules are in the [Code of Conduct](CODE_OF_CONDUCT.md).

## Report a bug

1. Check that you have the latest version and look through the [open issues](https://github.com/filiphajduch420/Loppy/issues).
2. Open a [new issue](https://github.com/filiphajduch420/Loppy/issues/new/choose) and pick **Bug report**. Say what you did, what
   happened and what you expected. One problem per issue.
3. **Look at your screenshots before you attach them.** Issues are public. Crop out names, messages and other windows, and attach a
   photo of your animal only if you are happy for everyone to see it.

Security problems: please follow [SECURITY.md](SECURITY.md) instead.

## Suggest something

Pick **Idea** and describe the problem you would like solved, not only the solution. For anything bigger than a small fix, open an
issue before you write code, so that your work is not wasted.

Loppy should stay small, native, calm and private. These will not be accepted: third-party libraries, analytics or accounts, sending
photos anywhere, network access other than the update check, and anything that costs noticeable battery.

## Make a change

1. Fork the repository and create a branch from `main`, for example `fix-dock-on-left`.
2. Build and try it:
   ```sh
   ./build.sh                  # build/Loppy.app
   scripts/check.sh            # everything that must pass; about a minute
   ```
3. To play around without touching your own pet, use another folder for the data:
   ```sh
   LOPPY_FOLDER=/tmp/loppy-test .build/release/Loppy
   ```
4. Commit in small steps with a short English message that says what changes ("Keep the cat on the Dock when it moves").
5. Open a pull request, fill in the short form and link the issue (`Fixes #12`). Draft pull requests are welcome.

A pull request can be merged when the automatic check is green, the change is described, and new behavior has a test. Reviews
may take a few days; this is a spare-time project.

### Code

- Swift 6, no warnings, no dependencies. Follow the style of the file you are in: small files, comments that say *why*.
- Logic goes into the library modules, where it can be tested. [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) shows what belongs where.
- Every loop in drawing code needs a fixed upper bound. Resting animals must not keep animations or timers running.
- For changes to movement or windows, compare `scripts/perf.sh` before and after and put the numbers into the pull request.
- Do not commit photos of real animals, homes or people. Tests draw their own pictures.

### Drawings

Everything is drawn in code, there are no image files. Look at all poses on light and dark backgrounds with

```sh
scripts/render.sh .build/release/Loppy --sheet poses.png --species cat
```

and attach the picture to the pull request.

### Translations

Texts are in `Resources/<language>.lproj/Localizable.strings`. To add a language, copy the folder `en.lproj`, translate the right-hand
side, add the language to `CFBundleLocalizations` in `Info.plist`, and run `scripts/check-l10n.sh`. Build sentences around the name
of the pet so that it never has to be inflected.

## Licence of contributions

By contributing you agree that your work is published under the [MIT License](LICENSE), and you confirm that you wrote it yourself or
have the right to submit it. Do not copy drawings, photos or code whose licence does not allow it, and do not draw characters that
belong to somebody else.
