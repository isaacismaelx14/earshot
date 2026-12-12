<p align="center">
  <img src="docs/images/banner.png" alt="Earshot: Hear it. Read it. Keep it on your Mac." width="720">
</p>

<p align="center">
  <a href="https://github.com/isaacismaelx14/earshot/releases/latest"><img src="https://img.shields.io/github/v/release/isaacismaelx14/earshot?label=download&color=4B86C9" alt="Latest release"></a>
  <a href="https://github.com/isaacismaelx14/earshot/actions/workflows/ci.yml"><img src="https://github.com/isaacismaelx14/earshot/actions/workflows/ci.yml/badge.svg" alt="CI"></a>
  <img src="https://img.shields.io/badge/macOS-14.2%2B-black?logo=apple" alt="macOS 14.2+">
  <img src="https://img.shields.io/badge/Swift-6-F05138?logo=swift&logoColor=white" alt="Swift 6">
  <a href="LICENSE"><img src="https://img.shields.io/github/license/isaacismaelx14/earshot?color=A8EBD9" alt="MIT license"></a>
</p>

# Earshot

Private call transcription for macOS. It records your microphone and the other apps' audio, then writes the transcript on your Mac. No cloud, no accounts, free.

<p align="center">
  <a href="https://github.com/isaacismaelx14/earshot/releases/latest"><b>⬇ Download Earshot for Mac</b></a>
  &nbsp;·&nbsp; Apple silicon, macOS 14.2 or later
</p>

<p align="center">
  <img src="docs/images/live.png" alt="Live captions while recording a call" width="860">
</p>

## Why

Most meeting transcribers send your calls to a server and ask for a subscription. Earshot does neither. The audio, the models and the transcripts all stay on your Mac, in plain files you can open, move or delete.

## Features

- Records your microphone and the audio of other apps (Zoom, Teams, Meet, a browser) as two separate tracks.
- Transcribes on-device with Whisper (WhisperKit). Nothing is uploaded.
- Live captions, word by word, while you record (macOS 26 and later).
- Tells speakers apart, and remembers voices: name someone once and Earshot recognizes them in later meetings.
- Rename speakers, or merge two voices that are really one person.
- Plays back any line of the transcript from the original audio.
- Joins several recordings into one meeting.
- Echo cancellation for calls on the Mac's speakers (beta, off by default).
- Repairs recordings that were cut off by a crash or a power loss.
- A menu bar app with a window, plus a command line tool, `meet`.

## Screenshots

| | |
|---|---|
| ![Home](docs/images/home.png) | ![Live captions](docs/images/live.png) |
| ![A meeting](docs/images/meeting.png) | ![Speakers](docs/images/speakers.png) |
| ![Settings](docs/images/settings.png) | |

## Requirements

- macOS 14.2 or later (needed for Core Audio process taps) on Apple silicon.
- macOS 26 or later for live captions. Everything else works on 14.2.
- Xcode or the Swift 6 toolchain to build it.

The first transcription downloads the models once, then works offline:

| Model | Size | Used for |
|---|---|---|
| Whisper large-v3 (Core ML) | about 1.5 GB on an M-series Mac; WhisperKit may pick a smaller one on other machines | Transcripts |
| Speaker diarization (pyannote community-1, Core ML) | about 21 MB | Who spoke when, voiceprints |
| Apple speech model for your language | managed by macOS | Live captions |

## Install

