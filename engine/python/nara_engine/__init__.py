"""Nara Mini v1 speech engine (Burmese + English, ONNX, CPU)."""
from .engine import SAMPLE_RATE, VOICE_LABELS, VOICES, NaraEngine, split_speech, wav_bytes
from .download import DEFAULT_REPO, ensure_voices, voice_ready

__all__ = [
    "NaraEngine",
    "VOICES",
    "VOICE_LABELS",
    "SAMPLE_RATE",
    "split_speech",
    "wav_bytes",
    "ensure_voices",
    "voice_ready",
    "DEFAULT_REPO",
]
__version__ = "1.0.0"
