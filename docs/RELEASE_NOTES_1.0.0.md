# Nara Studio 1.0.0 — မြန်မာ TTS App

First public build. On-device Myanmar + English text-to-speech on Nara Mini v1
(Kokoro-based, Apache-2.0). No network calls at synthesis time.

## Downloads

| Artifact | ABI | Size | SHA-256 |
| --- | --- | --- | --- |
| `nara-studio-1.0.0-arm64-v8a.apk` | arm64-v8a | 51.7 MB | `8c3b1060ea9c0cb363be2906129f4db6333709fdcb8aeb067d8250a916187009` |
| `nara-studio-1.0.0-armeabi-v7a.apk` | armeabi-v7a | 39.3 MB | `64ac5b82b8070aa88235d67afee42122c1fc94daec4a0360dab9d3dc3e5e41b5` |
| `nara-studio-1.0.0-x86_64.apk` | x86_64 (emulator) | 59.6 MB | `60b384fab11945ff98565a864dc67149362703c8f821dadc2b8a01888ec7517e` |
| `nara-studio-1.0.0-universal.apk` | all | 148.1 MB | `c90cd34f53203e515d11c52a6933f6a762de49da72da69a6ff5775520b8bbc38` |

```sh
adb install nara-studio-1.0.0-arm64-v8a.apk
```

APKs are signed with a debug key — sideload build, not Play Store.

## What's in 1.0.0

**App**
- AI Studio style dark UI: voice picker, composer, speed slider (0.6×–1.6×),
  live waveform, playback, recent-clip history.
- 4 voices: Shoon, Thazin, Ko Banyar, Htet Myat (24 kHz mono).
- Voice packs download once (~181 MB each) and stay in app-private storage.
- Fully offline after the first download.

**Engine**
- Kotlin port of the Nara Mini v1 Burmese frontend: normalisation, syllable
  splitting/parsing, exception lexicon, mined voicing/schwa rules, number
  verbalization, name overrides, tone handling.
- English via a bundled CMUdict table (no eSpeak dependency).
- ONNX Runtime 1.31, CPU; speed control by scaling predicted frame durations
  (pitch preserved, no resampling).
- Long text split at `။` / `၊` / `!` / `?` / newline into ≤200-char pieces,
  each ≤508 phoneme tokens, joined with a 200 ms gap.

**Python reference engine**
- `python -m nara_engine say|serve|voices|download`, plus an OpenAI-style
  `POST /v1/audio/speech` endpoint and a browser studio page.

## Verification

- 62/62 golden sentences reproduce the reference Python phonemes byte-for-byte.
- Real ONNX encode/decode on JVM: 2.90 s of audio from a 2-clause Burmese
  sentence; RMS > 0.02; WAV byte length asserted.
- Speed 1.4× → 54 000 samples vs 72 000 at 1.0×.
- `flutter test` 3/3, `flutter analyze` clean.

Not covered: no physical device or emulator run was possible in the build
environment; audio quality was validated through the JVM harness and sample WAVs
in `nara-voice-engine/sample-audio/`.

## Known limitations

- English phonemes are character-separated by the reference frontend (matches
  upstream behaviour) — intelligible, but Burmese is the focus.
- Model weights are not bundled in the APK; first run needs a network connection.
- No system TTS integration (`TextToSpeech` engine) yet.

## Model and licenses

Uses Nara Mini v1 by Nara contributors — https://naraaudio.app —
https://huggingface.co/YeeNyunn/nara-mini-v1 (Apache-2.0). Kokoro and VoxCPM2
notices are in `NOTICE`. CMUdict (BSD-2) is bundled for English pronunciations.
