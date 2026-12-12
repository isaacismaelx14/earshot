# Third-party notices

Earshot is MIT licensed (see `LICENSE`). It builds on the software and models below. Nothing here
is non-commercial. The two model families under CC-BY-4.0 only require attribution, which this
file provides.

Versions are the ones pinned in `Package.resolved`. Models are not bundled: they are downloaded
on first use and cached on the user's Mac.

## Swift packages (linked into the app and the `meet` CLI)

| Package | Version | License | Source of the license |
|---|---|---|---|
| [argmax-oss-swift](https://github.com/argmaxinc/argmax-oss-swift) (WhisperKit) | 1.1.1 | MIT, (c) 2024 argmax, inc. | `LICENSE` in the repository |
| [FluidAudio](https://github.com/FluidInference/FluidAudio) | 0.18.6 | Apache-2.0 | `LICENSE` in the repository |
| [swift-argument-parser](https://github.com/apple/swift-argument-parser) | 1.8.2 | Apache-2.0 | `LICENSE.txt` in the repository |

Components those packages carry:

- argmax-oss-swift includes files derived from [swift-transformers](https://github.com/huggingface/swift-transformers)
  (Apache-2.0, (c) 2022 Hugging Face SAS), listed in its `NOTICES` file.
- FluidAudio ships `ThirdPartyLicenses/`: fastcluster (BSD-2-Clause, (c) Daniel Muellner and Google Inc.)
  and VBx (Apache-2.0). Both are used by the offline speaker clustering. The Kokoro and other
  text-to-speech licenses in that folder do not apply: Earshot does not build or use text-to-speech.

## Models used at runtime

| Model | Used for | Downloaded from | License | Source of the license |
|---|---|---|---|---|
| Whisper large-v3 (Core ML build, `openai_whisper-large-v3-v20240930`, about 1.5 GB; WhisperKit may pick a smaller variant on other Macs) | Final transcripts | `argmaxinc/whisperkit-coreml` on Hugging Face | MIT (Core ML conversion). Original Whisper by OpenAI is MIT. | Hugging Face model card (`license: mit`); [openai/whisper](https://github.com/openai/whisper/blob/main/LICENSE) |
| pyannote speaker-diarization community-1, converted to Core ML by Fluid Inference: Segmentation, FBank, Embedding, PLDA, PldaRho (about 21 MB) | Who spoke when, and voiceprints | `FluidInference/speaker-diarization-coreml` on Hugging Face | CC-BY-4.0 | The repository's `NOTICE.md` (scoped CC-BY-4.0); upstream `pyannote/speaker-diarization-community-1` is CC-BY-4.0 |
| Apple SpeechAnalyzer language models (macOS 26+) | Live captions | Apple, managed by macOS | Apple's terms for macOS and the Speech framework; nothing is redistributed by Earshot | Apple Software License Agreement |
| NVIDIA Parakeet TDT 0.6B v3, Core ML build (about 460 MB) | Only the hidden developer command `meet simulate-live`. The app does not use it. | `FluidInference/parakeet-tdt-0.6b-v3-coreml` on Hugging Face | CC-BY-4.0 | Hugging Face model card (`license: cc-by-4.0`); upstream `nvidia/parakeet-tdt-0.6b-v3` is CC-BY-4.0 |

### Attributions required by CC-BY-4.0

- **Speaker diarization**: Core ML conversions (modified, with fixed input shapes and mixed-precision
  weights) by Fluid Inference of the pyannote.audio community-1 pipeline by Herve Bredin and the
  pyannote contributors, which includes WeSpeaker embeddings and PLDA parameters from Brno University
  of Technology (BUT Speech@FIT). Licensed under
  [CC-BY-4.0](https://creativecommons.org/licenses/by/4.0/).
- **Parakeet TDT 0.6B v3**: NVIDIA, converted to Core ML by Fluid Inference (modified). Licensed under
  [CC-BY-4.0](https://creativecommons.org/licenses/by/4.0/).

## Apple frameworks

Earshot links system frameworks (SwiftUI, AVFoundation, Core Audio, Core ML, Speech). They are part of
macOS and the Xcode SDK, used under Apple's license terms, and are not redistributed.

## How this was checked

Package licenses were read from the pinned checkouts. Model licenses were read from each model's
Hugging Face card and, for the diarizer, its `NOTICE.md`. Re-check them when upgrading a package or
changing the default model, since model repositories can change license text over time.
