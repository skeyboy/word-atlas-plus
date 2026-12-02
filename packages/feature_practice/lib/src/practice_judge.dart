import 'dart:math';

/// 线上 Practice 逐词判定的纯 Dart 移植（practice-reading.md §1.4/§1.5）。
///
/// 英美变体表 [kPracticeVariantPairs] 已含线上私有表 256 条 + 历史规则补充 139 条
/// （共 395 条）；业务方仍可通过 [judgePracticeWords] 的 `variantPairs` 整体替换。

/// 内置英美拼写变体（key 为英式，value 为归一后的美式拼写；两方向都算对）。
///
/// 线上私有表通过 `Practice-DM6qrVNA.js` 抓取还原（见文档末尾数据来源记录）；
/// [judgePracticeWords] 的 `variantPairs` 参数可整体替换本表。
const Map<String, String> kPracticeVariantPairs = {
  // ==== 来源 A：线上 Practice-DM6qrVNA.js 私有表（2026-12-02 抓取，256 条）====
  // 线上代码对每条同时写入 [英式, 美式] 与 [美式, 美式]；本表只存英式 key → 美式 value，
  // 美式输入通过 _variantReverse 归一到同一 key，variant 标记仍按原文差异判定。
  // A1 -our/-or（60 条）
  'armour': 'armor',
  'armoured': 'armored',
  'armours': 'armors',
  'behaviour': 'behavior',
  'behavioural': 'behavioral',
  'behaviours': 'behaviors',
  'colour': 'color',
  'coloured': 'colored',
  'colourful': 'colorful',
  'colouring': 'coloring',
  'colourless': 'colorless',
  'colours': 'colors',
  'dishonour': 'dishonor',
  'dishonoured': 'dishonored',
  'dishonouring': 'dishonoring',
  'dishonours': 'dishonors',
  'endeavour': 'endeavor',
  'endeavoured': 'endeavored',
  'endeavouring': 'endeavoring',
  'endeavours': 'endeavors',
  'favour': 'favor',
  'favourable': 'favorable',
  'favourably': 'favorably',
  'favoured': 'favored',
  'favouring': 'favoring',
  'favourite': 'favorite',
  'favourites': 'favorites',
  'favours': 'favors',
  'flavour': 'flavor',
  'flavoured': 'flavored',
  'flavouring': 'flavoring',
  'flavours': 'flavors',
  'glamour': 'glamor',
  'harbour': 'harbor',
  'harboured': 'harbored',
  'harbouring': 'harboring',
  'harbours': 'harbors',
  'honour': 'honor',
  'honourable': 'honorable',
  'honoured': 'honored',
  'honouring': 'honoring',
  'honours': 'honors',
  'humour': 'humor',
  'humours': 'humors',
  'labour': 'labor',
  'laboured': 'labored',
  'labouring': 'laboring',
  'labours': 'labors',
  'neighbour': 'neighbor',
  'neighbourhood': 'neighborhood',
  'neighbourhoods': 'neighborhoods',
  'neighbours': 'neighbors',
  'odour': 'odor',
  'odours': 'odors',
  'rumour': 'rumor',
  'rumours': 'rumors',
  'tumour': 'tumor',
  'tumours': 'tumors',
  'vapour': 'vapor',
  'vapours': 'vapors',
  // A2 -ise/-ize、-yse/-yze 及词形变化（149 条）
  'agonise': 'agonize',
  'agonised': 'agonized',
  'agonises': 'agonizes',
  'agonising': 'agonizing',
  'analyse': 'analyze',
  'analysed': 'analyzed',
  'analyses': 'analyzes',
  'analysing': 'analyzing',
  'apologise': 'apologize',
  'apologised': 'apologized',
  'apologises': 'apologizes',
  'apologising': 'apologizing',
  'authorise': 'authorize',
  'authorised': 'authorized',
  'authorises': 'authorizes',
  'authorising': 'authorizing',
  'characterise': 'characterize',
  'characterised': 'characterized',
  'characterises': 'characterizes',
  'characterising': 'characterizing',
  'civilisation': 'civilization',
  'civilisations': 'civilizations',
  'civilise': 'civilize',
  'civilised': 'civilized',
  'civilises': 'civilizes',
  'civilising': 'civilizing',
  'computerisation': 'computerization',
  'computerise': 'computerize',
  'computerised': 'computerized',
  'computerises': 'computerizes',
  'computerising': 'computerizing',
  'criticise': 'criticize',
  'criticised': 'criticized',
  'criticises': 'criticizes',
  'criticising': 'criticizing',
  'dramatise': 'dramatize',
  'dramatised': 'dramatized',
  'dramatises': 'dramatizes',
  'dramatising': 'dramatizing',
  'emphasise': 'emphasize',
  'emphasised': 'emphasized',
  'emphasises': 'emphasizes',
  'emphasising': 'emphasizing',
  'generalisation': 'generalization',
  'generalisations': 'generalizations',
  'globalise': 'globalize',
  'globalised': 'globalized',
  'globalises': 'globalizes',
  'globalising': 'globalizing',
  'industrialise': 'industrialize',
  'industrialised': 'industrialized',
  'industrialises': 'industrializes',
  'industrialising': 'industrializing',
  'jeopardise': 'jeopardize',
  'jeopardised': 'jeopardized',
  'jeopardises': 'jeopardizes',
  'jeopardising': 'jeopardizing',
  'materialise': 'materialize',
  'materialised': 'materialized',
  'materialises': 'materializes',
  'materialising': 'materializing',
  'maximise': 'maximize',
  'maximised': 'maximized',
  'maximises': 'maximizes',
  'maximising': 'maximizing',
  'mobilise': 'mobilize',
  'mobilised': 'mobilized',
  'mobilises': 'mobilizes',
  'mobilising': 'mobilizing',
  'modernise': 'modernize',
  'modernised': 'modernized',
  'modernises': 'modernizes',
  'modernising': 'modernizing',
  'monopolise': 'monopolize',
  'monopolised': 'monopolized',
  'monopolises': 'monopolizes',
  'monopolising': 'monopolizing',
  'neutralise': 'neutralize',
  'neutralised': 'neutralized',
  'neutralises': 'neutralizes',
  'neutralising': 'neutralizing',
  'normalisation': 'normalization',
  'organisation': 'organization',
  'organisational': 'organizational',
  'organisations': 'organizations',
  'organise': 'organize',
  'organised': 'organized',
  'organiser': 'organizer',
  'organisers': 'organizers',
  'organises': 'organizes',
  'organising': 'organizing',
  'oxidise': 'oxidize',
  'oxidised': 'oxidized',
  'oxidises': 'oxidizes',
  'oxidising': 'oxidizing',
  'paralyse': 'paralyze',
  'paralysed': 'paralyzed',
  'paralyses': 'paralyzes',
  'paralysing': 'paralyzing',
  'plagiarise': 'plagiarize',
  'plagiarised': 'plagiarized',
  'plagiarises': 'plagiarizes',
  'plagiarising': 'plagiarizing',
  'popularise': 'popularize',
  'popularised': 'popularized',
  'popularises': 'popularizes',
  'popularising': 'popularizing',
  'realisation': 'realization',
  'realisations': 'realizations',
  'realise': 'realize',
  'realised': 'realized',
  'realises': 'realizes',
  'realising': 'realizing',
  'recognise': 'recognize',
  'recognised': 'recognized',
  'recognises': 'recognizes',
  'recognising': 'recognizing',
  'specialise': 'specialize',
  'specialised': 'specialized',
  'specialises': 'specializes',
  'specialising': 'specializing',
  'stabilise': 'stabilize',
  'stabilised': 'stabilized',
  'stabilises': 'stabilizes',
  'stabilising': 'stabilizing',
  'subsidise': 'subsidize',
  'subsidised': 'subsidized',
  'subsidises': 'subsidizes',
  'subsidising': 'subsidizing',
  'summarise': 'summarize',
  'summarised': 'summarized',
  'summarises': 'summarizes',
  'summarising': 'summarizing',
  'sympathise': 'sympathize',
  'sympathised': 'sympathized',
  'sympathises': 'sympathizes',
  'sympathising': 'sympathizing',
  'tantalise': 'tantalize',
  'tantalised': 'tantalized',
  'tantalises': 'tantalizes',
  'tantalising': 'tantalizing',
  'utilise': 'utilize',
  'utilised': 'utilized',
  'utilises': 'utilizes',
  'utilising': 'utilizing',
  'visualise': 'visualize',
  'visualised': 'visualized',
  'visualises': 'visualizes',
  'visualising': 'visualizing',
  // A3 双写 l → l（8 条）
  'cancelled': 'canceled',
  'cancelling': 'canceling',
  'labelled': 'labeled',
  'labelling': 'labeling',
  'travelled': 'traveled',
  'traveller': 'traveler',
  'travellers': 'travelers',
  'travelling': 'traveling',
  // A4 -re/-er（7 条）
  'centimetre': 'centimeter',
  'centre': 'center',
  'kilometre': 'kilometer',
  'litre': 'liter',
  'metre': 'meter',
  'millimetre': 'millimeter',
  'theatre': 'theater',
  // A5 其它不规则（32 条）
  'catalogue': 'catalog',
  'catalogues': 'catalogs',
  'centimetres': 'centimeters',
  'centred': 'centered',
  'centres': 'centers',
  'centring': 'centering',
  'defence': 'defense',
  'defences': 'defenses',
  'dialogue': 'dialog',
  'dialogues': 'dialogs',
  'gramme': 'gram',
  'grammes': 'grams',
  'grey': 'gray',
  'greys': 'grays',
  'jewellery': 'jewelry',
  'kilogramme': 'kilogram',
  'kilogrammes': 'kilograms',
  'kilometres': 'kilometers',
  'litres': 'liters',
  'metres': 'meters',
  'millimetres': 'millimeters',
  'offence': 'offense',
  'offences': 'offenses',
  'practise': 'practice',
  'practised': 'practiced',
  'practises': 'practices',
  'practising': 'practicing',
  'pretence': 'pretense',
  'pretences': 'pretenses',
  'programme': 'program',
  'programmes': 'programs',
  'theatres': 'theaters',
  // ==== 来源 B：历史内置表补充（139 条，非线上原表，按权威英美拼写规则补全）====
  'aeroplane': 'airplane',
  'aluminium': 'aluminum',
  'appal': 'appall',
  'ardour': 'ardor',
  'axe': 'ax',
  'calibre': 'caliber',
  'candour': 'candor',
  'capitalise': 'capitalize',
  'caramelise': 'caramelize',
  'carbonise': 'carbonize',
  'catalyse': 'catalyze',
  'cauterise': 'cauterize',
  'chilli': 'chili',
  'clamour': 'clamor',
  'collectivise': 'collectivize',
  'commercialise': 'commercialize',
  'communise': 'communize',
  'cosy': 'cozy',
  'crystalise': 'crystallize',
  'customise': 'customize',
  'decentralise': 'decentralize',
  'demeanour': 'demeanor',
  'democratise': 'democratize',
  'denationalise': 'denationalize',
  'depersonalise': 'depersonalize',
  'desensitise': 'desensitize',
  'digitalise': 'digitalize',
  'disorganise': 'disorganize',
  'doughnut': 'donut',
  'draught': 'draft',
  'enamelled': 'enameled',
  'enamour': 'enamor',
  'enrol': 'enroll',
  'enrolment': 'enrollment',
  'equalise': 'equalize',
  'eulogise': 'eulogize',
  'evangelise': 'evangelize',
  'familiarise': 'familiarize',
  'feminise': 'feminize',
  'fertilise': 'fertilize',
  'fervour': 'fervor',
  'fibre': 'fiber',
  'finalise': 'finalize',
  'formalise': 'formalize',
  'fossilise': 'fossilize',
  'fulfil': 'fulfill',
  'fulfilment': 'fulfillment',
  'gaol': 'jail',
  'generalise': 'generalize',
  'harmonise': 'harmonize',
  'hospitalise': 'hospitalize',
  'humanise': 'humanize',
  'hydrolyse': 'hydrolyze',
  'idealise': 'idealize',
  'immobilise': 'immobilize',
  'immortalise': 'immortalize',
  'initialise': 'initialize',
  'instalment': 'installment',
  'institutionalise': 'institutionalize',
  'intellectualise': 'intellectualize',
  'internationalise': 'internationalize',
  'itemise': 'itemize',
  'judgement': 'judgment',
  'kerb': 'curb',
  'legalise': 'legalize',
  'liberalise': 'liberalize',
  'licence': 'license',
  'liquorice': 'licorice',
  'localise': 'localize',
  'lustre': 'luster',
  'magnetise': 'magnetize',
  'manoeuvre': 'maneuver',
  'mechanise': 'mechanize',
  'memorise': 'memorize',
  'militarise': 'militarize',
  'mineralise': 'mineralize',
  'miniaturise': 'miniaturize',
  'minimise': 'minimize',
  'monetise': 'monetize',
  'moralise': 'moralize',
  'motorise': 'motorize',
  'moustache': 'mustache',
  'nationalise': 'nationalize',
  'naturalise': 'naturalize',
  'normalise': 'normalize',
  'ochre': 'ocher',
  'omelette': 'omelet',
  'optimise': 'optimize',
  'orthopaedic': 'orthopedic',
  'paediatric': 'pediatric',
  'pallour': 'pallor',
  'patronise': 'patronize',
  'personalise': 'personalize',
  'plough': 'plow',
  'polarise': 'polarize',
  'privatise': 'privatize',
  'professionalise': 'professionalize',
  'publicise': 'publicize',
  'pyjamas': 'pajamas',
  'randomise': 'randomize',
  'rationalise': 'rationalize',
  'regularise': 'regularize',
  'reorganise': 'reorganize',
  'revitalise': 'revitalize',
  'revolutionise': 'revolutionize',
  'rigour': 'rigor',
  'romanticise': 'romanticize',
  'sabre': 'saber',
  'sanitise': 'sanitize',
  'savour': 'savor',
  'sceptic': 'skeptic',
  'sceptical': 'skeptical',
  'sceptre': 'scepter',
  'sentimentalise': 'sentimentalize',
  'serialise': 'serialize',
  'skilful': 'skillful',
  'socialise': 'socialize',
  'sombre': 'somber',
  'spectre': 'specter',
  'spiritualise': 'spiritualize',
  'splendour': 'splendor',
  'standardise': 'standardize',
  'sterilise': 'sterilize',
  'storey': 'story',
  'symbolise': 'symbolize',
  'synchronise': 'synchronize',
  'synthesise': 'synthesize',
  'systematise': 'systematize',
  'theorise': 'theorize',
  'trivialise': 'trivialize',
  'tyre': 'tire',
  'urbanise': 'urbanize',
  'valour': 'valor',
  'vigour': 'vigor',
  'vocalise': 'vocalize',
  'waggon': 'wagon',
  'westernise': 'westernize',
  'woollen': 'woolen',
  'yoghurt': 'yogurt',
};

