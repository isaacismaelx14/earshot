#!/usr/bin/env bash
# Builds a demo meetings folder with synthetic English work meetings, for screenshots and demos.
# No real people or recordings are involved: the voices come from macOS `say`.
#
#   scripts/make-demo.sh <output-folder>
#
# Then point Earshot at it:  open build/Earshot.app --args -meetingsRoot <output-folder>
#
# Needs `swift build --product meet` (debug) and downloads the speech models on first run.
# Enrolled voices in ~/Library/Application Support/MeetingTranscriber are used while transcribing,
# so run it on a Mac with none you care about, or check the result.
set -euo pipefail
cd "$(dirname "$0")/.."

OUT="${1:?usage: scripts/make-demo.sh <output-folder>}"
OUT="$(cd "$(dirname "$OUT")" && pwd)/$(basename "$OUT")"
MEET=".build/debug/meet"
[ -x "$MEET" ] || swift build --product meet
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

# Build mic.wav, system.wav, meeting.json and truth.json (who really spoke when) per meeting.
python3 -I - "$OUT" "$WORK" <<'PY'
import array, json, os, random, re, subprocess, sys, wave

out, work = sys.argv[1], sys.argv[2]
RATE = 48_000
ME = "Alex"
VOICES = {  # speaker -> macOS voice
    "Alex": "Ralph", "Priya": "Samantha", "Marcus": "Daniel", "Elena": "Karen",
}

MEETINGS = [
    ("2026-03-10_10-00", "Product sync", [
        ("Priya", "Morning everyone. Let's start with the onboarding flow. Alex, where are we on the new checklist?"),
        ("Alex", "The checklist is in review. Two of the five steps still need copy, but the layout is done and the analytics events are wired up."),
        ("Marcus", "Good. Do we know how many people drop off before the second step today?"),
        ("Alex", "About forty percent. That is the number we want to cut in half before the end of the quarter."),
        ("Priya", "That sounds right to me. Marcus, can your team own the email reminder for people who stall?"),
        ("Marcus", "Yes, we can have a first version ready by next Friday. I would like to test two subject lines."),
        ("Alex", "I can share the segment definitions this afternoon so you can set up the audiences."),
        ("Priya", "Perfect. One more thing: the pricing page experiment starts Monday, so please do not ship anything that touches it this week."),
        ("Marcus", "Understood. I will tell my team."),
        ("Alex", "Same here. I will note it in the release channel."),
        ("Priya", "Great. Thanks all, talk on Thursday."),
    ]),
    ("2026-03-11_15-30", "Design review", [
        ("Alex", "Hi Elena, thanks for setting this up. I am ready when you are."),
        ("Elena", "Thanks for joining. Let's walk through the new settings screen before we hand it over."),
        ("Alex", "Sounds good. Is this the version with the grouped layout?"),
        ("Elena", "Yes. Language and microphone sit together at the top, and storage moved to the bottom. Nothing is hidden behind a disclosure arrow anymore."),
        ("Marcus", "I like that. My only concern is the contrast on the secondary labels. They look a bit faint on the dark background."),
        ("Elena", "Good catch. I will raise the contrast and check it against the accessibility guidelines."),
        ("Alex", "From the engineering side, the grouped layout is easy to build. We can reuse the same row component for every section."),
        ("Elena", "Wonderful. What about the empty state when there are no meetings yet?"),
        ("Marcus", "I would keep it short. One sentence and a single button to start recording."),
        ("Alex", "Agreed. And I would show the keyboard shortcut next to the button."),
        ("Elena", "Great, I will update the mockups tomorrow morning and share them in the channel."),
    ]),
    ("2026-03-12_09-15", "Weekly planning", [
        ("Marcus", "Let's go through the plan for the week. The biggest item is the release candidate on Wednesday."),
        ("Alex", "I fixed the crash on startup yesterday. The release candidate only waits for the final round of testing."),
        ("Priya", "Do we have enough people to test on both the older and the newer operating system?"),
        ("Marcus", "Two people each. I will send the checklist after this call."),
        ("Priya", "Then I will prepare the release notes today and review them with you tomorrow, Alex."),
        ("Alex", "That works. I also want to speed up the library search, but that can wait until after the release."),
        ("Marcus", "Agreed, it is not blocking. Let's put it on next week's list."),
        ("Priya", "Anything else? No? Then we are done. Thanks everyone."),
    ]),
]

def say(text, voice, path):
    aiff = path + ".aiff"
    subprocess.run(["say", "-v", voice, "-r", "175", "-o", aiff, text], check=True)
    subprocess.run(["afconvert", "-f", "WAVE", "-d", f"LEI16@{RATE}", "-c", "1", aiff, path], check=True)
    os.remove(aiff)
    with wave.open(path) as w:
        return array.array("h", w.readframes(w.getnframes()))

