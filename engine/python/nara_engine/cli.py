"""Command line interface: python -m nara_engine ..."""
from __future__ import annotations

import argparse
import os
import sys
from pathlib import Path

from .download import DEFAULT_REPO, ensure_voices, voice_ready
from .engine import VOICE_LABELS, VOICES, NaraEngine, wav_bytes


def default_voices_dir() -> Path:
    env = os.environ.get("NARA_VOICES_DIR")
    if env:
        return Path(env)
    return Path(os.environ.get("NARA_HOME") or Path.home() / ".nara") / "voices"


def _prepare(args) -> Path:
    voices_dir = Path(args.voices_dir or default_voices_dir())
    if not voice_ready(voices_dir, args.voice):
        print(f"downloading voice '{args.voice}'…", file=sys.stderr)
        ensure_voices(voices_dir, [args.voice], repo=args.repo)
    return voices_dir


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(prog="nara", description="Nara Mini v1 Myanmar TTS engine")
    parser.add_argument("--voices-dir", help="voice pack directory (default: ~/.nara/voices)")
    parser.add_argument("--repo", default=DEFAULT_REPO, help="Hugging Face repo holding the voice packs")
    sub = parser.add_subparsers(dest="cmd", required=True)

    say = sub.add_parser("say", help="synthesize text to a WAV file")
    say.add_argument("text", nargs="?", help="text to speak (omit to read stdin)")
    say.add_argument("-o", "--output", default="speech.wav")
    say.add_argument("-v", "--voice", default="shoon", choices=VOICES)
    say.add_argument("--speed", type=float, default=1.0)
    say.add_argument("--threads", type=int, default=4)
    say.add_argument("--phonemes", action="store_true", help="print the phoneme string instead")

    serve = sub.add_parser("serve", help="run the local HTTP API / studio")
    serve.add_argument("--host", default="127.0.0.1")
    serve.add_argument("--port", type=int, default=8000)
    serve.add_argument("-v", "--voice", default="shoon", choices=VOICES)
    serve.add_argument("--threads", type=int, default=4)

    dl = sub.add_parser("download", help="download voice packs")
    dl.add_argument("voices", nargs="*", default=list(VOICES))
    dl.add_argument("--force", action="store_true")

    sub.add_parser("voices", help="list voices and local availability")

    args = parser.parse_args(argv)

    if args.cmd == "voices":
        voices_dir = Path(args.voices_dir or default_voices_dir())
        for v in VOICES:
            mark = "ready" if voice_ready(voices_dir, v) else "not downloaded"
            print(f"{v:10s} {VOICE_LABELS[v]:12s} {mark}")
        print(f"\nvoices dir: {voices_dir}")
        return 0

    if args.cmd == "download":
        ready = ensure_voices(Path(args.voices_dir or default_voices_dir()), args.voices,
                              repo=args.repo, force=args.force)
        print("ready:", ", ".join(ready))
        return 0

    if args.cmd == "serve":
        from .server import serve

        voices_dir = _prepare(args)
        serve(voices_dir, args.host, args.port, args.voice, args.threads)
        return 0

    text = args.text if args.text is not None else sys.stdin.read()
    if not text.strip():
        print("no text given", file=sys.stderr)
        return 2
    voices_dir = _prepare(args)
    engine = NaraEngine(voices_dir, voice=args.voice, threads=args.threads)
    if args.phonemes:
        print(engine.phonemes(text))
        return 0
    path = engine.synthesize_wav(text, args.output, speed=args.speed)
    print(f"wrote {path}")
    return 0
