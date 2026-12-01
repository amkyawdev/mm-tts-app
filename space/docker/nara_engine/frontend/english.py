"""English letter-to-sound using the bundled CMUdict table plus a letter fallback.

Kept byte-for-byte in step with `EnglishG2p.kt` so both engines produce the same
phonemes for the same input.
"""
import gzip
import re
from pathlib import Path

_LATIN = re.compile('[A-Za-z]')
_LATIN_RUN = re.compile("[A-Za-z][A-Za-z'\\-. ]*[A-Za-z]|[A-Za-z]")
_DICT_PATH = Path(__file__).resolve().parent.parent / 'data' / 'en_dict.tsv.gz'

DIGRAPHS = {
    'sh': 'ʃ', 'ch': 'ʧ', 'th': 'θ', 'ph': 'f', 'wh': 'w', 'ck': 'k', 'ng': 'ŋ',
    'qu': 'kw', 'ee': 'i', 'oo': 'u', 'ea': 'i', 'ou': 'aʊ', 'ai': 'eɪ',
    'ay': 'eɪ', 'oa': 'oʊ', 'oi': 'ɔɪ', 'oy': 'ɔɪ', 'ar': 'ɑɹ', 'or': 'ɔɹ',
    'er': 'ɚ', 'ir': 'ɜːɹ', 'ur': 'ɜːɹ',
}
LETTERS = {
    'a': 'æ', 'b': 'b', 'c': 'k', 'd': 'd', 'e': 'ɛ', 'f': 'f', 'g': 'ɡ',
    'h': 'h', 'i': 'ɪ', 'j': 'ʤ', 'k': 'k', 'l': 'l', 'm': 'm', 'n': 'n',
    'o': 'ɑ', 'p': 'p', 'q': 'k', 'r': 'ɹ', 's': 's', 't': 't', 'u': 'ʌ',
    'v': 'v', 'w': 'w', 'x': 'ks', 'y': 'i', 'z': 'z',
}
_DOUBLED = set('bcdfglmnprst')

_dictionary: dict[str, str] | None = None


def dictionary() -> dict[str, str]:
    global _dictionary
    if _dictionary is None:
        rows: dict[str, str] = {}
        with gzip.open(_DICT_PATH, 'rt', encoding='utf-8') as fh:
            for line in fh:
                line = line.rstrip('\n')
                if not line:
                    continue
                word, _, ipa = line.partition('\t')
                if word:
                    rows[word] = ipa
        _dictionary = rows
    return _dictionary


def _letters(word: str) -> str:
    out = []
    i = 0
    while i < len(word):
        two = word[i:i + 2]
        if two in DIGRAPHS:
            out.append(DIGRAPHS[two])
            i += 2
            continue
        c = word[i]
        if c == 'e' and i == len(word) - 1 and out:
            i += 1
            continue
        if i + 2 < len(word) and word[i + 1] == c and c in _DOUBLED:
            out.append(LETTERS.get(c, ''))
            i += 2
            continue
        out.append(LETTERS.get(c, ''))
        i += 1
    return ''.join(out)


def _word(token: str) -> str:
    cleaned = token.strip(".,'- ")
    cleaned = cleaned.lower()
    if not cleaned:
        return ''
    hit = dictionary().get(cleaned)
    if hit is not None:
        return hit
    return _letters(cleaned)


def pronounce(text: str) -> str:
    words = [w for w in text.split() if w]
    if not words:
        return ' '
    return ' ' + ' '.join(_word(w) for w in words) + ' '


def to_tokens(text: str) -> str:
    if not _LATIN.search(text):
        return text
    out = []
    last = 0
    for m in _LATIN_RUN.finditer(text):
        out.append(text[last:m.start()])
        out.append(pronounce(m.group(0)))
        last = m.end()
    out.append(text[last:])
    return re.sub(' {2,}', ' ', ''.join(out)).strip()
