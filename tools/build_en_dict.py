"""Build the bundled English pronunciation table for the Kotlin engine.

Reads cmudict.dict and writes a gzipped `word<TAB>ipa` table that the Android
engine loads as an asset. ARPAbet is mapped to the IPA symbols used by the
Nara Mini v1 vocabulary.
"""
from __future__ import annotations

import gzip
import sys
from pathlib import Path

ARPA = {
    "AA": "ɑ", "AE": "æ", "AH": "ʌ", "AO": "ɔ", "AW": "aʊ", "AY": "aɪ",
    "B": "b", "CH": "ʧ", "D": "d", "DH": "ð", "EH": "ɛ", "ER": "ɜː",
    "EY": "eɪ", "F": "f", "G": "ɡ", "HH": "h", "IH": "ɪ", "IY": "i",
    "JH": "ʤ", "K": "k", "L": "l", "M": "m", "N": "n", "NG": "ŋ",
    "OW": "oʊ", "OY": "ɔɪ", "P": "p", "R": "ɹ", "S": "s", "SH": "ʃ",
    "T": "t", "TH": "θ", "UH": "ʊ", "UW": "u", "V": "v", "W": "w",
    "Y": "j", "Z": "z", "ZH": "ʒ",
}


def to_ipa(phones: list[str]) -> str:
    out: list[str] = []
    for phone in phones:
        stress = ""
        base = phone
        if base and base[-1].isdigit():
            digit = base[-1]
            base = base[:-1]
            if digit == "1":
                stress = "ˈ"
            elif digit == "2":
                stress = "ˌ"
        if base == "AH" and phone.endswith("0"):
            ipa = "ə"
        elif base == "ER" and phone.endswith("0"):
            ipa = "ɚ"
        else:
            ipa = ARPA.get(base)
        if ipa is None:
            continue
        out.append(stress + ipa)
    return "".join(out)


def main() -> int:
    src = Path(sys.argv[1] if len(sys.argv) > 1 else "cmudict.dict")
    dst = Path(sys.argv[2] if len(sys.argv) > 2 else "en_dict.tsv.gz")
    rows: dict[str, str] = {}
    for line in src.read_text(encoding="utf-8", errors="ignore").splitlines():
        if not line or line.startswith(";;;"):
            continue
        word, _, rest = line.partition(" ")
        if "(" in word:
            continue
        ipa = to_ipa(rest.split())
        if ipa:
            rows.setdefault(word.lower(), ipa)
    body = "".join(f"{word}\t{rows[word]}\n" for word in sorted(rows))
    with gzip.open(dst, "wt", encoding="utf-8", compresslevel=9) as fh:
        fh.write(body)
    print(f"{len(rows)} words -> {dst} ({dst.stat().st_size / 1024:.0f} KiB)")
    if len(sys.argv) > 3:
        plain = Path(sys.argv[3])
        plain.write_text(body, encoding="utf-8")
        print(f"plain copy -> {plain} ({plain.stat().st_size / 1024:.0f} KiB)")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
