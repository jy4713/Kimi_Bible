import 'dart:convert';

enum SourceType { bible, commentary, hymn, dictionary }

class SourceInfo {
  final String id; // e.g. '개역개정'
  String name; // display name (user-renamable in Settings)
  final SourceType type;
  final String assetPath; // asset path if bundled, empty if user-imported
  final String companionAssetPath; // optional bundled companion (e.g. .cmp)
  String docPath; // absolute path in documents directory after copy
  String companionPath; // copied companion file path, if any
  bool isEnabled;
  final bool isBuiltIn; // bundled with app
  bool isReading; // hymn sub-category: true = 교독문, false = 찬송가

  SourceInfo({
    required this.id,
    required this.name,
    required this.type,
    this.assetPath = '',
    this.companionAssetPath = '',
    this.docPath = '',
    this.companionPath = '',
    this.isEnabled = true,
    this.isBuiltIn = false,
    this.isReading = false,
  });

  String get effectivePath => docPath.isNotEmpty ? docPath : assetPath;
  String get effectiveCompanionPath =>
      companionPath.isNotEmpty ? companionPath : companionAssetPath;

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'type': type.index,
        'assetPath': assetPath,
        'companionAssetPath': companionAssetPath,
        'docPath': docPath,
        'companionPath': companionPath,
        'isEnabled': isEnabled,
        'isBuiltIn': isBuiltIn,
        'isReading': isReading,
      };

  factory SourceInfo.fromJson(Map<String, dynamic> j) => SourceInfo(
        id: j['id'] as String,
        name: j['name'] as String,
        type: SourceType.values[j['type'] as int],
        assetPath: j['assetPath'] as String? ?? '',
        companionAssetPath: j['companionAssetPath'] as String? ?? '',
        docPath: j['docPath'] as String? ?? '',
        companionPath: j['companionPath'] as String? ?? '',
        isEnabled: j['isEnabled'] as bool? ?? true,
        isBuiltIn: j['isBuiltIn'] as bool? ?? false,
        isReading: j['isReading'] as bool? ?? false,
      );

  static String encodeList(List<SourceInfo> list) =>
      jsonEncode(list.map((e) => e.toJson()).toList());

  static List<SourceInfo> decodeList(String raw) {
    final list = jsonDecode(raw) as List;
    return list
        .map((e) => SourceInfo.fromJson(e as Map<String, dynamic>))
        .toList();
  }
}

// ── Built-in sources that ship with the app ────────────────────────────────

