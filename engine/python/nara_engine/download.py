"""Voice pack downloader (huggingface.co/amkyawdev/nara-mini-v1-voices)."""
from __future__ import annotations

import os
import shutil
import sys
import urllib.error
import urllib.request
from pathlib import Path

DEFAULT_REPO = "amkyawdev/nara-mini-v1-voices"
UPSTREAM_REPO = "YeeNyunn/nara-mini-v1"
FILES = ("encoder.onnx", "decoder.onnx", "voice.json")


def _url(repo: str, voice: str, name: str) -> str:
    return f"https://huggingface.co/{repo}/resolve/main/onnx/{voice}/{name}"


def _download(url: str, dest: Path, token: str | None, progress: bool = True) -> None:
    dest.parent.mkdir(parents=True, exist_ok=True)
    tmp = dest.with_suffix(dest.suffix + ".part")
    req = urllib.request.Request(url, headers={"User-Agent": "nara-voice-engine/1.0"})
    if token:
        req.add_header("Authorization", f"Bearer {token}")
    with urllib.request.urlopen(req) as resp, open(tmp, "wb") as out:
        total = int(resp.headers.get("Content-Length") or 0)
        done = 0
        while True:
            block = resp.read(1 << 20)
            if not block:
                break
            out.write(block)
            done += len(block)
            if progress and total:
                pct = 100 * done / total
                sys.stderr.write(f"\r  {dest.name:14s} {pct:5.1f}%  {done >> 20:4d}/{total >> 20} MB")
                sys.stderr.flush()
    if progress and total:
        sys.stderr.write("\n")
    shutil.move(tmp, dest)


def voice_ready(voices_dir: str | Path, voice: str) -> bool:
    folder = Path(voices_dir) / voice
    return all((folder / name).is_file() for name in FILES)


def ensure_voices(
    voices_dir: str | Path,
    voices: tuple[str, ...] | list[str] = ("shoon",),
    repo: str = DEFAULT_REPO,
    token: str | None = None,
    force: bool = False,
) -> list[str]:
    """Download any missing voice packs and return the voices that are ready."""
    token = token or os.environ.get("HF_TOKEN") or os.environ.get("HUGGING_FACE_HUB_TOKEN")
    voices_dir = Path(voices_dir)
    ready: list[str] = []
    for voice in voices:
        if force or not voice_ready(voices_dir, voice):
            for name in FILES:
                target = voices_dir / voice / name
                if target.is_file() and not force:
                    continue
                try:
                    _download(_url(repo, voice, name), target, token)
                except urllib.error.HTTPError as exc:
                    if repo != UPSTREAM_REPO:
                        _download(_url(UPSTREAM_REPO, voice, name), target, token)
                    else:
                        raise SystemExit(f"cannot download {voice}/{name}: HTTP {exc.code}") from exc
        ready.append(voice)
    return ready
