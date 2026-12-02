class Verse {
  final int id;
  final int book;
  final int chapter;
  final int verse;
  final String text;
  final String translationId;

  /// Original DB text before tag stripping. For Strong's-enabled sources
  /// (.sdb) this keeps the embedded `<WH7225>`-style markers so words can be
  /// tapped for dictionary lookup; empty for plain sources when not provided.
  final String rawText;

  const Verse({
    required this.id,
    required this.book,
    required this.chapter,
    required this.verse,
    required this.text,
    required this.translationId,
    this.rawText = '',
  });

  static String _stripHtml(String raw) =>
      raw.replaceAll(RegExp(r'<[^>]+>'), '');

  /// Whether this verse carries Strong's number markers.
  bool get hasStrong => rawText.contains('<W');

  /// Matches an embedded Strong's marker, e.g. `<WH7225>` (Hebrew) or
  /// `<WG430>` (Greek); captures the code without the leading `W`.
  static final RegExp _strongRe = RegExp(r'<W([HG]\d+)>');

  /// Splits [rawText] into word segments paired with their Strong's code
  /// (null for trailing punctuation/words without a marker).
  ///
  /// Each segment keeps [WordSegment.trailing]: the original separator that
  /// followed it in [rawText] (usually a space). Re-inserting the separators
  /// verbatim — instead of a space after every word — preserves the source
  /// spacing: aligned DBs keep '그때에' glued while whole-word DBs keep their
  /// normal spaces.
  List<WordSegment> strongSegments() {
    final result = <WordSegment>[];
    var index = 0;
    for (final m in _strongRe.allMatches(rawText)) {
      final chunk = _stripHtml(rawText.substring(index, m.start));
      final word = chunk.trimLeft();
      final sep = chunk.substring(0, chunk.length - word.length);
      if (result.isNotEmpty && sep.isNotEmpty) {
        final last = result.last;
        result[result.length - 1] =
            WordSegment(last.word, last.strongCode, sep);
      }
      if (word.isNotEmpty) {
        result.add(WordSegment(word, m.group(1)));
      } else if (result.isNotEmpty && result.last.strongCode == null) {
        // 연속 태그(빈 칸)의 코드는 앞 단어에 합친다.
        final last = result.last;
        result[result.length - 1] =
            WordSegment(last.word, last.strongCode ?? m.group(1), last.trailing);
      }
      index = m.end;
    }
    final tail = _stripHtml(rawText.substring(index));
    if (result.isNotEmpty) {
      final last = result.last;
      result[result.length - 1] = WordSegment(last.word, last.strongCode, tail);
    } else if (tail.trim().isNotEmpty) {
      result.add(WordSegment(tail.trim(), null));
    }
    return result;
  }

  factory Verse.fromMap(Map<String, dynamic> map, String translationId) {
    final raw = map['btext'] as String? ?? '';
    return Verse(
      id: map['id'] as int? ?? 0,
      book: map['book'] as int? ?? 0,
      chapter: map['chapter'] as int? ?? 0,
      verse: map['verse'] as int? ?? 0,
      text: _stripHtml(raw),
      translationId: translationId,
      rawText: raw,
    );
  }
}

/// A single word together with its optional Strong's dictionary code and the
/// original separator that followed it in the verse text.
class WordSegment {
  final String word;
  final String? strongCode; // e.g. 'H7225' (Hebrew) or 'G430' (Greek)
  final String trailing; // 원문에서 이 단어 뒤에 오던 구분자 (보통 공백)
  const WordSegment(this.word, this.strongCode, [this.trailing = '']);
}