const Map<String, String> _punctuation = {
  '。': '.',
  '，': ',',
  '、': ',',
  '？': '?',
  '！': '!',
  '：': ':',
  '；': ';',
  '（': '(',
  '）': ')',
};

final Map<String, String> _variantReverse = {
  for (final e in kPracticeVariantPairs.entries) e.value: e.key,
};

/// 为注入表构造反向映射（美式 → 英式 key），使两个方向归一到同一 key。
Map<String, String> _reverseOf(Map<String, String> pairs) => {
      for (final e in pairs.entries) e.value: e.key,
    };

/// NFKC 近似 + 中英文标点归一 + 弯引号/连字符归一 + 空白压缩 + 小写。
String normalizePracticeText(String s) {
  var out = s.replaceAllMapped(
    RegExp(r'[。，、？！：；（）]'),
    (m) => _punctuation[m[0]] ?? m[0]!,
  );
  out = out
      .replaceAll('\u2019', "'")
      .replaceAll('\u2018', "'")
      .replaceAll('\u201c', '"')
      .replaceAll('\u201d', '"')
      .replaceAll(RegExp(r'[\u2010-\u2015]'), '-')
      .replaceAll(RegExp(r'\s'), ' ');
  // 全角 ASCII → 半角（NFKC 的主要可见部分）。
  out = out.replaceAllMapped(RegExp(r'[\uFF01-\uFF5E]'), (m) {
    return String.fromCharCode(m[0]!.codeUnitAt(0) - 0xFEE0);
  });
  return out.toLowerCase();
}

