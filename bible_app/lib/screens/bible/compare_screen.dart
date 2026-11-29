import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../constants/app_strings.dart';
import '../../constants/book_names.dart';
import '../../models/source_info.dart';
import '../../providers/bible_provider.dart';
import '../../providers/compare_provider.dart';
import '../../providers/settings_provider.dart';
import '../../repositories/bible_repository.dart';
import '../../utils/verse_copy.dart';
import '_book_selector_dialog.dart';
import '_translation_selector.dart';
import '../../widgets/settings_action_button.dart';

/// Verse-by-verse translation comparison tab.
///
/// ONE scrollable list is used: each verse is a single row containing every
/// selected translation, so matching verses are aligned by construction and
/// scrolling is perfectly smooth — no cross-panel scroll synchronization.
///
/// - Axis.horizontal (좌우): verse number gutter + one text column per
///   translation, side by side. Row height follows the tallest translation,
///   so verse tops always line up.
/// - Axis.vertical (상하): verse number gutter + the translations stacked
///   inside the row, each prefixed with a colored [역본명] label.
///
/// No separator lines between verses, as requested.
class CompareScreen extends StatefulWidget {
  const CompareScreen({super.key});

  @override
  State<CompareScreen> createState() => CompareScreenState();
}

class CompareScreenState extends State<CompareScreen> {
  String _sourceSignature = '';
  final ScrollController _scroll = ScrollController();
  final Map<int, GlobalKey> _verseKeys = <int, GlobalKey>{};
  int? _pendingVerse;

  // Verse selection for copy/share: verse numbers of the CURRENT chapter.
  final Set<int> _selectedVerses = <int>{};
  bool _selectionMode = false;

  void _exitSelection() {
    if (_selectionMode || _selectedVerses.isNotEmpty) {
      setState(() {
        _selectionMode = false;
        _selectedVerses.clear();
      });
    }
  }

  /// Tapping a verse number toggles selection (first tap starts the mode).
  void _onVerseTap(int verseNumber) {
    setState(() {
      if (_selectedVerses.contains(verseNumber)) {
        _selectedVerses.remove(verseNumber);
      } else {
        _selectedVerses.add(verseNumber);
      }
      _selectionMode = _selectedVerses.isNotEmpty;
    });
  }

  /// 선택한 절들의 복사/공유 텍스트 — 절별로 역본 순서대로 모두 포함한다.
  String _selectedCopyText(
      CompareProvider cmp, List<SourceInfo> selectedSources) {
    final settings = context.read<SettingsProvider>();
    final strings = AppStrings(settings.appLanguage);
    final info = bookInfoOf(cmp.book);
    final bookName = strings.isKorean ? info.korean : info.english;
    final sorted = _selectedVerses.toList()..sort();
    final translations = [
      for (final s in selectedSources)
        (
          name: s.name,
          byVerse: {for (final v in cmp.versesFor(s.id)) v.verse: v.text},
        ),
    ];
    return buildCompareCopyText(
      bookName: bookName,
      chapter: cmp.chapter,
      korean: strings.isKorean,
      sortedVerseNumbers: sorted,
      translations: translations,
    );
  }

