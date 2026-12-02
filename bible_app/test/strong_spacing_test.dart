import 'package:bible_app/models/verse.dart';
import 'package:bible_app/providers/settings_provider.dart';
import 'package:bible_app/screens/bible/verse_list_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Strong 세그먼트 구분자 보존', () {
    test('정렬된 DB: 단어 안쪽 태그는 공백 없이 이어진다', () {
      const v = Verse(
        id: 1,
        book: 42,
        chapter: 2,
        verse: 1,
        text: '그때에 가이사',
        translationId: 'test',
        rawText: '그<WG1565>때<WG2250>에<WG1096> 가이사<WG2541>',
      );
      final segs = v.strongSegments();
      expect(segs.map((s) => s.word).join(), '그때에가이사');
      // '에' 뒤 공백 하나만 있어야 한다.
      expect(segs.map((s) => s.trailing).join(), ' ');
    });

    test('형태소 분할 DB(구형): 원문 공백 그대로 유지', () {
      const v = Verse(
        id: 1,
        book: 42,
        chapter: 2,
        verse: 1,
        text: '그 때 에 가이사',
        translationId: 'test',
        rawText: '그<WG1565> 때<WG2250> 에<WG1096> 가이사<WG2541>',
      );
      final segs = v.strongSegments();
      expect(segs.map((s) => s.trailing).join(''), '   ');
    });
  });

  final cases = [
    (
      raw: '그<WG1565>때<WG2250>에<WG1096> 가이사<WG2541> 아구스도가<WG828>',
      expected: '그때에 가이사 아구스도가',
    ),
    (
      raw: '그<WG1565> 때<WG2250> 에<WG1096> 가이사<WG2541> 아구스도가<WG828>',
      expected: '그 때 에 가이사 아구스도가',
    ),
  ];
  for (final c in cases) {
    testWidgets('Strong 띄어쓰기 렌더링: ${c.expected}', (tester) async {
      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(size: Size(600, 800)),
          child: MaterialApp(
            home: Scaffold(
              body: ChangeNotifierProvider.value(
                value: SettingsProvider(),
                child: VerseListView(
                  fontSize: 16,
                  verses: [
                    Verse(
                      id: 1,
                      book: 42,
                      chapter: 2,
                      verse: 1,
                      text: c.expected,
                      translationId: 'test',
                      rawText: c.raw,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      final rich = tester.widget<RichText>(
        find.byWidgetPredicate(
          (widget) =>
              widget is RichText && widget.text.toPlainText().contains('가이사'),
        ),
      );
      // 원문 구분자를 그대로 쓰므로 출력이 띄어쓰기 그대로 유지되어야 한다.
      expect(rich.text.toPlainText(), c.expected);
    });
  }
}