/// 归一到可比较的拼写 key：小写 + 去连字符 + 英美变体归一。
///
/// [variantPairs] 为空时使用内置 [kPracticeVariantPairs]；传入其它表可
/// 覆盖/补充内置表（如业务提供的完整私有变体映射）。
String canonicalPracticeSpelling(
  String word, {
  Map<String, String>? variantPairs,
}) {
  final pairs = variantPairs ?? kPracticeVariantPairs;
  final reverse = identical(pairs, kPracticeVariantPairs)
      ? _variantReverse
      : _reverseOf(pairs);
  final w = normalizePracticeText(word).replaceAll('-', '');
  final exact = pairs[w];
  if (exact != null) return exact;
  if (reverse.containsKey(w)) return w;
  return w;
}

/// 线上 `le(s)`：按字母/数字切词，保留原文下标用于高亮。
class PracticeToken {
  const PracticeToken({
    required this.text,
    required this.start,
    required this.end,
  });

  final String text;
  final int start;
  final int end;

  /// 使用内置变体表归一；在 [judgePracticeWords] 内部使用注入表计算 key。
  String get key => canonicalPracticeSpelling(text);
}

List<PracticeToken> tokenizePracticeWords(String s) {
  return RegExp(r'[\p{L}\p{N}]+', unicode: true)
      .allMatches(s)
      .map((m) => PracticeToken(
            text: m.group(0)!,
            start: m.start,
            end: m.end,
          ))
      .toList();
}

