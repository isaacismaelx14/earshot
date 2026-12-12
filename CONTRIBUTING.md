# Contributing to Earshot

Thanks for helping. Earshot is a small project: keep changes focused and the app calm, plain and private.

## Set up

```bash
swift build          # builds the library, the `meet` CLI and the app target
swift test           # runs the unit tests
./scripts/bundle-app.sh && open build/Earshot.app   # builds the app bundle
```

You need macOS 14.2 or later and Xcode or a Swift 6 toolchain. Live captions need macOS 26.

## Where things go

- `Sources/MeetingCore`: domain, ports and use cases. No frameworks, no I/O. Most logic and most tests live here.
- `Sources/MeetingAdapters`: everything that touches the system or a library (audio, WhisperKit, FluidAudio, files).
- `Sources/MeetApp` and `Sources/meet`: the app and the CLI. Keep them thin.

## Pull requests

- Write the test first when the change is logic. New behavior needs a test; bug fixes need a test that fails without the fix.
- Run `swift build` and `swift test` before you open the PR. Both must pass.
- Use conventional commits (`feat(app): ...`, `fix(audio): ...`) and keep each PR to one change.
- Comments in English, only where the reason is not obvious.
- Do not add dependencies without a clear need, and update `THIRD_PARTY_NOTICES.md` if you do. Models must have licenses that allow commercial use.
- Nothing may leave the Mac. Changes that send audio or text to a server will not be accepted.
- No personal data in the repository: no real recordings, names, emails or absolute paths. `scripts/make-demo.sh` makes synthetic demo meetings.

## Demo data and screenshots

```bash
swift build --product meet
scripts/make-demo.sh /path/to/demo-meetings
open build/Earshot.app --args -meetingsRoot /path/to/demo-meetings
```

## License

By contributing you agree that your work is released under the [MIT License](LICENSE).
