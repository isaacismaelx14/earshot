# Earshot brand

Open-source macOS app that records calls (your mic plus other apps' audio) and transcribes them 100% on-device. The CLI stays `meet` for now.

## Name and tagline

**Earshot** (within earshot: close enough to hear).

- Primary: **Hear it. Read it. Keep it on your Mac.**
- Alt 1: Private call transcripts, on your Mac.
- Alt 2: Your calls, in words. Nothing leaves your Mac.

Descriptor: Private call transcription for macOS. No cloud, no accounts, free.

## Icon

Squircle in a calm blue gradient. Left: four white waveform bars (sound). Right: three mint rounded lines of descending length (caption text). Sound turns into words. Bars and lines share one stroke weight so it holds at 16-32 px.

Sources: `Support/Brand/Earshot-1024.png`, `Earshot.iconset`, `Earshot.icns`. Menu bar: `EarshotMenuBarTemplate.png` / `@2x.png` (same glyph, black on transparent, template).

## Palette

| Role | Light | Dark |
|---|---|---|
| Brand blue (icon top / accent) | `#4B86C9` | `#6FA3E0` |
| Deep blue (icon bottom / text) | `#1B3769` | `#C9D8F0` |
| Mid blue | `#2A5596` | `#4B86C9` |
| Mint (captions, live indicator) | `#A8EBD9` | `#A8EBD9` |
| Background | `#F6F8FB` | `#14181F` |
| Secondary text | `#3E4F6B` | `#9AA7BC` |

In-app UI should prefer system colors and use the accent only for the live-caption state.

## Voice

Calm, plain, specific. Say what happens to the user's audio: it stays on the Mac. No hype, no exclamation marks, no "AI-powered". Short sentences, verbs first ("Record", "Transcribe"). Be honest about limits.

## Menu bar icon (for the Swift side)

Add `Support/Brand/EarshotMenuBarTemplate.png` and `@2x.png` to the bundle Resources (bundle script does not copy them yet), then:

```swift
let img = NSImage(contentsOf: Bundle.main.url(forResource: "EarshotMenuBarTemplate", withExtension: "png")!)!
img.size = NSSize(width: 18, height: 18)
img.isTemplate = true
```

Load the @2x by adding it as a second representation (or put both in an asset catalog). Keep the SF Symbol for the recording state if a distinct "live" glyph is wanted.