  Future<void> _copySelected(
      CompareProvider cmp, List<SourceInfo> selectedSources) async {
    final strings = AppStrings(context.read<SettingsProvider>().appLanguage);
    final text = _selectedCopyText(cmp, selectedSources);
    if (text.isEmpty) return;
    await Clipboard.setData(ClipboardData(text: text));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(strings.copiedToClipboard)),
    );
    _exitSelection();
  }

  Future<void> _shareSelected(
      CompareProvider cmp, List<SourceInfo> selectedSources) async {
    final text = _selectedCopyText(cmp, selectedSources);
    if (text.isEmpty) return;
    final box = context.findRenderObject() as RenderBox?;
    await Share.share(
      text,
      sharePositionOrigin:
          box != null ? box.localToGlobal(Offset.zero) & box.size : null,
    );
  }

  /// Called by HomeScreen whenever the Compare tab is selected, so the
  /// comparison opens at the book/chapter/verse the Bible reader is showing.
  void syncFromBible() async {
    if (!mounted) return;
    _exitSelection();
    final bible = context.read<BibleProvider>();
    final sources = context.read<SettingsProvider>().enabledBibles;
    final cmp = context.read<CompareProvider>();
    final v = bible.visibleVerse;
    await cmp.syncTo(sources, bible.book, bible.chapter);
    if (!mounted) return;
    _scrollToVerse(cmp, v);
  }

  /// Jump the list so verse [v] sits at the top. Runs post-frame (with
  /// estimates + ensureVisible) so it works right after a rebuild/navigate.
  void _scrollToVerse(CompareProvider cmp, int v) {
    _pendingVerse = v;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await Future<void>.delayed(const Duration(milliseconds: 80));
      if (!mounted || _pendingVerse != v) return;
      final estH = (cmp.axis == Axis.horizontal ? 110.0 : 150.0);
      if (_scroll.hasClients) {
        final target =
            ((v - 1) * estH).clamp(0.0, _scroll.position.maxScrollExtent);
        _scroll.jumpTo(target);
      }
      await Future<void>.delayed(const Duration(milliseconds: 80));
      if (!mounted || _pendingVerse != v) return;
      final ctx = _verseKeys[v]?.currentContext;
      if (ctx != null) {
        await Scrollable.ensureVisible(ctx,
            alignment: 0.0, duration: const Duration(milliseconds: 200));
      }
    });
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance
        .addPostFrameCallback((_) => _syncSources(initial: true));
  }

  void _syncSources({bool initial = false}) {
    if (!mounted) return;
    final settings = context.read<SettingsProvider>();
    final signature = settings.enabledBibles.map((s) => s.id).join('|');
    if (initial || signature != _sourceSignature) {
      _sourceSignature = signature;
      context.read<CompareProvider>().syncWithSources(settings.enabledBibles);
    }
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final settings = Provider.of<SettingsProvider>(context, listen: true);
    final signature = settings.enabledBibles.map((s) => s.id).join('|');
    if (signature != _sourceSignature) {
      _sourceSignature = signature;
      WidgetsBinding.instance.addPostFrameCallback((_) => _syncSources());
    }
  }

  void _prevChapter(CompareProvider cmp, List<SourceInfo> sources) {
    _exitSelection();
    _pendingVerse = null;
    _verseKeys.clear();
    if (cmp.chapter > 1) {
      cmp.navigate(sources, cmp.book, cmp.chapter - 1);
    } else if (cmp.book > 1) {
      final info = bookInfoOf(cmp.book - 1);
      cmp.navigate(sources, info.number, info.chapters);
    }
  }

  void _nextChapter(CompareProvider cmp, List<SourceInfo> sources) {
    _exitSelection();
    _pendingVerse = null;
    _verseKeys.clear();
    final info = bookInfoOf(cmp.book);
    if (cmp.chapter < info.chapters) {
      cmp.navigate(sources, cmp.book, cmp.chapter + 1);
    } else if (cmp.book < 66) {
      cmp.navigate(sources, cmp.book + 1, 1);
    }
  }

  Future<void> _selectBook(
      CompareProvider cmp, List<SourceInfo> sources) async {
    // Verse counts come from the first currently-selected translation.
    SourceInfo? src;
    for (final id in cmp.selectedIds) {
      if (sources.any((s) => s.id == id)) {
        src = sources.firstWhere((s) => s.id == id);
        break;
      }
    }
    final result = await showDialog<Map<String, int>>(
      context: context,
      builder: (_) => BookSelectorDialog(
        currentBook: cmp.book,
        currentChapter: cmp.chapter,
        currentVerse: _pendingVerse ?? 1,
        verseCountProvider: src == null
            ? null
            : (b, c) => BibleRepository.instance.maxVerse(src!, b, c),
      ),
    );
    if (result != null && mounted) {
      final book = result['book']!;
      final chapter = result['chapter']!;
      final verse = result['verse'];
      if (book == cmp.book && chapter == cmp.chapter) {
        // Same chapter: just scroll to the chosen verse.
        if (verse != null) _scrollToVerse(cmp, verse);
        return;
      }
      _exitSelection();
      _verseKeys.clear();
      if (verse != null) {
        // Keep the pending-verse scroll target across the rebuild.
        _scrollToVerse(cmp, verse);
      } else {
        _pendingVerse = null;
      }
      cmp.navigate(sources, book, chapter);
    }
  }

  /// First currently-selected translation (used for verse counts).
  SourceInfo? _firstSelectedSource(
      CompareProvider cmp, List<SourceInfo> sources) {
    for (final id in cmp.selectedIds) {
      if (sources.any((s) => s.id == id)) {
        return sources.firstWhere((s) => s.id == id);
      }
    }
    return null;
  }

  /// Chapter-button handler: chapter grid of the CURRENT book, then verse.
  Future<void> _selectChapter(
      CompareProvider cmp, List<SourceInfo> sources) async {
    final src = _firstSelectedSource(cmp, sources);
    final result = await showChapterVersePicker(
      context,
      book: bookInfoOf(cmp.book),
      currentChapter: cmp.chapter,
      verseCountProvider: src == null
          ? null
          : (b, c) => BibleRepository.instance.maxVerse(src, b, c),
      currentVerse: _pendingVerse ?? 1,
    );
    if (result != null && mounted) {
      final chapter = result['chapter']!;
      final verse = result['verse'];
      if (chapter == cmp.chapter) {
        // Same chapter: just scroll to the chosen verse.
        if (verse != null) _scrollToVerse(cmp, verse);
        return;
      }
      _exitSelection();
      _verseKeys.clear();
      if (verse != null) {
        // Keep the pending-verse scroll target across the rebuild.
        _scrollToVerse(cmp, verse);
      } else {
        _pendingVerse = null;
      }
      cmp.navigate(sources, cmp.book, chapter);
    }
  }

  /// Verse-button handler: verse grid of the current chapter only.
  Future<void> _selectVerseOnly(
      CompareProvider cmp, List<SourceInfo> sources) async {
    final src = _firstSelectedSource(cmp, sources);
    if (src == null) return;
    final verseCount =
        await BibleRepository.instance.maxVerse(src, cmp.book, cmp.chapter);
    if (!mounted || verseCount <= 0) return;
    final v = await showDialog<int>(
      context: context,
      builder: (_) => VerseSelectorDialog(
        verseCount: verseCount,
        currentVerse: _pendingVerse ?? 1,
      ),
    );
    if (v != null && mounted) _scrollToVerse(cmp, v);
  }

  Future<void> _selectTranslations(
      CompareProvider cmp, List<SourceInfo> sources) async {
    final strings = AppStrings(context.read<SettingsProvider>().appLanguage);
    final ids = await showCompareTranslationPicker(
      context,
      allSources: sources,
      selectedIds: cmp.selectedIds,
      strings: strings,
      // Live-apply (debounced in the sheet) — no Apply button.
      onSelectionChanged: (newIds) => cmp.setSelectedIds(newIds, sources),
    );
    if (ids != null && mounted) {
      await cmp.setSelectedIds(ids, sources);
    }
  }

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsProvider>();
    final cmp = context.watch<CompareProvider>();
    final sources = settings.enabledBibles;
    final strings = AppStrings(settings.appLanguage);
    final bookInfo = bookInfoOf(cmp.book);

    final selectedSources = <SourceInfo>[
      for (final id in cmp.selectedIds)
        if (sources.any((s) => s.id == id))
          sources.firstWhere((s) => s.id == id),
    ];

    // Title pieces: the book name is ALWAYS shown Korean / English, like
    // the reader header; chapter / verse go on a second line when the
    // single line would not fit (same behaviour as the Bible screen).
    final bookKE = '${bookInfo.korean} / ${bookInfo.english}';
    final chLabel = strings.chapterLabel(cmp.chapter);
    final vLabel = strings.verseLabel(_pendingVerse ?? 1);
    final titleStyle = Theme.of(context)
        .textTheme
        .titleMedium
        ?.copyWith(fontWeight: FontWeight.bold);
    double measure(String s) {
      final tp = TextPainter(
        text: TextSpan(text: s, style: titleStyle),
        maxLines: 1,
        textDirection: TextDirection.ltr,
      )..layout();
      return tp.width;
    }

    const buttonPad = 12.0; // horizontal padding per TextButton (6×2)
    const extraW = buttonPad * 3 + 96; // paddings + chevrons
    final contentsW = measure(bookKE) + measure(chLabel) + measure(vLabel);
    // Three action icons (layout, translations, settings) on the right.
    final availW = MediaQuery.of(context).size.width - 156;
    final oneLine = contentsW + extraW <= availW;
    final scaler = MediaQuery.textScalerOf(context);
    final lineH = scaler.scale(titleStyle?.fontSize ?? 16) * 1.35;
    final toolbarHeight = oneLine ? null : (lineH * 2 + 34).clamp(64.0, 170.0);

    final bookBtn = TextButton(
      onPressed: sources.isEmpty ? null : () => _selectBook(cmp, sources),
      style: TextButton.styleFrom(
          padding: const EdgeInsets.symmetric(horizontal: 6),
          minimumSize: Size.zero,
          tapTargetSize: MaterialTapTargetSize.shrinkWrap),
      child: Text(
        bookKE,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: titleStyle,
      ),
    );
    final chBtn = TextButton(
      onPressed: sources.isEmpty ? null : () => _selectChapter(cmp, sources),
      style: TextButton.styleFrom(
          padding: const EdgeInsets.symmetric(horizontal: 6),
          minimumSize: Size.zero,
          tapTargetSize: MaterialTapTargetSize.shrinkWrap),
      child: Text(chLabel, style: titleStyle),
    );
    final vBtn = TextButton(
      onPressed: sources.isEmpty ? null : () => _selectVerseOnly(cmp, sources),
      style: TextButton.styleFrom(
          padding: const EdgeInsets.symmetric(horizontal: 6),
          minimumSize: Size.zero,
          tapTargetSize: MaterialTapTargetSize.shrinkWrap),
      child: Text(vLabel, style: titleStyle),
    );
    final prevBtn = IconButton(
      icon: const Icon(Icons.chevron_left),
      tooltip: strings.previousChapter,
      onPressed: () => _prevChapter(cmp, sources),
    );
    final nextBtn = IconButton(
      icon: const Icon(Icons.chevron_right),
      tooltip: strings.nextChapter,
      onPressed: () => _nextChapter(cmp, sources),
    );

    return Scaffold(
      appBar: AppBar(
        titleSpacing: 4,
        toolbarHeight: toolbarHeight,
        title: oneLine
            ? Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Flexible(child: bookBtn),
                  chBtn,
                  vBtn,
                  prevBtn,
                  nextBtn,
                ],
              )
            : Padding(
                // Nudge the two-line title down so the first line is not
                // clipped by the status bar / app bar edge.
                padding: const EdgeInsets.only(top: 8, bottom: 2),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [Flexible(child: bookBtn)],
                    ),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [chBtn, vBtn, prevBtn, nextBtn],
                    ),
                  ],
                ),
              ),
        actions: [
          // Layout toggle: side-by-side <-> stacked-per-verse
          IconButton(
            icon: Icon(cmp.axis == Axis.horizontal
                ? Icons.view_column_outlined
                : Icons.view_agenda_outlined),
            tooltip: strings.layoutTooltip,
            onPressed: () => cmp.setAxis(
                cmp.axis == Axis.horizontal ? Axis.vertical : Axis.horizontal),
          ),
          // Translation multi-select
          IconButton(
            icon: const Icon(Icons.library_add_check_outlined),
            tooltip: strings.compareTranslationSelection,
            onPressed: () => _selectTranslations(cmp, sources),
          ),
          const SettingsActionButton(),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: sources.isEmpty
                ? Center(child: Text(strings.noData))
                : cmp.loading
                    ? const Center(child: CircularProgressIndicator())
                    : cmp.error != null
                        ? Center(
                            child: Padding(
                              padding: const EdgeInsets.all(24),
                              child: Text(
                                strings.errorLabel(cmp.error!),
                                style: TextStyle(
                                    color: Theme.of(context).colorScheme.error),
                              ),
                            ),
                          )
                        : _CompareVerseList(
                            // Keyed by chapter so a chapter change always
                            // starts at the top of the list.
                            key: ValueKey('${cmp.book}:${cmp.chapter}'),
                            cmp: cmp,
                            sources: selectedSources,
                            fontSize: settings.fontSize,
                            lineHeight: settings.lineHeight,
                            verseSpacing: settings.verseSpacing,
                            scrollController: _scroll,
                            verseKeys: _verseKeys,
                            selectedVerses: _selectedVerses,
                            onVerseTap: _onVerseTap,
                          ),
          ),
          if (_selectionMode)
            SafeArea(
              child: Container(
                color: Theme.of(context).colorScheme.surfaceContainerHighest,
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        strings.selectedVersesCount(_selectedVerses.length),
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.copy_outlined, size: 20),
                      tooltip: strings.copy,
                      onPressed: () => _copySelected(cmp, selectedSources),
                    ),
                    IconButton(
                      icon: const Icon(Icons.share_outlined, size: 20),
                      tooltip: strings.share,
                      onPressed: () => _shareSelected(cmp, selectedSources),
                    ),
                    TextButton(
                      onPressed: _exitSelection,
                      child: Text(strings.cancel),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// The single scrollable verse list. Each verse is one row containing all
/// translations, so alignment is guaranteed by the layout itself.
class _CompareVerseList extends StatelessWidget {
  final CompareProvider cmp;
  final List<SourceInfo> sources;
  final double fontSize;
  final double lineHeight;
  final double verseSpacing;
  final ScrollController scrollController;
  final Map<int, GlobalKey> verseKeys;

  /// Currently selected verse numbers (selection mode).
  final Set<int> selectedVerses;

  /// Verse-number tap: toggles selection.
  final void Function(int verseNumber)? onVerseTap;

  const _CompareVerseList({
    super.key,
    required this.cmp,
    required this.sources,
    required this.fontSize,
    required this.lineHeight,
    required this.verseSpacing,
    required this.scrollController,
    required this.verseKeys,
    this.selectedVerses = const {},
    this.onVerseTap,
  });

  // Colored label tints, one per selected translation (cycled).
  static const List<Color> _tints = [
    Color(0xFFE91E63), // pink
    Color(0xFFFF9800), // orange
    Color(0xFF009688), // teal
    Color(0xFF3F51B5), // indigo
  ];

  /// The exact span [_translationText] renders for one translation
  /// (label only, when [text] is null).
  TextSpan _spanFor(int index, String? text, TextStyle bodyStyle) {
    final color = _tints[index % _tints.length];
    final label = sources[index].name;
    return TextSpan(
      children: [
        TextSpan(
          text: '[$label] ',
          style: TextStyle(
            fontSize: fontSize,
            height: lineHeight,
            fontWeight: FontWeight.bold,
            color: color,
          ),
        ),
        TextSpan(text: text ?? '', style: bodyStyle),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    // verse number -> text, per translation.
    final maps = <Map<int, String>>[
      for (final s in sources)
        {for (final v in cmp.versesFor(s.id)) v.verse: v.text},
    ];
    final maxVerse = maps.fold<int>(
        0, (m, map) => map.keys.fold(m, (a, k) => k > a ? k : a));

    // 사용자 지정 읽기 글자 색 적용 ([역본이름] 강조색은 그대로 둔다).
    // 이 watch로 글자 색 변경 시 본문이 다시 그려진다.
    context.watch<SettingsProvider>().customTextColor;
    // 절 번호도 본문과 동일한 글자 크기와 줄 높이를 사용한다. 같은 높이의
    // 첫 줄을 Row의 시작 위치에 그대로 놓으므로 글자 크기를 바꿔도 어긋나지
    // 않는다.
    final numberStyle = TextStyle(
      fontSize: fontSize,
      height: lineHeight,
      fontWeight: FontWeight.bold,
      color: Theme.of(context).colorScheme.primary,
    );
    final colCount = sources.length;
    final numberPainter = TextPainter(
      text: TextSpan(text: '$maxVerse', style: numberStyle),
      maxLines: 1,
      textDirection: TextDirection.ltr,
      textScaler: MediaQuery.textScalerOf(context),
    )..layout();
    final numberWidth =
        numberPainter.width + 8 < 34 ? 34.0 : numberPainter.width + 8;

    return ListView.builder(
      controller: scrollController,
      padding: const EdgeInsets.fromLTRB(8, 8, 8, 8),
      itemCount: maxVerse,
      itemBuilder: (_, i) {
        final verseNumber = i + 1;
        final firstText = maps[0][verseNumber];
        final numberTop =
            firstText == null && cmp.axis == Axis.vertical && colCount > 1
                ? 6.0
                : 0.0;
        return Container(
          key: verseKeys[verseNumber] ??= GlobalKey(),
          color: selectedVerses.contains(verseNumber)
              ? Theme.of(context)
                  .colorScheme
                  .primaryContainer
                  .withValues(alpha: 0.55)
              : Colors.transparent,
          child: Padding(
          padding: EdgeInsets.symmetric(vertical: 5 * verseSpacing),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: numberWidth,
                child: Padding(
                  padding: EdgeInsets.only(left: 2, top: numberTop),
                  child: InkWell(
                    onTap: onVerseTap == null
                        ? null
                        : () => onVerseTap!(verseNumber),
                    borderRadius: BorderRadius.circular(4),
                    child: Padding(
                      padding:
                          const EdgeInsets.symmetric(horizontal: 2, vertical: 2),
                      child: Text(
                        '$verseNumber',
                        maxLines: 1,
                        softWrap: false,
                        style: numberStyle,
                      ),
                    ),
                  ),
                ),
              ),
              Expanded(
                child: cmp.axis == Axis.horizontal
                    ? Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          for (int t = 0; t < sources.length; t++)
                            Expanded(
                              child: _translationText(
                                context,
                                t,
                                maps[t][verseNumber],
                                left: t > 0,
                              ),
                            ),
                        ],
                      )
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          for (int t = 0; t < sources.length; t++)
                            _translationText(
                              context,
                              t,
                              maps[t][verseNumber],
                              top: t > 0,
                            ),
                        ],
                      ),
              ),
            ],
          ),
          ),
        );
      },
    );
  }

  Widget _translationText(BuildContext context, int index, String? text,
      {bool left = false, bool top = false}) {
    final customTextColor = context.watch<SettingsProvider>().customTextColor;
    final bodyStyle =
        TextStyle(fontSize: fontSize, height: lineHeight, color: customTextColor);

    Widget content = text == null
        ? const SizedBox.shrink()
        : Text.rich(_spanFor(index, text, bodyStyle));

    if (left) {
      content = Padding(
        padding: const EdgeInsets.only(left: 8),
        child: content,
      );
    } else if (top) {
      content = Padding(
        padding: const EdgeInsets.only(top: 6),
        child: content,
      );
    }
    return content;
  }
}