def room_tone(samples, level):
    """Faint noise under the silence, like a real room: digital silence makes Whisper invent words."""
    rng = random.Random(7)
    for i, value in enumerate(samples):
        samples[i] = max(-32768, min(32767, value + int(rng.gauss(0, level))))

def write_float32(samples, path):
    tmp = path + ".int16.wav"
    with wave.open(tmp, "wb") as w:
        w.setnchannels(1); w.setsampwidth(2); w.setframerate(RATE)
        w.writeframes(samples.tobytes())
    subprocess.run(["afconvert", "-f", "WAVE", "-d", f"LEF32@{RATE}", "-c", "1", tmp, path], check=True)
    os.remove(tmp)

for folder, title, lines in MEETINGS:
    mic, system, truth = array.array("h"), array.array("h"), []
    clock = int(0.6 * RATE)  # a short lead-in
    mic.extend([0] * clock); system.extend([0] * clock)
    for index, (who, text) in enumerate(lines):
        clip = say(text, VOICES[who], os.path.join(work, f"clip{index}.wav"))
        silence = [0] * len(clip)
        (mic if who == ME else system).extend(clip)
        (system if who == ME else mic).extend(silence)
        truth.append({"speaker": who, "start": len(mic) / RATE - len(clip) / RATE, "end": len(mic) / RATE})
        gap = [0] * int(0.7 * RATE)  # a breath between turns
        mic.extend(gap); system.extend(gap)
    tail = [0] * int(2.5 * RATE)  # let the last sentence finish before the recording ends
    mic.extend(tail); system.extend(tail)
    room_tone(mic, 12); room_tone(system, 6)
    directory = os.path.join(out, folder)
    os.makedirs(directory, exist_ok=True)
    write_float32(mic, os.path.join(directory, "mic.wav"))
    write_float32(system, os.path.join(directory, "system.wav"))
    with open(os.path.join(directory, "meeting.json"), "w") as f:
        json.dump({"title": title, "language": "en"}, f)
    with open(os.path.join(work, folder + ".truth.json"), "w") as f:
        json.dump(truth, f)
    print(f"{folder}  {title}  {len(mic) / RATE:.0f} s")
PY

# Transcribe each meeting, then give the anonymous speakers the names that really spoke.
for dir in "$OUT"/*/; do
  name="$(basename "$dir")"
  [ -f "$WORK/$name.truth.json" ] || continue
  "$MEET" transcribe "$dir" --me Alex --language en
  python3 -I - "$dir" "$WORK/$name.truth.json" <<'PY'
import json, os, re, sys

directory, truth_path = sys.argv[1:]
truth = [t for t in json.load(open(truth_path)) if t["speaker"] != "Alex"]
path = os.path.join(directory, "transcript.json")
document = json.load(open(path))

def speaker_at(start, end):
    """The real speaker whose lines overlap this span the most."""
    overlap = {}
    for turn in truth:
        shared = min(end, turn["end"]) - max(start, turn["start"])
        if shared > 0:
            overlap[turn["speaker"]] = overlap.get(turn["speaker"], 0) + shared
    return max(overlap, key=overlap.get) if overlap else None

renames = {}
for line in document["utterances"]:
    speaker = line["speaker"]
    if speaker == document["me"]:
        continue
    if speaker not in renames:
        spans = [(u["start"], u["end"]) for u in document["utterances"] if u["speaker"] == speaker]
        votes = {}
        for start, end in spans:
            who = speaker_at(start, end)
            if who: votes[who] = votes.get(who, 0) + (end - start)
        renames[speaker] = max(votes, key=votes.get) if votes else speaker
    line["speaker"] = renames[speaker]

# Whisper sometimes invents "Thank you." over quiet stretches, and repeats the last word at the very end.
for line in document["utterances"]:
    line["text"] = line["text"].replace(" Thank you.", "").strip()
    line["text"] = re.sub(r"(?<=[.?!]) [a-z]{1,4}\.$", "", line["text"])  # stray fragment after the last sentence
document["utterances"] = [u for u in document["utterances"] if u["text"] not in ("", "Thank you.")]
json.dump(document, open(path, "w"))
with open(os.path.join(directory, "transcript.md"), "w") as f:
    def stamp(s):
        s = int(s); return f"{s // 3600:02d}:{s % 3600 // 60:02d}:{s % 60:02d}"
    f.write("\n\n".join(f"**[{stamp(u['start'])}] {u['speaker']}:** {u['text']}" for u in document["utterances"]))

unknown_path = os.path.join(directory, "unknown-speakers.json")
if os.path.exists(unknown_path):
    unknown = json.load(open(unknown_path))
    json.dump({k: v for k, v in unknown.items() if k not in renames}, open(unknown_path, "w"))
print("  named:", renames)
PY
done
echo "Demo meetings in $OUT"