enum PracticeWordOpKind { ok, wrong, extra, missed }

/// 逐词对齐后的单个操作。
class PracticeWordOp {
  const PracticeWordOp(
    this.kind, {
    this.variant = false,
    this.near = false,
    this.merged = false,
    this.target,
    this.typed,
  });

  final PracticeWordOpKind kind;

  /// 英美变体，算对。
  final bool variant;

  /// 编辑距离很近的拼写错误。
  final bool near;

  /// 由「两词合并成一词」转移产生（容忍漏空格）。
  final bool merged;
  final String? target;
  final String? typed;

  @override
  String toString() =>
      'PracticeWordOp($kind, target: $target, typed: $typed, '
      'variant: $variant, near: $near, merged: $merged)';
}

class PracticeJudgement {
  const PracticeJudgement({
    required this.ops,
    required this.correct,
    required this.total,
    required this.score,
    required this.bestRun,
  });

  final List<PracticeWordOp> ops;
  final int correct;
  final int total;
  final double score;

  /// 最长连续正确 run（线上 `as(ops)`）。
  final int bestRun;

  bool get allCorrect => ops.every((o) => o.kind == PracticeWordOpKind.ok);
  bool get hasExtra => ops.any((o) => o.kind == PracticeWordOpKind.extra);
  bool get hasMissed => ops.any((o) => o.kind == PracticeWordOpKind.missed);

