/// Minimal SubRip (.srt) reader: returns the spoken text of every cue.
class SrtCue {
  const SrtCue({required this.index, required this.start, required this.end, required this.text});

  final int index;
  final Duration start;
  final Duration end;
  final String text;

  Duration get duration => end - start;
}

final _timestamp = RegExp(r'(\d{1,2}):(\d{2}):(\d{2})[,.](\d{1,3})\s*-->\s*(\d{1,2}):(\d{2}):(\d{2})[,.](\d{1,3})');
final _tags = RegExp(r'<[^>]+>|\{\\[^}]*\}');

List<SrtCue> parseSrt(String raw) {
  final blocks = raw
      .replaceAll('\r\n', '\n')
      .replaceAll('\r', '\n')
      .split(RegExp(r'\n\s*\n'));
  final cues = <SrtCue>[];
  for (final block in blocks) {
    final lines = block.split('\n').where((l) => l.trim().isNotEmpty).toList();
    if (lines.isEmpty) continue;
    final timeIndex = lines.indexWhere((l) => _timestamp.hasMatch(l));
    if (timeIndex < 0) continue;
    final match = _timestamp.firstMatch(lines[timeIndex])!;
    Duration at(int offset) => Duration(
          hours: int.parse(match.group(offset)!),
          minutes: int.parse(match.group(offset + 1)!),
          seconds: int.parse(match.group(offset + 2)!),
          milliseconds: int.parse(match.group(offset + 3)!.padRight(3, '0')),
        );
    final body = lines
        .skip(timeIndex + 1)
        .map((l) => l.replaceAll(_tags, '').trim())
        .where((l) => l.isNotEmpty)
        .join(' ')
        .trim();
    if (body.isEmpty) continue;
    cues.add(SrtCue(
      index: cues.length + 1,
      start: at(1),
      end: at(5),
      text: body,
    ));
  }
  return cues;
}
