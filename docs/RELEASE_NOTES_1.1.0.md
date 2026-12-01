# Myanmar TTS App 1.1.0

The app is renamed to **Myanmar TTS App** and gains subtitle (SRT) dubbing,
MP3/WAV export, a real history list, onboarding, an About page and its own icon.

## Generate နှိပ်တာနဲ့ app ပိတ်သွားတဲ့ ပြဿနာ

Synthesis is now memory-bounded so the process is not killed:

- Each chunk is capped at **96 phoneme tokens** (~6 s of audio). Longer text is
  split at sentence/clause/space boundaries and decoded piece by piece, which
  keeps the decoder's 24 kHz activations small.
- ONNX runs at `BASIC_OPT` with the CPU arena allocator disabled.
- `OutOfMemoryError` is caught and reported instead of taking the app down.
- A lock file is written before each synthesis; if the process dies, the next
  launch reports **"previous synthesis crashed"** in diagnostics.
- The diagnostics panel now also shows device RAM, free RAM, low-memory flag and
  Java heap usage.

## New

| | |
| --- | --- |
| **SRT upload** | Pick an `.srt` file, every cue is synthesized and joined into one audio file (180 ms gaps). Progress shows `cue n/total`. |
| **Download MP3 + WAV** | Output card → download menu. MP3 is 128 kbps mono via jump3r (LAME port); files land in the public `Downloads` folder. |
| **History** | Persisted list (last 30 clips) with play, delete and duration; survives app restarts. Audio is stored in app-private storage. |
| **Get started pages** | 3-page onboarding shown once; "Skip" and "Get started". |
| **About** | App/model info, technology, licenses, attribution. |
| **App icon** | Gradient waveform launcher icon in all densities. |

## Install

| Artifact | ABI | Size |
| --- | --- | --- |
| `myanmar-tts-1.1.0-arm64-v8a.apk` | arm64-v8a | 52.2 MB |
| `myanmar-tts-1.1.0-armeabi-v7a.apk` | armeabi-v7a | 39.8 MB |
| `myanmar-tts-1.1.0-universal.apk` | all ABIs | 149.4 MB |

```sh
adb install -r myanmar-tts-1.1.0-arm64-v8a.apk
```

The package id is unchanged (`dev.amkyaw.mm_tts`), so this upgrades 1.0.x in
place and keeps downloaded voice packs.

## Verification

- Engine: `GoldenPhonemesTest` 62/62, `EngineSmokeTest` 3/3, `VoiceStoreTest`
  (real 181 MB download), `Mp3EncoderTest` 2/2 (valid MPEG frame sync).
- App: `flutter test` 3/3, `flutter analyze` no errors or warnings.

## Still open

If synthesis still terminates the process, open ⚙ → **ENGINE DIAGNOSTICS** and
send `lastError`, `deviceRamMb`, `freeRamMb`; or run `adb logcat -s NaraEngine`.