  int get wrongCount =>
      ops.where((o) => o.kind == PracticeWordOpKind.wrong).length;
  int get missedCount =>
      ops.where((o) => o.kind == PracticeWordOpKind.missed).length;

  /// 是否所有错误都是拼写近似（无实质错词/漏词/多写）。
  bool get allWrongNear =>
      wrongCount > 0 &&
      ops.where((o) => o.kind == PracticeWordOpKind.wrong)
          .every((o) => o.near) &&
      missedCount == 0 &&
      !hasExtra;
}

bool _same(double a, double b) => (a - b).abs() < 1e-9;

int _editDistance(String a, String b) {
  if (a == b) return 0;
  if (a.isEmpty) return b.length;
  if (b.isEmpty) return a.length;
  var prev = List<int>.generate(b.length + 1, (i) => i);
  for (var i = 1; i <= a.length; i++) {
    final cur = List<int>.filled(b.length + 1, 0)..[0] = i;
    for (var j = 1; j <= b.length; j++) {
      final cost = a.codeUnitAt(i - 1) == b.codeUnitAt(j - 1) ? 0 : 1;
      cur[j] = min(min(prev[j] + 1, cur[j - 1] + 1), prev[j - 1] + cost);
    }
    prev = cur;
  }
  return prev[b.length];
}

