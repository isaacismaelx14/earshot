# Changelog

All notable changes to Earshot. The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/) and versions follow [Semantic Versioning](https://semver.org/).

## [Unreleased]

### Added

- Automatic updates with Sparkle: Earshot checks GitHub releases, downloads new versions in the background and installs them when you quit, never during a recording.
- **Check for Updates…** in the app menu.

### Changed

- Releases are signed with a stable certificate, so macOS keeps the microphone and audio permissions across updates.

## [0.1.0] - 2026-12-11

First public release.

### Added

- Records the microphone and other apps' audio as two separate tracks.
- On-device transcription with Whisper (WhisperKit).
- Live captions while recording, on macOS 26 and later.
- Speaker labels with remembered voices; rename or merge speakers.
- Playback of any transcript line from the original audio.
- Automatic echo cancellation when the call plays on the Mac's speakers.
- Repair of recordings cut off by a crash or power loss.
- Menu bar app with a main window and a compact recorder window.
- The `meet` command line tool.

[Unreleased]: https://github.com/isaacismaelx14/earshot/compare/v0.2.0...HEAD
[0.2.0]: https://github.com/isaacismaelx14/earshot/compare/v0.1.0...v0.2.0
[0.1.0]: https://github.com/isaacismaelx14/earshot/releases/tag/v0.1.0
