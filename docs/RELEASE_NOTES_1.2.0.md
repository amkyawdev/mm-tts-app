# Myanmar TTS App 1.2.0 — crash diagnostics

Redmi Note 14 crashes on **Generate**. This build makes the cause readable from
the phone itself, and makes synthesis survive low memory.

## What is new

**1. Android's own record of why the app died.**
The diagnostics panel now reads `ActivityManager.getHistoricalProcessExitReasons`
and shows the last abnormal exit, so no PC is needed:

| value | meaning |
| --- | --- |
| `LOW_MEMORY` | the system killed the app for RAM |
| `CRASH_NATIVE` | a native fault inside ONNX Runtime |
| `SIGNALED (signal 11)` | SIGSEGV — native memory fault |
| `CRASH` | a Java exception |

A banner appears on launch when the previous run ended abnormally.

**2. Automatic smaller chunks.**
- Default chunk is now **64 phoneme tokens** (was 96).
- Devices with < 4 GB RAM are capped automatically at 48.
- If `OutOfMemoryError` still happens, the engine rebuilds with half the chunk
  (32, then 24) and retries the same text before giving up.

**3. Diagnostics rows added:** `maxTokens`, `deviceRamMb`, `freeRamMb`,
`lowRam`, `lastExit`, `lastExitWhen`, `lastExitDetail`.

## Install

```sh
adb install -r myanmar-tts-1.2.0-arm64-v8a.apk
```

Package id is unchanged, so voice packs survive the upgrade.

## If it still crashes — what to send

Open ⚙ → **ENGINE DIAGNOSTICS** after the crash and read:

```
lastExit         <- the reason (see table above)
deviceRamMb
freeRamMb
maxTokens
```

That single `lastExit` line decides the next fix:

- `LOW_MEMORY` → reduce chunk further / stream to disk
- `CRASH_NATIVE` or `SIGNALED` → engine bug; we move synthesis into a separate
  process so the UI survives and we get a tombstone
