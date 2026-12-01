# Nara Studio 1.0.1 — voice download & diagnostics fix

Fixes the case where the app could not produce any voice on a fresh install.

## Fixes

- **Generate now fetches the voice itself.** Previously, with no voice pack on
  disk, pressing *Generate speech* only showed "ရွေးထားတဲ့အသံကို အရင်ဒေါင်းလုပ်ပါ။"
  and stopped. Now the same tap downloads the selected voice (~181 MB), then
  synthesises immediately.
- **Voice downloader resolves redirects itself.** Hugging Face answers `302` for
  the ONNX graphs and `307` with a *relative* `Location` for `voice.json`; the
  downloader now follows 301/302/303/307/308 manually instead of relying on
  `HttpURLConnection`.
- **Synthesis honours the configured thread count** (it was hard-coded to 4 on
  the synthesize path).
- **Lower peak memory**: the ONNX CPU arena allocator is disabled, which matters
  on phones where the 106 MB decoder plus activations would otherwise push RSS
  too high.

## New: on-device diagnostics

Open the ⚙ button (top right) → **ENGINE DIAGNOSTICS** shows:

| field | meaning |
| --- | --- |
| `engineVoice` | voice currently loaded (`none` = engine not initialised) |
| `sampleRate` | 24000 when the engine is live |
| `threads` | ONNX intra-op threads |
| `assets` | files found under `assets/nara` in the APK |
| `voicesDir` | where voice packs are stored |
| `lastError` | last exception, with class name and message |

Everything is also written to logcat:

```sh
adb logcat -s NaraEngine
```

## Verification

- `VoiceStoreTest` downloads a full 181 MB pack from
  `amkyawdev/nara-mini-v1-voices` through the shipped `VoiceStore` code and
  validates sizes + `voice.json` (178 symbols, 24 kHz).
- `GoldenPhonemesTest` 62/62, `EngineSmokeTest` 3/3 (real ONNX inference).
- `flutter test` 3/3, `flutter analyze` clean.

## Downloads

| Artifact | ABI | Size |
| --- | --- | --- |
| `nara-studio-1.0.1-arm64-v8a.apk` | arm64-v8a | 51.7 MB |
| `nara-studio-1.0.1-armeabi-v7a.apk` | armeabi-v7a | 39.3 MB |
| `nara-studio-1.0.1-universal.apk` | all ABIs | 148.2 MB |

```sh
adb install -r nara-studio-1.0.1-arm64-v8a.apk
```

## If it still fails

Send the `ENGINE DIAGNOSTICS` values (or `adb logcat -s NaraEngine` output).
`lastError` names the failing step directly: `download(...)`, `initialize`,
or `synthesize`.
