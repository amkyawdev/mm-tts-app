# Nara Studio — မြန်မာ TTS App

On-device Myanmar (Burmese) + English text-to-speech built on
[Nara Mini v1](https://huggingface.co/YeeNyunn/nara-mini-v1) — a Kokoro-based
speech model — with a **Flutter** "AI Studio" UI and a **Kotlin** engine that
runs the ONNX graphs fully offline on the phone.

| | |
| --- | --- |
| App | `dev.amkyaw.mm_tts` · Nara Studio |
| Engine | `packages/nara_engine` (Flutter plugin + Kotlin core) |
| Python reference engine | `engine/python/nara_engine` (CLI + HTTP API) |
| Voices | Shoon · Thazin · Ko Banyar · Htet Myat (24 kHz mono) |
| Runtime | ONNX Runtime 1.31 (CPU), no cloud calls |

## Hosted demo / API

Static Space (web UI, points at any backend): <https://huggingface.co/spaces/amkyawdev/myanmar-tts>
REST backend (FastAPI + Docker, also with SRT): see `space/`.

## Release

**1.0.0** — first public build. APKs and SHA-256 hashes:
[`docs/RELEASE_NOTES_1.0.0.md`](docs/RELEASE_NOTES_1.0.0.md).
Installable builds are published on Hugging Face:
<https://huggingface.co/amkyawdev/myanmar-tts-app>.

## What it does

* မြန်မာစာသား → သဘာဝကျသော အသံ (Burmese G2P with lexicon, mined voicing/schwa
  rules, number verbalization, name overrides).
* English words are pronounced through a bundled CMUdict table.
* 4 preset voices, adjustable speaking speed (0.6×–1.6×, implemented by
  scaling the model's predicted frame durations, so pitch stays natural).
* Long text is split into ≤200-character pieces at Burmese sentence/clause
  boundaries (`။`, `၊`, `!`, `?`, newline) and stitched with a 200 ms gap.
* Everything runs on device: model download once, then airplane-mode friendly.

## Architecture

```
Flutter UI (Dart)                      Kotlin engine (plugin)            ONNX
┌────────────────────────┐  MethodChannel ┌──────────────────────────┐  ┌─────────┐
│ StudioScreen           │ ─────────────► │ NaraEnginePlugin         │  │ encoder │
│  voice picker          │  "synthesize"  │   ├─ VoiceStore (HF dl)  │─►│ decoder │
│  composer / speed      │ ◄───────────── │   ├─ Phonemizer          │  └─────────┘
│  waveform + playback   │   wav path,    │   │   ├─ MyanmarText     │
│  history               │   peaks, ms    │   │   ├─ SyllableParser  │
└────────────────────────┘                │   │   ├─ PhonemeG2p      │
                                          │   │   ├─ Numbers/Names   │
                                          │   │   └─ EnglishG2p     │
                                          │   └─ NaraEngine (ORT)    │
                                          └──────────────────────────┘
```

The Burmese frontend is a straight port of Nara Mini v1's reference Python
frontend, verified by golden tests (62 sentences must match byte-for-byte).

## Build the APK

```sh
# prerequisites: Flutter 3.50+, JDK 17, Android SDK 36
flutter pub get
flutter build apk --release                 # universal (~148 MB)
flutter build apk --release --split-per-abi # arm64 ~52 MB, armv7 ~39 MB, x86_64 ~60 MB
```

The APK ships without model weights (each voice is ~165 MB). On first run pick a
voice and the app downloads `encoder.onnx`, `decoder.onnx`, `voice.json` from
`amkyawdev/nara-mini-v1-voices` into the app's private storage.

## Use the engine

### Dart / Flutter

```dart
import 'package:nara_engine/nara_engine.dart';

await NaraTts.download('shoon');                 // one-time, ~165 MB
await NaraTts.initialize(voice: 'shoon', threads: 4);

final speech = await NaraTts.synthesize('မင်္ဂလာပါ။', speed: 1.0);
await NaraTts.play(speech.path);                 // speech.path -> 24 kHz WAV
```

### Kotlin

```kotlin
val store = VoiceStore(File(filesDir, "nara/voices"))
store.ensure("shoon")
val phonemizer = NaraRules.load { name -> assets.open("nara/$name").readBytes() }
val tts = NaraEngine(store.dir("shoon"), "shoon", phonemizer, threads = 4)
val audio: FloatArray = tts.synthesize("မင်္ဂလာပါ။")   // mono float32 @ 24 kHz
```

### Python (reference engine, also usable as a server)

```sh
cd engine/python
pip install numpy onnxruntime
python -m nara_engine voices
python -m nara_engine say "မင်္ဂလာပါ။" -v shoon -o out.wav
python -m nara_engine serve --port 8000        # studio page + OpenAI-style API
curl -X POST localhost:8000/v1/audio/speech \
     -H 'Content-Type: application/json' \
     -d '{"input":"မင်္ဂလာပါ။","voice":"thazin"}' -o speech.wav
```

## Tests

```sh
flutter test                                     # widget/unit tests
./android/gradlew -p packages/nara_engine/verify test   # G2P parity + real ONNX inference
```

`packages/nara_engine/verify` compiles the same Kotlin sources on the JVM so the
engine can be exercised without a device. Set `NARA_VOICES_DIR` to a folder with
`<voice>/encoder.onnx` to run the ONNX tests.

## Layout

```
lib/                      Flutter UI (theme, studio screen, widgets, state)
packages/nara_engine/     Flutter plugin: Dart API + Kotlin engine + assets
  android/src/main/kotlin/dev/amkyaw/nara/core/   text + ONNX core (pure JVM)
  verify/                 JVM golden tests for the Kotlin core
engine/python/            reference engine (CLI, HTTP API, studio page)
tools/                    build_en_dict.py (CMUdict → IPA), gen_golden.py
docs/                     notes and release info
```

## Attribution and license

This project is Apache-2.0 (see `LICENSE`). It uses **Nara Mini v1** by Nara
contributors — <https://naraaudio.app> ·
<https://huggingface.co/YeeNyunn/nara-mini-v1> — a Kokoro-based Burmese and
English speech model, licensed under Apache 2.0. See `NOTICE` for the full
upstream notices (Kokoro, VoxCPM2). English pronunciation data comes from
CMUdict (BSD-2, see `packages/nara_engine/android/src/main/assets/nara/CMUDICT-LICENSE.txt`).

Recommended in-app attribution text is shown in the model manager sheet.