1. Download **Earshot-x.y.z.dmg** from the [latest release](https://github.com/isaacismaelx14/earshot/releases/latest).
2. Open it and drag **Earshot** to **Applications**.
3. Open Earshot from Applications.

Releases aren't notarized by Apple yet, so the first time macOS says it can't verify Earshot. Open **System Settings › Privacy & Security**, scroll down and click **Open Anyway**. You only do this once.

Earshot keeps itself up to date. It checks the latest GitHub release when it opens, downloads a new version in the background and installs it the next time you quit. An update never interrupts a recording. You can also pick **Earshot › Check for Updates…** at any time.

The `meet` command line tool is in the same release, as `meet-x.y.z-macos-arm64.tar.gz`.

### Build from source

```bash
git clone https://github.com/isaacismaelx14/earshot.git
cd earshot
./scripts/bundle-app.sh
open build/Earshot.app
```

The script builds a release binary and wraps it in `build/Earshot.app`. It signs the app with your first Apple Development certificate if you have one, or ad-hoc otherwise (set `SIGN_IDENTITY="..."` to choose). With an ad-hoc signature macOS may ask for the permissions again after each rebuild.

Earshot asks for three permissions, each the first time it needs it:

- **Microphone**: to record your side of the call.
- **System audio recording**: to record the other apps' audio. In System Settings, this is under Privacy & Security.
- **Speech recognition**: for live captions.

## Use the app

1. Click the Earshot icon in the menu bar, or open the window, and choose **Start recording** (⌘R).
2. Join your call. With live captions on macOS 26, the words appear as they are spoken.
3. Choose **Stop and transcribe**. Earshot builds the final transcript and names the speakers it recognizes.
4. Open the meeting to read it, play any line, and give names to the voices it does not know yet.

Meetings are saved in `~/Meetings`, one folder per meeting: `mic.wav`, `system.wav`, `transcript.md`, `transcript.json` and `meeting.json`. To use another folder, launch with `-meetingsRoot /path`:

```bash
open build/Earshot.app --args -meetingsRoot ~/Documents/Calls
```

## Command line

```bash
swift build -c release
.build/release/meet mics                                   # list microphones and where sound is playing
.build/release/meet record                                 # Ctrl-C to stop; saves to ~/Meetings/<date-time>
.build/release/meet transcribe ~/Meetings/<session> --me Alex --language en
.build/release/meet enroll ~/Meetings/<session> S1 "Priya" # name an unrecognized speaker
.build/release/meet voices                                 # list enrolled voices
```

Options:

- `record`: `--out <folder>` to choose the session folder, `--mic <uid>` for a microphone from `meet mics`, and `--echo-cancellation` / `--no-echo-cancellation`.
- `transcribe`: `--me <name>` labels your track, `--language <code>` (for example `en`; omit it to auto-detect), `--model <name>` for a specific WhisperKit model.
- `enroll <session> <speaker-id> <name>`: saves the voice, so the next `transcribe` names that person.

## How it works

The code follows a hexagonal layout:

```
Sources/MeetingCore      domain, ports and use cases. Pure Swift, unit-tested.
Sources/MeetingAdapters  Core Audio tap, AVAudioEngine, WhisperKit, FluidAudio, Apple Speech, file storage.
Sources/MeetApp          the SwiftUI menu bar app and window.
Sources/meet             the command line tool.
```

- **Two tracks.** The microphone is you. A Core Audio process tap records everything the other apps play. Keeping them apart means only the system track needs speaker separation.
- **Transcripts.** Each track is transcribed with WhisperKit. FluidAudio's offline diarizer finds who spoke when on the system track, and each voice is compared with the saved voiceprints by cosine similarity. Unknown voices stay anonymous until you name them.
- **Echo cancellation (beta, off by default).** Turn it on in Settings. When the call plays on the Mac's speakers, your microphone hears it too. Earshot then records with the built-in microphone in voice-processing mode and feeds it the call audio as the reference, so the echo is removed. With headphones it records the microphone you chose. It can mute the call's sound; please [open an issue](https://github.com/isaacismaelx14/earshot/issues/new) if it fails for you.
- **Live captions.** Apple's SpeechAnalyzer recognizes both tracks as they arrive and a caption board shows the guesses word by word. The final transcript replaces them when you stop.
- **Crash recovery.** If a recording ends without closing its WAV files, Earshot repairs the headers the next time it reads them.

## Privacy

- Audio is recorded to your disk and processed by models that run on your Mac.
- Earshot has no accounts, no analytics and no server. The only network traffic is the one-time model download from Hugging Face and the update check against this repository's GitHub releases, which sends nothing about you or your meetings. To turn update checks off, run `defaults write dev.local.meet SUEnableAutomaticChecks -bool false`.
- Voiceprints are stored in `~/Library/Application Support/MeetingTranscriber/voiceprints.json`. Delete the file to forget every voice.
- Recording other people has legal and social rules that depend on where you live. Tell the people on your call.

## Roadmap

- Notarized releases, so the app opens without a Gatekeeper prompt.
- Speaker names from the meeting app's own captions, read through Accessibility. Opt-in, and still on your Mac.

## Contributing

Bug reports and pull requests are welcome. See [CONTRIBUTING.md](CONTRIBUTING.md). To run the tests:

```bash
swift test
```

## License

[MIT](LICENSE). Dependencies and models carry their own licenses; see [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).
