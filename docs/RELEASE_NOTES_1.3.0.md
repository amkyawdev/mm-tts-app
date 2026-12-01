# Myanmar TTS App 1.3.0 — Java crash capture

The native crash banner reported **`CRASH (java exception)`** on the Redmi
Note 14, so this build records the actual stack trace on the phone.

## What changed

**1. Uncaught Java exceptions are written to `filesDir/nara/crash.log`**
before the process is torn down, then the normal Android handler runs.

**2. Every engine call is wrapped in `catch (Throwable)`** instead of
`catch (Exception)`. Errors such as `NoClassDefFoundError`,
`ExceptionInInitializerError` and `OutOfMemoryError` used to escape and kill the
process silently; now they are reported as a message in the app.

**3. Diagnostics shows both records:**

| row | meaning |
| --- | --- |
| `lastRunExit` | how the **most recent** run ended |
| `lastExit` | the most recent **abnormal** exit |
| `javaCrashWhen` / `javaCrash` | the captured stack trace (first lines) |

## How to report a crash

1. Open the app and press **Generate speech**.
2. If the app closes, open it again.
3. Go to ⚙ → **ENGINE DIAGNOSTICS**.
4. Screenshot the `javaCrash` block (it starts with `java.lang.…`) and send it.

The first two lines are enough — they name the exception and the exact method on
our side that threw it.
