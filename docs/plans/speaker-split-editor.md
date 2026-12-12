# Plan: split a speaker turn (TODO)

Status: planned, not started.

## Problem

Diarization sometimes gives one speaker a stretch where two people talk: one hands over to the other quickly, or both talk at once. Today you can rename and merge speakers, but you can't say "from here on it's someone else".

## What the user does

1. Right-click a line in the transcript and pick **Split Speakers…**.
2. A sheet shows the waveform of that stretch, with a few seconds of context on each side, and the words laid over it in time.
3. Drag one or more split handles, or click between two words to place one.
4. Pick who speaks in each region. Choices are the people in this meeting, known voices, or a new name.
5. Play any region to check it, then **Apply**. The line becomes several lines, each with its own speaker.

## What it needs

| Piece | Where | Notes |
|---|---|---|
| Word timestamps | `WhisperKitTranscriber` | Turn on `DecodingOptions.wordTimestamps`, then keep the words on each line. |
| `Utterance.words: [Word]?` | MeetingCore `Models.swift` | Optional, so old `transcript.json` files still decode. |
| Words for old transcripts | App | When splitting a line that has no words, transcribe only that slice of audio again to get them. |
| `TranscriptDocument.splitting(_:at:speakers:)` | MeetingCore | Pure and tested. Splits a line at given times and gives each part its speaker and words. |
| Waveform peaks | MeetingAdapters | Read the slice with `AVAudioFile` and reduce it to RMS per pixel bucket. Cache it per meeting and track. |
| Waveform view | MeetApp | Draw with SwiftUI `Canvas`: draggable handles, colored regions, and the playhead from `SegmentPlayer`. |
| Learning the voice (phase 3) | MeetingAdapters | Extract an embedding for each new region with FluidAudio, then enroll it or update the voiceprint. |

## Phases

1. **Split by words, no waveform.** Store word timestamps, write the domain split with tests, and let the user click a word to split there. This covers most real cases.
2. **Waveform editor.** Add the sheet with the waveform, handles and region playback.
3. **Voice learning.** Split regions update the voice profiles, so the next meeting gets it right.

## Limits

- Two people talking **at the same time** can't be separated by cutting in time; that needs source separation, which is out of scope. The editor can only give the overlap to one of them.
- Splitting doesn't change the audio files. It edits `transcript.json` only, so **Transcribe again** throws the edits away, as it already does for names and merges.