/// 线上词级对齐：ok / wrong / extra / missed + 英美变体 + 近拼错误 + 漏空格合并。
///
/// [variantPairs] 可注入业务私有英美变体表；默认使用内置表。
PracticeJudgement judgePracticeWords(
  String target,
  String typed, {
  Map<String, String>? variantPairs,
}) {
  final t = tokenizePracticeWords(target);
  final a = tokenizePracticeWords(typed);
  final m = t.length;
  final n = a.length;
  const inf = 1e9;

  final tk = [
    for (final x in t) canonicalPracticeSpelling(x.text, variantPairs: variantPairs)
  ];
  final ak = [
    for (final x in a) canonicalPracticeSpelling(x.text, variantPairs: variantPairs)
  ];
  final tn = [for (final x in t) normalizePracticeText(x.text)];
  final an = [for (final x in a) normalizePracticeText(x.text)];

  bool mergeable(int i, int j) =>
      i >= 2 && j >= 1 && tk[i - 2] + tk[i - 1] == ak[j - 1];

  final dp = List.generate(m + 1, (_) => List<double>.filled(n + 1, inf));
  dp[0][0] = 0;
  for (var i = 0; i <= m; i++) {
    for (var j = 0; j <= n; j++) {
      if (i == 0 && j == 0) continue;
      if (i > 0 && j > 0) {
        dp[i][j] = min(
          dp[i][j],
          dp[i - 1][j - 1] + (tk[i - 1] == ak[j - 1] ? 0.0 : 1.0),
        );
      }
      if (i > 0) dp[i][j] = min(dp[i][j], dp[i - 1][j] + 1.0);
      if (j > 0) dp[i][j] = min(dp[i][j], dp[i][j - 1] + 1.0);
      if (mergeable(i, j)) {
        dp[i][j] = min(dp[i][j], dp[i - 2][j - 1] + 0.9);
      }
    }
  }

  final reversed = <PracticeWordOp>[];
  var i = m;
  var j = n;
  while (i > 0 || j > 0) {
    if (i > 0 && j > 0 && _same(dp[i][j], dp[i - 1][j - 1])) {
      reversed.add(PracticeWordOp(
        PracticeWordOpKind.ok,
        variant: tn[i - 1] != an[j - 1],
        target: t[i - 1].text,
        typed: a[j - 1].text,
      ));
      i--;
      j--;
    } else if (i > 0 && j > 0 && _same(dp[i][j], dp[i - 1][j - 1] + 1.0)) {
      final d = _editDistance(tk[i - 1], ak[j - 1]);
      final limit = max(tk[i - 1].length, ak[j - 1].length) >= 7 ? 2 : 1;
      reversed.add(PracticeWordOp(
        PracticeWordOpKind.wrong,
        near: d > 0 && d <= limit,
        target: t[i - 1].text,
        typed: a[j - 1].text,
      ));
      i--;
      j--;
    } else if (i > 0 && _same(dp[i][j], dp[i - 1][j] + 1.0)) {
      reversed.add(PracticeWordOp(
        PracticeWordOpKind.missed,
        target: t[i - 1].text,
      ));
      i--;
    } else if (j > 0 && _same(dp[i][j], dp[i][j - 1] + 1.0)) {
      reversed.add(PracticeWordOp(
        PracticeWordOpKind.extra,
        typed: a[j - 1].text,
      ));
      j--;
    } else if (mergeable(i, j) && _same(dp[i][j], dp[i - 2][j - 1] + 0.9)) {
      // 两词合并成一词：目标两词都算对（容忍漏空格）。
      reversed.add(PracticeWordOp(
        PracticeWordOpKind.ok,
        merged: true,
        target: t[i - 1].text,
        typed: a[j - 1].text,
      ));
      reversed.add(PracticeWordOp(
        PracticeWordOpKind.ok,
        merged: true,
        target: t[i - 2].text,
        typed: a[j - 1].text,
      ));
      i -= 2;
      j--;
    } else if (i > 0) {
      reversed.add(PracticeWordOp(
        PracticeWordOpKind.missed,
        target: t[i - 1].text,
      ));
      i--;
    } else {
      reversed.add(PracticeWordOp(
        PracticeWordOpKind.extra,
        typed: a[j - 1].text,
      ));
      j--;
    }
  }

  final ops = reversed.reversed.toList();
  final correct = ops.where((o) => o.kind == PracticeWordOpKind.ok).length;
  var run = 0;
  var best = 0;
  for (final op in ops) {
    if (op.kind == PracticeWordOpKind.ok) {
      run++;
      if (run > best) best = run;
    } else {
      run = 0;
    }
  }
  return PracticeJudgement(
    ops: ops,
    correct: correct,
    total: m,
    score: m == 0 ? 1.0 : correct / m,
    bestRun: best,
  );
}

/// 线上 `xs(ops)` 六档听写反馈文案（纯函数，文案为内联过渡）。
String practiceFeedback(PracticeJudgement j) {
  if (j.score == 1.0 && j.hasExtra) return '原句的词都写对了，还有多写的内容。';
  if (j.score == 1.0) return '词语全部写对了。';
  if (j.allWrongNear) return '有 ${j.wrongCount} 处拼写需要修改。';
  if (j.score >= 0.8) {
    return j.hasMissed ? '漏写了 ${j.missedCount} 个词。' : '看看标出的词，再听一次。';
  }
  if (j.score >= 0.5) return '还有一些词需要核对，可以慢速再听一次。';
  return '可以慢速再听一次，对照原句核对。';
}