// Built-in sources that ship with the app.
// Only 개역개정 / 새번역 / NIV are enabled by default; every other
// translation ships disabled so the reader stays uncluttered, and the
// user can turn them on in Settings.
final List<SourceInfo> kBuiltInBibles = [
  SourceInfo(
      id: '개역개정',
      name: '개역개정',
      type: SourceType.bible,
      assetPath: 'assets/bible/개역개정.bdb',
      isBuiltIn: true),
  SourceInfo(
      id: '새번역',
      name: '새번역',
      type: SourceType.bible,
      assetPath: 'assets/bible/새번역.bdb',
      isBuiltIn: true),
  SourceInfo(
      id: 'NIV',
      name: 'NIV',
      type: SourceType.bible,
      assetPath: 'assets/bible/NIV.bdb',
      isBuiltIn: true),
  SourceInfo(
      id: '개역한글',
      name: '개역한글',
      type: SourceType.bible,
      assetPath: 'assets/bible/개역한글.bdb',
      isBuiltIn: true,
      isEnabled: false),
  SourceInfo(
      id: '바른성경',
      name: '바른성경',
      type: SourceType.bible,
      assetPath: 'assets/bible/바른성경.bdb',
      isBuiltIn: true,
      isEnabled: false),
  SourceInfo(
      id: '쉬운성경',
      name: '쉬운성경',
      type: SourceType.bible,
      assetPath: 'assets/bible/쉬운성경.bdb',
      isBuiltIn: true,
      isEnabled: false),
  SourceInfo(
      id: '쉬울말성경',
      name: '쉬울말성경',
      type: SourceType.bible,
      assetPath: 'assets/bible/쉬울말성경.bdb',
      isBuiltIn: true,
      isEnabled: false),
  SourceInfo(
      id: '우리말성경',
      name: '우리말성경',
      type: SourceType.bible,
      assetPath: 'assets/bible/우리말성경.bdb',
      isBuiltIn: true,
      isEnabled: false),
  SourceInfo(
      id: '킹흠정역',
      name: '킹흠정역(KJV)',
      type: SourceType.bible,
      assetPath: 'assets/bible/킹흠정역.bdb',
      isBuiltIn: true,
      isEnabled: false),
  SourceInfo(
      id: '현대인의성경',
      name: '현대인의성경',
      type: SourceType.bible,
      assetPath: 'assets/bible/현대인의성경.bdb',
      isBuiltIn: true,
      isEnabled: false),
  SourceInfo(
      id: '현대어성경',
      name: '현대어성경',
      type: SourceType.bible,
      assetPath: 'assets/bible/현대어성경.bdb',
      isBuiltIn: true,
      isEnabled: false),
  SourceInfo(
      id: 'KJV1769',
      name: 'KJV (1769)',
      type: SourceType.bible,
      assetPath: 'assets/bible/KJV1769.bdb',
      isBuiltIn: true,
      isEnabled: false),
  SourceInfo(
      id: 'NET',
      name: 'NET Bible',
      type: SourceType.bible,
      assetPath: 'assets/bible/NET.bdb',
      isBuiltIn: true,
      isEnabled: false),
  SourceInfo(
      id: 'WEB',
      name: 'WEB',
      type: SourceType.bible,
      assetPath: 'assets/bible/WEB.bdb',
      isBuiltIn: true,
      isEnabled: false),
  // Strong's-numbered texts: words carry <WHxxxx>/<WGxxxx> markers that are
  // hidden in display but power tap-for-definition lookup.
  SourceInfo(
      id: '개역한글_Strong',
      name: '개역한글 Strong',
      type: SourceType.bible,
      assetPath: 'assets/bible/개역한글_Strong.sdb',
      isBuiltIn: true,
      isEnabled: false),
  SourceInfo(
      id: '개역개정_Strong',
      name: '개역개정 Strong',
      type: SourceType.bible,
      assetPath: 'assets/bible/개역개정_Strong.sdb',
      isBuiltIn: true,
      isEnabled: false),
  SourceInfo(
      id: 'KJV_Strong',
      name: 'KJV (Strong)',
      type: SourceType.bible,
      assetPath: 'assets/bible/KJV_Strong.sdb',
      isBuiltIn: true,
      isEnabled: false),
  SourceInfo(
      id: 'ESV',
      name: 'ESV',
      type: SourceType.bible,
      assetPath: 'assets/bible/ESV.bdb',
      isBuiltIn: true,
      isEnabled: false),
  SourceInfo(
      id: 'NAS2020',
      name: 'NASB 2020',
      type: SourceType.bible,
      assetPath: 'assets/bible/NAS2020.bdb',
      isBuiltIn: true,
      isEnabled: false),
];

final List<SourceInfo> kBuiltInCommentaries = [
  SourceInfo(
      id: '만나주석',
      name: '만나주석',
      type: SourceType.commentary,
      assetPath: 'assets/commentary/만나주석.cdb',
      isBuiltIn: true),
];

final List<SourceInfo> kBuiltInHymns = [
  SourceInfo(
    id: '새찬송가',
    name: '새찬송가',
    type: SourceType.hymn,
    assetPath: 'assets/hymn/새찬송가.hdb',
    companionAssetPath: 'assets/hymn/새찬송가.cmp',
    isBuiltIn: true,
    docPath: '',
  ),
  SourceInfo(
    id: '교독문',
    name: '교독문',
    type: SourceType.hymn,
    assetPath: 'assets/hymn/교독문.hdb',
    isBuiltIn: true,
    docPath: '',
    isReading: true,
  ),
];
