"""Nara Mini v1 ONNX speech engine.

Voices live in ``<voices_dir>/<voice>/{encoder.onnx,decoder.onnx,voice.json}``.
Audio is mono float32 at 24 kHz.
"""
from __future__ import annotations

import json
import re
from pathlib import Path

import numpy as np
import onnxruntime as ort

from .frontend.english import to_tokens
from .frontend.my_numbers import verbalize
from .frontend.nara_frontend import phonemize, prepare_names

VOICES = ("shoon", "thazin", "ko-banyar", "htet-myat")
VOICE_LABELS = {
    "shoon": "Shoon",
    "thazin": "Thazin",
    "ko-banyar": "Ko Banyar",
    "htet-myat": "Htet Myat",
}
SAMPLE_RATE = 24000
MAX_PIECES = 200
MAX_TOKENS = 508
CHUNK_GAP = 4800  # 200 ms of silence between pieces


def split_speech(text: str, limit: int = MAX_PIECES) -> list[str]:
    """Split text into speakable pieces of at most ``limit`` characters."""
    units: list[str] = []
    for sentence in re.split(r"(?<=[။!?…\n])\s*", text):
        for clause in re.split(r"(?<=၊)\s*", sentence):
            while len(clause) > limit:
                cut = clause.rfind(" ", 0, limit)
                if cut <= 0:
                    cut = limit
                units.append(clause[:cut])
                clause = clause[cut:].strip()
            if clause.strip():
                units.append(clause.strip())
    pieces: list[str] = []
    current = ""
    for unit in units:
        if current and len(current) + 1 + len(unit) > limit:
            pieces.append(current)
            current = unit
        else:
            current = f"{current} {unit}".strip()
    if current:
        pieces.append(current)
    return pieces


class NaraEngine:
    def __init__(
        self,
        voices_dir: str | Path,
        voice: str = "shoon",
        threads: int = 4,
        normalize_numbers: bool = True,
        gap_ms: int = 200,
    ) -> None:
        self.voices_dir = Path(voices_dir)
        self.voice = voice
        self.threads = max(1, int(threads))
        self.normalize_numbers = normalize_numbers
        self.gap = int(SAMPLE_RATE * gap_ms / 1000)
        self._encoder: ort.InferenceSession | None = None
        self._decoder: ort.InferenceSession | None = None
        self._meta: dict | None = None
        self._vocab: dict[str, int] = {}
        self._load(voice)

    @property
    def voice_dir(self) -> Path:
        return self.voices_dir / self.voice

    def _load(self, voice: str) -> None:
        folder = self.voices_dir / voice
        missing = [n for n in ("encoder.onnx", "decoder.onnx", "voice.json") if not (folder / n).is_file()]
        if missing:
            raise FileNotFoundError(f"voice '{voice}' is incomplete, missing {', '.join(missing)} in {folder}")
        options = ort.SessionOptions()
        options.intra_op_num_threads = self.threads
        options.inter_op_num_threads = 1
        self._meta = json.loads((folder / "voice.json").read_text(encoding="utf-8"))
        self._vocab = self._meta["vocab"]
        self._encoder = ort.InferenceSession(str(folder / "encoder.onnx"), options, providers=["CPUExecutionProvider"])
        self._decoder = ort.InferenceSession(str(folder / "decoder.onnx"), options, providers=["CPUExecutionProvider"])
        self.voice = voice

    def close(self) -> None:
        self._encoder = None
        self._decoder = None
        self._meta = None

    def set_threads(self, threads: int) -> None:
        threads = max(1, int(threads))
        if threads != self.threads:
            self.threads = threads
            self._load(self.voice)

    def phonemes(self, text: str) -> str:
        if not text.strip():
            return ""
        if self.normalize_numbers:
            text = verbalize(text)
        return phonemize(to_tokens(prepare_names(text)))

    def _tokens(self, text: str) -> list[int]:
        chars = self.phonemes(text)
        tokens = [self._vocab[c] for c in chars if c in self._vocab]
        if not tokens:
            raise ValueError("text produced no phonemes")
        if len(tokens) > MAX_TOKENS:
            raise ValueError("passage exceeds the phoneme context limit")
        return tokens

    def _style(self, n_tokens: int) -> np.ndarray:
        centers = np.asarray(self._meta["centers"])
        index = int(np.argmin(np.abs(centers - n_tokens)))
        return np.asarray([self._meta["styles"][index]], dtype=np.float32)

    def synthesize_piece(self, text: str, speed: float = 1.0) -> np.ndarray:
        if self._encoder is None or self._decoder is None:
            raise RuntimeError("engine is closed")
        tokens = self._tokens(text)
        style = self._style(len(tokens))
        durations, prosody, encoded_text = self._encoder.run(
            ["durations", "prosody", "text"],
            {"tokens": np.asarray([[0, *tokens, 0]], dtype=np.int64), "style": style},
        )
        if speed != 1.0:
            durations = np.maximum(1, np.rint(durations.astype(np.float64) / float(speed))).astype(np.int64)
        if durations.min() < 1 or not 1 <= durations.sum() <= 20000:
            raise ValueError("invalid predicted duration")
        samples = self._decoder.run(
            None,
            {
                "prosody": np.repeat(prosody, durations[0], axis=2),
                "text": np.repeat(encoded_text, durations[0], axis=2),
                "style": style,
            },
        )[0].reshape(-1)
        if samples.size < 2400 or not np.isfinite(samples).all():
            raise ValueError("the model produced invalid audio")
        return samples.astype(np.float32)

    def synthesize(self, text: str, speed: float = 1.0) -> np.ndarray:
        if not text.strip():
            raise ValueError("text must contain speech")
        audio: list[np.ndarray] = []
        for piece in split_speech(text):
            samples = self.synthesize_piece(piece, speed)
            if audio and self.gap:
                audio.append(np.zeros(self.gap, dtype=np.float32))
            audio.append(samples)
        if not audio:
            raise ValueError("text must contain speech")
        return np.clip(np.concatenate(audio), -1, 1)

    def synthesize_wav(self, text: str, path: str | Path, speed: float = 1.0) -> Path:
        import wave

        samples = self.synthesize(text, speed)
        path = Path(path)
        path.parent.mkdir(parents=True, exist_ok=True)
        with wave.open(str(path), "wb") as out:
            out.setparams((1, 2, SAMPLE_RATE, 0, "NONE", "not compressed"))
            out.writeframes((samples * 32767).astype("<i2").tobytes())
        return path


def wav_bytes(samples: np.ndarray, sample_rate: int = SAMPLE_RATE) -> bytes:
    import io
    import wave

    buf = io.BytesIO()
    with wave.open(buf, "wb") as out:
        out.setparams((1, 2, sample_rate, 0, "NONE", "not compressed"))
        out.writeframes((np.clip(samples, -1, 1) * 32767).astype("<i2").tobytes())
    return buf.getvalue()
