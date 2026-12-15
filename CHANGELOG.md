# Changelog

All notable changes to Earshot. The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/) and versions follow [Semantic Versioning](https://semver.org/).

## [Unreleased]

## [0.2.2] - 2026-12-14

### Fixed

- Whisper no longer fills silences with lines like "Thank you.": text over near-silent audio (a muted microphone, or the call while you speak) is dropped. Use **Transcribe again** to clean up existing meetings.

## [0.2.1] - 2026-12-12

### Added

- Transcribe a meeting again in another language from the **Transcribe again** menu.
- **Help** menu and meeting menu items to report a bug, a transcription problem or an idea on GitHub.
- **Switch to Mini Recorder** (toolbar button or **⇧⌘R**): closes the main window and keeps a small floating recorder; its expand button brings the main window back.
- Welcome window on first launch: asks for the microphone and meeting audio permissions together, downloads the transcription model, and gives a short tour with an optional sample meeting. **Help ▸ Welcome & Tour…** opens it again.
- **Settings ▸ Voices**: the voices Earshot recognizes. Rename one, merge two that are the same person, or forget one; renaming and merging also update every meeting where they appear.
- A confirmation after naming or merging a speaker.
- The app version shows at the bottom of the sidebar and in **Settings**.
- While recording with Auto-detect, Earshot listens to the first seconds of speech, switches live captions to that language and shows it; pick another from the same button and the transcript uses it too.

### Changed

- Echo cancellation from speakers is now a beta and off by default, also for existing installs: it could mute the call's sound. Turn it on in **Settings**, and report problems from there.

### Fixed

- Auto-detect now detects the spoken language; before, Spanish meetings came out translated to English.
- A second recording started in the same minute no longer overwrites the first one.
- Naming a speaker updates the transcript right away, instead of only after leaving and reopening the meeting.
- The main window no longer comes back blank after being closed and reopened (for example with **Open meeting** from the recorder).
- Dragging the mini recorder between displays no longer makes it jump away from the pointer.
- The transcription model is stored in Application Support, so macOS no longer asks for access to the Documents folder.

## [0.2.0] - 2026-12-11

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

[Unreleased]: https://github.com/isaacismaelx14/earshot/compare/v0.2.2...HEAD
[0.2.2]: https://github.com/isaacismaelx14/earshot/compare/v0.2.1...v0.2.2
[0.2.1]: https://github.com/isaacismaelx14/earshot/compare/v0.2.0...v0.2.1
[0.2.0]: https://github.com/isaacismaelx14/earshot/compare/v0.1.0...v0.2.0
[0.1.0]: https://github.com/isaacismaelx14/earshot/releases/tag/v0.1.0
