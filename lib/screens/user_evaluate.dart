
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:ta3dia/l10n/app_localizations.dart';
import 'package:ta3dia/models/evaluation_model.dart';
import 'package:ta3dia/models/taadia_model.dart';
import 'package:ta3dia/services/evaluation_service.dart';
import 'package:ta3dia/services/auth_services.dart';
import 'package:ta3dia/services/taadia_service.dart';
import 'package:ta3dia/ai/ai_service.dart';
import 'package:ta3dia/screens/quran_reader_screen.dart';
import 'package:ta3dia/widgets/app_scaffold.dart';
import 'package:ta3dia/widgets/onboarding_overlay.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _RangeCriterion {
  QuestionRangeType type = QuestionRangeType.allQuran;
  int? hizbFrom;
  int? hizbTo;
  int? surahFrom;
  int? surahTo;
  final List<int> surahNumbers = [];
  int? ayaFrom;
  int? ayaTo;
  int? pageFrom;
  int? pageTo;
  final List<int> quarterNumbers = [];

  final List<(int?, int?)> hizbSubRanges = [];
  final List<(int?, int?)> surahSubRanges = [];
  final List<(int?, int?, int?)> surahPageSubRanges = [];
  final List<(int?, int?, int?)> surahAyahSubRanges = [];

  List<QuestionRange> toQuestionRanges() {
    final ranges = <QuestionRange>[];
    switch (type) {
      case QuestionRangeType.hizbRange:
        if (hizbFrom != null) {
          ranges.add(QuestionRange(type: type, hizbFrom: hizbFrom, hizbTo: hizbTo ?? hizbFrom));
        }
        for (final sub in hizbSubRanges) {
          if (sub.$1 != null) {
            ranges.add(QuestionRange(type: type, hizbFrom: sub.$1, hizbTo: sub.$2 ?? sub.$1));
          }
        }
      case QuestionRangeType.surahs:
        if (surahFrom != null) {
          final nums = [for (int i = surahFrom!; i <= (surahTo ?? surahFrom!); i++) i];
          ranges.add(QuestionRange(type: type, surahNumbers: nums));
        }
        for (final sub in surahSubRanges) {
          if (sub.$1 != null) {
            final nums = [for (int i = sub.$1!; i <= (sub.$2 ?? sub.$1!); i++) i];
            ranges.add(QuestionRange(type: type, surahNumbers: nums));
          }
        }
      case QuestionRangeType.surahAyahRange:
        if (surahNumbers.isNotEmpty && ayaFrom != null) {
          ranges.add(QuestionRange(type: type, surahNumbers: List<int>.from(surahNumbers), ayaFrom: ayaFrom, ayaTo: ayaTo ?? ayaFrom));
        }
        for (final sub in surahAyahSubRanges) {
          if (sub.$1 != null && sub.$2 != null) {
            ranges.add(QuestionRange(type: type, surahNumbers: [sub.$1!], ayaFrom: sub.$2, ayaTo: sub.$3 ?? sub.$2));
          }
        }
      case QuestionRangeType.surahPages:
        if (surahNumbers.isNotEmpty && pageFrom != null) {
          ranges.add(QuestionRange(type: type, surahNumbers: List<int>.from(surahNumbers), pageFrom: pageFrom, pageTo: pageTo ?? pageFrom));
        }
        for (final sub in surahPageSubRanges) {
          if (sub.$1 != null && sub.$2 != null) {
            ranges.add(QuestionRange(type: type, surahNumbers: [sub.$1!], pageFrom: sub.$2, pageTo: sub.$3 ?? sub.$2));
          }
        }
      case QuestionRangeType.quarter:
        ranges.add(QuestionRange(type: type, quarterNumbers: quarterNumbers.isNotEmpty ? List<int>.from(quarterNumbers) : null));
      case QuestionRangeType.allQuran:
        ranges.add(QuestionRange(type: type, hizbFrom: 1, hizbTo: 60));
    }
    return ranges.isEmpty ? [QuestionRange(type: type)] : ranges;
  }

  QuestionRange toQuestionRange() {
    return toQuestionRanges().first;
  }

  String _hizbLabel(int? from, int? to) {
    if (from == null) return '';
    if (to == null || to == from) return 'الحزب $from';
    if (to - from == 1) return 'أحزاب $from-$to';
    return 'من الحزب $from إلى $to';
  }

  String _surahLabel(int? from, int? to) {
    if (from == null) return '';
    final fromName = AiService.surahNameAr(from) ?? '$from';
    if (to == null || to == from) return 'سورة $fromName';
    final toName = AiService.surahNameAr(to) ?? '$to';
    if (to - from == 1) return 'سور $fromName - $toName';
    return 'من سورة $fromName إلى سورة $toName';
  }

  String summary() {
    final parts = <String>[];
    switch (type) {
      case QuestionRangeType.allQuran:
        return 'كامل القرآن';
      case QuestionRangeType.hizbRange:
        if (hizbFrom != null) parts.add(_hizbLabel(hizbFrom, hizbTo));
        for (final sub in hizbSubRanges) {
          final l = _hizbLabel(sub.$1, sub.$2);
          if (l.isNotEmpty) parts.add(l);
        }
        return parts.isEmpty ? '' : parts.join(' + ');
      case QuestionRangeType.surahs:
        if (surahFrom != null) parts.add(_surahLabel(surahFrom, surahTo));
        for (final sub in surahSubRanges) {
          final l = _surahLabel(sub.$1, sub.$2);
          if (l.isNotEmpty) parts.add(l);
        }
        return parts.isEmpty ? '' : parts.join(' + ');
      case QuestionRangeType.surahAyahRange: {
        if (surahNumbers.isNotEmpty && ayaFrom != null) {
          final name = AiService.surahNameAr(surahNumbers.first) ?? '';
          parts.add('آيات من سورة $name (${ayaFrom!}${ayaTo != null && ayaTo != ayaFrom ? "-$ayaTo" : ""})');
        }
        for (final sub in surahAyahSubRanges) {
          if (sub.$1 != null && sub.$2 != null) {
            final name = AiService.surahNameAr(sub.$1!) ?? '';
            parts.add('آيات من سورة $name (${sub.$2!}${sub.$3 != null && sub.$3 != sub.$2 ? "-${sub.$3}" : ""})');
          }
        }
        return parts.isEmpty ? '' : parts.join(' + ');
      }
      case QuestionRangeType.surahPages: {
        if (surahNumbers.isNotEmpty && pageFrom != null) {
          final name = AiService.surahNameAr(surahNumbers.first) ?? '';
          final pr = AiService.surahPageRange(surahNumbers.first);
          if (pr != null && pageTo != null) {
            final normFrom = pageFrom! - pr.$1 + 1;
            final normTo = pageTo! - pr.$1 + 1;
            parts.add(normFrom == normTo ? 'صفحات من سورة $name ($normFrom)' : 'صفحات من سورة $name ($normFrom-$normTo)');
          } else {
            parts.add(pageFrom == pageTo ? 'صفحات من سورة $name ($pageFrom)' : 'صفحات من سورة $name ($pageFrom-$pageTo)');
          }
        }
        for (final sub in surahPageSubRanges) {
          if (sub.$1 != null && sub.$2 != null) {
            final name = AiService.surahNameAr(sub.$1!) ?? '';
            final pr = AiService.surahPageRange(sub.$1!);
            if (pr != null && sub.$3 != null) {
              final normFrom = sub.$2! - pr.$1 + 1;
              final normTo = sub.$3! - pr.$1 + 1;
              parts.add(normFrom == normTo ? 'صفحات من سورة $name ($normFrom)' : 'صفحات من سورة $name ($normFrom-$normTo)');
            } else {
              final to = sub.$3 ?? sub.$2;
              parts.add(sub.$2 == to ? 'صفحات من سورة $name (${sub.$2!})' : 'صفحات من سورة $name (${sub.$2!}-$to)');
            }
          }
        }
        return parts.isEmpty ? '' : parts.join(' + ');
      }
      case QuestionRangeType.quarter: {
        const labels = ['الأول', 'الثاني', 'الثالث', 'الرابع'];
        final selected = quarterNumbers.map((q) => labels[q - 1]).join('، ');
        return 'الربع $selected';
      }
    }
  }

  bool isValid() {
    switch (type) {
      case QuestionRangeType.allQuran:
        return true;
      case QuestionRangeType.hizbRange:
        return hizbFrom != null || hizbSubRanges.any((s) => s.$1 != null);
      case QuestionRangeType.surahs:
        return surahFrom != null || surahSubRanges.any((s) => s.$1 != null);
      case QuestionRangeType.surahAyahRange:
        return (surahNumbers.isNotEmpty && ayaFrom != null) ||
            surahAyahSubRanges.any((s) => s.$1 != null && s.$2 != null);
      case QuestionRangeType.surahPages:
        return (surahNumbers.isNotEmpty && pageFrom != null) ||
            surahPageSubRanges.any((s) => s.$1 != null && s.$2 != null);
      case QuestionRangeType.quarter:
        return quarterNumbers.isNotEmpty;
    }
  }

  Map<String, dynamic> toMap() {
    return {
      'type': type.index,
      'hizbFrom': hizbFrom,
      'hizbTo': hizbTo,
      'surahFrom': surahFrom,
      'surahTo': surahTo,
      'surahNumbers': List<int>.from(surahNumbers),
      'ayaFrom': ayaFrom,
      'ayaTo': ayaTo,
      'pageFrom': pageFrom,
      'pageTo': pageTo,
      'quarterNumbers': List<int>.from(quarterNumbers),
      'hizbSubRanges': hizbSubRanges.map((r) => {'from': r.$1, 'to': r.$2}).toList(),
      'surahSubRanges': surahSubRanges.map((r) => {'from': r.$1, 'to': r.$2}).toList(),
      'surahPageSubRanges': surahPageSubRanges.map((r) => {'surah': r.$1, 'pageFrom': r.$2, 'pageTo': r.$3}).toList(),
      'surahAyahSubRanges': surahAyahSubRanges.map((r) => {'surah': r.$1, 'ayaFrom': r.$2, 'ayaTo': r.$3}).toList(),
    };
  }

  static int? _asInt(dynamic v) => v != null ? (v as num).toInt() : null;

  static QuestionRangeType _safeRangeType(dynamic v) {
    if (v is int && v >= 0 && v < QuestionRangeType.values.length) {
      return QuestionRangeType.values[v];
    }
    return QuestionRangeType.allQuran;
  }

  static _RangeCriterion fromMap(Map<String, dynamic> map) {
    final c = _RangeCriterion();
    c.type = _safeRangeType(map['type']);
    c.hizbFrom = _asInt(map['hizbFrom']);
    c.hizbTo = _asInt(map['hizbTo']);
    c.surahFrom = _asInt(map['surahFrom']);
    c.surahTo = _asInt(map['surahTo']);
    c.surahNumbers.addAll(
      (map['surahNumbers'] as List?)?.map((e) => (e as num).toInt()).toList() ?? [],
    );
    c.ayaFrom = _asInt(map['ayaFrom']);
    c.ayaTo = _asInt(map['ayaTo']);
    c.pageFrom = _asInt(map['pageFrom']);
    c.pageTo = _asInt(map['pageTo']);
    c.quarterNumbers.addAll(
      (map['quarterNumbers'] as List?)?.map((e) => (e as num).toInt()).toList() ?? [],
    );
    for (final r in (map['hizbSubRanges'] as List?) ?? []) {
      if (r is Map) {
        c.hizbSubRanges.add((_asInt(r['from']), _asInt(r['to'])));
      } else if (r is List) {
        c.hizbSubRanges.add((_asInt(r[0]), _asInt(r[1])));
      }
    }
    for (final r in (map['surahSubRanges'] as List?) ?? []) {
      if (r is Map) {
        c.surahSubRanges.add((_asInt(r['from']), _asInt(r['to'])));
      } else if (r is List) {
        c.surahSubRanges.add((_asInt(r[0]), _asInt(r[1])));
      }
    }
    for (final r in (map['surahPageSubRanges'] as List?) ?? []) {
      if (r is Map) {
        c.surahPageSubRanges.add((_asInt(r['surah']), _asInt(r['pageFrom']), _asInt(r['pageTo'])));
      } else if (r is List) {
        c.surahPageSubRanges.add((_asInt(r[0]), _asInt(r[1]), _asInt(r[2])));
      }
    }
    for (final r in (map['surahAyahSubRanges'] as List?) ?? []) {
      if (r is Map) {
        c.surahAyahSubRanges.add((_asInt(r['surah']), _asInt(r['ayaFrom']), _asInt(r['ayaTo'])));
      } else if (r is List) {
        c.surahAyahSubRanges.add((_asInt(r[0]), _asInt(r[1]), _asInt(r[2])));
      }
    }
    return c;
  }
}

/// A single 0.25-weight cube.
///
/// Was an [AnimatedContainer]. On every tap the whole page called setState,
/// which rebuilt this widget -- and every other cube on the card -- and handed
/// each one a fresh [AnimatedContainer]. AnimatedContainer is an
/// ImplicitlyAnimatedWidget: it runs a [TweenAnimationBuilder] and re-rasterizes
/// the full 42x42 border + fill on every animation frame, so a single tap
/// animated *all* cubes on the card at once, and the card's Wrap re-laid out
/// under it.
///
/// The tween is now driven by an explicit [AnimationController] inside this
/// widget, and the visual is reproduced exactly as a scale + colour fade. The
/// controller only runs while [filled] is actually changing, and because the
/// widget is keyed by position in the Wrap, an unrelated ancestor rebuild
/// leaves the running animation untouched instead of restarting it.
class _QuestionCube extends StatefulWidget {
  final bool filled;
  final Color color;
  final VoidCallback? onTap;
  final bool enabled;

  const _QuestionCube({
    super.key,
    required this.filled,
    required this.color,
    required this.onTap,
    this.enabled = true,
  });

  @override
  State<_QuestionCube> createState() => _QuestionCubeState();
}

class _QuestionCubeState extends State<_QuestionCube>
    with SingleTickerProviderStateMixin {
  static const double _kSize = 42;
  static const double _kRadius = 8;
  static const double _kIconSize = 24;

  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 150),
  );

  late Animation<double> _fill = AlwaysStoppedAnimation<double>(
    widget.filled ? 1.0 : 0.0,
  );
  late Animation<double> _scale = AlwaysStoppedAnimation<double>(
    widget.filled ? 1.0 : 0.0,
  );

  @override
  void initState() {
    super.initState();
    _fill = _curve(_controller);
    _scale = Tween<double>(begin: 0.72, end: 1.0).animate(
      CurvedAnimation(parent: _controller, curve: Curves.easeOutBack),
    );
  }

  Animation<double> _curve(AnimationController c) => CurvedAnimation(
        parent: c,
        curve: Curves.easeOut,
      );

  @override
  void didUpdateWidget(covariant _QuestionCube old) {
    super.didUpdateWidget(old);
    if (old.filled == widget.filled) return;
    // Forward runs the controller, reverse drives it back to 0. Unchanged from
    // the old behaviour: a cube animates both when it fills and when it clears.
    if (widget.filled) {
      _controller.forward(from: 0);
    } else {
      _controller.animateBack(0, duration: const Duration(milliseconds: 150));
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final color = widget.color;
    final enabled = widget.enabled;

    return GestureDetector(
      onTap: enabled ? widget.onTap : null,
      // Scale + colour only: no border-width tween, so no re-raster of the
      // stroke geometry on each frame. The border colour still cross-fades so
      // the cube reads exactly as before.
      child: RepaintBoundary(
        child: AnimatedBuilder(
          animation: _controller,
          builder: (context, _) {
            final t = _fill.value;
            return Transform.scale(
              scale: _scale.value,
              child: Container(
                width: _kSize,
                height: _kSize,
                decoration: BoxDecoration(
                  color: Color.lerp(
                    cs.surface,
                    color.withValues(alpha: 0.15),
                    t,
                  )!,
                  borderRadius: BorderRadius.circular(_kRadius),
                  border: Border.all(
                    color: Color.lerp(cs.outlineVariant, color, t)!,
                    width: 1 + t,
                  ),
                ),
                child: t > 0.5
                    ? Center(
                        child: Opacity(
                          opacity: ((t - 0.5) * 2).clamp(0.0, 1.0),
                          child: Icon(Icons.close, size: _kIconSize, color: color),
                        ),
                      )
                    : null,
              ),
            );
          },
        ),
      ),
    );
  }
}

class EvaluateScreen extends StatefulWidget {
  final FirebaseAnalytics analytics = FirebaseAnalytics.instance;
  final String taadiaId;
  final String taadiaTitle;
  final String taadiaDescription;
  final Evaluation? editingEvaluation;
  final List<ClassificationConfig> classifications;
  final bool? active;

  EvaluateScreen({
    required this.taadiaId,
    required this.taadiaTitle,
    this.taadiaDescription = '',
    this.editingEvaluation,
    this.classifications = const [],
    this.active,
  });

  @override
  _EvaluateScreenState createState() => _EvaluateScreenState();
}



class _EvaluateScreenState extends State<EvaluateScreen> with WidgetsBindingObserver {
  final _formKey = GlobalKey<FormState>();
  final _evaluatorNameController = TextEditingController();
  final _studentNameController = TextEditingController();
  final _noteController = TextEditingController();
  final _scrollController = ScrollController();

  final _addRangeKey = GlobalKey();
  final _rangeTypeKey = GlobalKey();
  final _generateKey = GlobalKey();
  final _quranButtonKey = GlobalKey();
  final _onboardingKey = GlobalKey<OnboardingOverlayState>();

  bool _showAddRangeTooltip = false;

  int _numQuestions = 0;
  List<QuestionItem> _questions = [];
  bool _loading = false;
  bool _taadiaActive = true;
  List<String> _category = [];
  List<String> _taadiaCategories = [];
  Map<String, String> _classificationValues = {};
  String? _editingEvaluationId;
  String? _formError;

  bool _isGenerating = false;
  bool _generateEnabled = true;
  bool _submitted = false;
  int _shortcutIndex = 0;
  final List<int> _questionVerseIndices = [];
  late final PageController _pageController;

  final List<_RangeCriterion> _rangeCriteria = [_RangeCriterion()];
  final Set<int> _expandedCriteria = {0};
  String _oldAhzabText = '';
  bool _versesLoaded = false;

  bool get _isEditing => _editingEvaluationId != null;

  bool get _isCodeBased =>
      widget.taadiaId.startsWith('code_') ||
      widget.taadiaId.startsWith('pending_code_');

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _editingEvaluationId = widget.editingEvaluation?.id;
    final auth = Provider.of<AuthService>(context, listen: false);
    _userId = auth.currentUser?.uid ?? 'guest';
    _prefsDraftKey = 'eval_draft_v1::$_userId::$_draftKey';
    WidgetsBinding.instance.addPostFrameCallback((_) {
      widget.analytics.logScreenView(
        screenName: 'evaluate_screen',
        parameters: {
          'taadia_id': widget.taadiaId,
          'taadia_title': widget.taadiaTitle,
          'is_editing': _isEditing.toString(),
        },
      );
    });
    if (widget.active != null) {
      _taadiaActive = widget.active!;
    } else if (!_isCodeBased) {
      _checkTaadiaStatus();
    } else {
      _taadiaActive = true;
    }
    _pageController = PageController();
    AiService.loadVerses().then((_) {
      if (mounted) setState(() => _versesLoaded = true);
    });
    final ts = Provider.of<TaadiaService>(context, listen: false);
    final t = ts.taadias.where((t) => t.id == widget.taadiaId).firstOrNull;
    _taadiaCategories = t?.categories ?? [];

    void loadEval(Evaluation? eval) {
      if (eval == null) return;
      _studentNameController.text = eval.studentName;
      _noteController.text = eval.note;
      _oldAhzabText = eval.specialAhzab;
      _numQuestions = eval.numQuestions;
      _category = List.from(eval.categories);
      _classificationValues = Map.from(eval.classificationValues);
      _editingEvaluationId = eval.id;
      _rangeCriteria
        ..clear()
        ..addAll(
          eval.rangeCriteria.isNotEmpty
              ? eval.rangeCriteria.map((m) => _RangeCriterion.fromMap(m))
              : [_RangeCriterion()],
        );
      _expandedCriteria
        ..clear()
        ..add(0);
      if (eval.questions.isNotEmpty) {
        _questions = eval.questions
            .map((q) => QuestionItem(
                  number: q.number,
                  ichaarat: q.ichaarat,
                  taalakin: q.taalakin,
                  note: q.note,
                  questionText: q.questionText,
                  isComplete: q.isComplete,
                  topCubes: List.from(q.topCubes),
                  bottomCubes: List.from(q.bottomCubes),
                ))
            .toList();
        _resetVerseIndices();
      }
    }

    final eval = widget.editingEvaluation;
    if (eval?.evaluatorName.isNotEmpty == true) {
      _evaluatorNameController.text = eval!.evaluatorName;
    } else {
      _evaluatorNameController.clear();
    }
    final cached = _draftCache[_draftKey];
    if (cached == null) {
      loadEval(eval);
      _loadPersistedDraft();
    } else {
      if (eval == null) {
        _restoreDraft(cached);
      } else {
        final evalDraft = _captureDraft();
        final hasChanges = !(evalDraft['numQuestions'] == eval.numQuestions &&
            evalDraft['studentName'] == eval.studentName &&
            evalDraft['note'] == eval.note &&
            !_listDiffers(evalDraft['category'] as List?, eval.categories) &&
            !_mapDiffers(
                evalDraft['classificationValues'] as Map<String, String>?,
                eval.classificationValues));
        if (hasChanges) {
          _restoreDraft(cached);
        } else {
          loadEval(eval);
        }
      }
    }

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
    });
  }

  static final Map<String, Map<String, dynamic>> _draftCache = {};

  String _userId = 'guest';
  late final String _prefsDraftKey;

  String get _draftKey => '${widget.taadiaId}:${_editingEvaluationId ?? '__new__'}';

  Future<void> _loadPersistedDraft() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_prefsDraftKey);
    if (raw == null || !mounted) return;
    try {
      final map = jsonDecode(raw) as Map<String, dynamic>;
      if (map['editingEvaluationId'] != _editingEvaluationId) return;
      setState(() => _restoreDraft(map));
    } catch (_) {}
  }

  Future<void> _persistDraft() async {
    if (_submitted) return;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefsDraftKey, jsonEncode(_captureDraft()));
  }

  Future<void> _removePersistedDraft() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_prefsDraftKey);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive ||
        state == AppLifecycleState.detached) {
      _persistDraft();
    }
  }

  Map<String, dynamic> _captureDraft() {
    return {
      'evaluatorName': _evaluatorNameController.text,
      'studentName': _studentNameController.text,
      'note': _noteController.text,
      'numQuestions': _numQuestions,
      'questions': _questions.map((q) => q.toMap()).toList(),
      'category': _category,
      'classificationValues': Map<String, String>.from(_classificationValues),
      'editingEvaluationId': _editingEvaluationId,
      'formError': _formError,
      'oldAhzabText': _oldAhzabText,
      'pageIndex': _pageController.hasClients ? _pageController.page?.round() ?? 0 : 0,
      'scrollOffset': _scrollController.hasClients ? _scrollController.offset : 0.0,
      'questionVerseIndices': List<int>.from(_questionVerseIndices),
      'expandedCriteria': _expandedCriteria.toList(),
      'rangeCriteria': _rangeCriteria.map((c) => <String, dynamic>{
        'type': c.type.index,
        'hizbFrom': c.hizbFrom,
        'hizbTo': c.hizbTo,
        'surahFrom': c.surahFrom,
        'surahTo': c.surahTo,
        'surahNumbers': List<int>.from(c.surahNumbers),
        'ayaFrom': c.ayaFrom,
        'ayaTo': c.ayaTo,
        'pageFrom': c.pageFrom,
        'pageTo': c.pageTo,
        'quarterNumbers': List<int>.from(c.quarterNumbers),
        'hizbSubRanges': c.hizbSubRanges.map((r) => {'from': r.$1, 'to': r.$2}).toList(),
        'surahSubRanges': c.surahSubRanges.map((r) => {'from': r.$1, 'to': r.$2}).toList(),
        'surahPageSubRanges': c.surahPageSubRanges.map((r) => {'surah': r.$1, 'pageFrom': r.$2, 'pageTo': r.$3}).toList(),
        'surahAyahSubRanges': c.surahAyahSubRanges.map((r) => {'surah': r.$1, 'ayaFrom': r.$2, 'ayaTo': r.$3}).toList(),
      }).toList(),
    };
  }

  void _restoreDraft(Map<String, dynamic> draft) {
    _evaluatorNameController.text = draft['evaluatorName'] as String? ?? '';
    _studentNameController.text = draft['studentName'] as String? ?? '';
    _noteController.text = draft['note'] as String? ?? '';
    _numQuestions = draft['numQuestions'] as int? ?? 0;
    if (draft['questions'] is List) {
      _questions = (draft['questions'] as List).map((m) {
        final map = Map<String, dynamic>.from(m as Map);
        return QuestionItem(
          number: map['number'] as int? ?? 0,
          ichaarat: map['ichaarat'] as int? ?? 0,
          taalakin: map['taalakin'] as int? ?? 0,
          note: map['note'] as String? ?? '',
          questionText: map['questionText'] as String? ?? '',
          isComplete: map['isComplete'] == true,
          topCubes: map['topCubes'] != null ? List<bool>.from(map['topCubes'] as List) : [false, false, false],
          bottomCubes: map['bottomCubes'] != null ? List<bool>.from(map['bottomCubes'] as List) : [false],
        );
      }).toList();
      _resetVerseIndices();
      final savedVerseIdx = draft['questionVerseIndices'];
      if (savedVerseIdx is List) {
        final idxList = savedVerseIdx.map((e) => (e as num).toInt()).toList();
        for (int i = 0;
            i < _questionVerseIndices.length && i < idxList.length;
            i++) {
          _questionVerseIndices[i] = idxList[i];
        }
      }
    }
    _category = (draft['category'] as List<dynamic>?)?.cast<String>() ?? [];
    _classificationValues =
        Map<String, String>.from(draft['classificationValues'] as Map? ?? {});
    _editingEvaluationId = draft['editingEvaluationId'] as String?;
    _formError = null;
    _oldAhzabText = draft['oldAhzabText'] as String? ?? '';
    if (draft['rangeCriteria'] is List) {
      _rangeCriteria
        ..clear()
        ..addAll((draft['rangeCriteria'] as List).map((m) {
          final map = Map<String, dynamic>.from(m as Map);
          final c = _RangeCriterion();
          c.type = _RangeCriterion._safeRangeType(map['type']);
          c.hizbFrom = map['hizbFrom'] as int?;
          c.hizbTo = map['hizbTo'] as int?;
          c.surahFrom = map['surahFrom'] as int?;
          c.surahTo = map['surahTo'] as int?;
          c.surahNumbers.addAll(
            (map['surahNumbers'] as List?)?.cast<int>() ?? [],
          );
          c.ayaFrom = map['ayaFrom'] as int?;
          c.ayaTo = map['ayaTo'] as int?;
          c.pageFrom = map['pageFrom'] as int?;
          c.pageTo = map['pageTo'] as int?;
          final qn = map['quarterNumbers'];
          if (qn is List) {
            c.quarterNumbers.addAll(qn.cast<int>());
          } else if (map['quarterNumber'] is int) {
            c.quarterNumbers.add(map['quarterNumber'] as int);
          }
          int? _safeInt(dynamic v) => v != null ? (v as num).toInt() : null;
          for (final r in (map['hizbSubRanges'] as List?) ?? []) {
            if (r is Map) {
              c.hizbSubRanges.add((_safeInt(r['from']), _safeInt(r['to'])));
            } else if (r is List) {
              c.hizbSubRanges.add((_safeInt(r[0]), _safeInt(r[1])));
            }
          }
          for (final r in (map['surahSubRanges'] as List?) ?? []) {
            if (r is Map) {
              c.surahSubRanges.add((_safeInt(r['from']), _safeInt(r['to'])));
            } else if (r is List) {
              c.surahSubRanges.add((_safeInt(r[0]), _safeInt(r[1])));
            }
          }
          for (final r in (map['surahPageSubRanges'] as List?) ?? []) {
            if (r is Map) {
              c.surahPageSubRanges.add((_safeInt(r['surah']), _safeInt(r['pageFrom']), _safeInt(r['pageTo'])));
            } else if (r is List) {
              c.surahPageSubRanges.add((_safeInt(r[0]), _safeInt(r[1]), _safeInt(r[2])));
            }
          }
          for (final r in (map['surahAyahSubRanges'] as List?) ?? []) {
            if (r is Map) {
              c.surahAyahSubRanges.add((_safeInt(r['surah']), _safeInt(r['ayaFrom']), _safeInt(r['ayaTo'])));
            } else if (r is List) {
              c.surahAyahSubRanges.add((_safeInt(r[0]), _safeInt(r[1]), _safeInt(r[2])));
            }
          }
          return c;
        }));
      _expandedCriteria
        ..clear();
      final savedExpanded = draft['expandedCriteria'];
      if (savedExpanded is List) {
        _expandedCriteria.addAll(savedExpanded
            .map((e) => (e as num).toInt())
            .where((i) => i >= 0 && i < _rangeCriteria.length));
      }
      if (_expandedCriteria.isEmpty) {
        _expandedCriteria.add(0);
      }
    }
    final savedPage = draft['pageIndex'];
    final savedScroll = (draft['scrollOffset'] as num?)?.toDouble() ?? 0;
    if ((savedPage is num && savedPage > 0) || savedScroll > 0) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        if (savedPage is num && savedPage > 0 && _pageController.hasClients && _questions.isNotEmpty) {
          _pageController.jumpToPage(
              savedPage.toInt().clamp(0, _questions.length - 1));
        }
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && _scrollController.hasClients && savedScroll > 0) {
            _scrollController.jumpTo(savedScroll.clamp(
                0.0, _scrollController.position.maxScrollExtent));
          }
        });
      });
    }
  }

  static bool _listDiffers(List? a, List? b) {
    if (a == null && b == null) return false;
    if (a == null || b == null) return true;
    if (a.length != b.length) return true;
    for (int i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return true;
    }
    return false;
  }

  static bool _mapDiffers(Map<String, String>? a, Map<String, String>? b) {
    if (a == null && b == null) return false;
    if (a == null || b == null) return true;
    if (a.length != b.length) return true;
    for (final key in a.keys) {
      if (a[key] != b[key]) return true;
    }
    return false;
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _persistDraft();
    _pageController.dispose();
    _scrollController.dispose();
    _evaluatorNameController.dispose();
    _studentNameController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  Future<void> _checkTaadiaStatus() async {
    final cs = Theme.of(context).colorScheme;
    final active = await Provider.of<TaadiaService>(
      context,
      listen: false,
    ).isTaadiaActive(widget.taadiaId);
    if (mounted) {
      setState(() => _taadiaActive = active);
      if (!active) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(AppLocalizations.of(context)!.taadiaClosed),
            backgroundColor: cs.tertiary,
          ),
        );
      }
    }
  }

  Future<void> _submit() async {
    final l = AppLocalizations.of(context)!;
    final cs = Theme.of(context).colorScheme;

    final errors = <String>[];
    if (_evaluatorNameController.text.trim().isEmpty) {
      errors.add(l.enterYourName);
    }
    if (_studentNameController.text.trim().isEmpty) {
      errors.add(l.enterStudentName);
    }
    if (_numQuestions == 0) {
      errors.add(l.enterNumberOfQuestions);
    }
    if (_taadiaCategories.isNotEmpty && _category.isEmpty) {
      errors.add(l.selectCategory);
    }
    for (final c in _rangeCriteria) {
      if (!c.isValid()) {
        final isRtl = l.localeName == 'ar';
        switch (c.type) {
          case QuestionRangeType.quarter:
            errors.add(isRtl ? 'يجب اختيار ربع واحد على الأقل' : 'Select at least one quarter');
          case QuestionRangeType.surahs:
            errors.add(isRtl ? 'أدخل نطاق السور' : 'Enter surah range');
          case QuestionRangeType.surahPages:
            errors.add(isRtl ? 'أدخل نطاق الصفحات' : 'Enter page range');
          case QuestionRangeType.surahAyahRange:
            errors.add(isRtl ? 'أدخل نطاق الآيات' : 'Enter ayah range');
          case QuestionRangeType.hizbRange:
            errors.add(isRtl ? 'أدخل نطاق الأحزاب' : 'Enter hizb range');
          case QuestionRangeType.allQuran:
            break;
        }
      }
    }
    if (widget.classifications.isNotEmpty) {
      for (final cfg in widget.classifications) {
        if (!_classificationValues.containsKey(cfg.name) ||
            _classificationValues[cfg.name] == null ||
            _classificationValues[cfg.name]!.isEmpty) {
          errors.add('${l.select}: ${cfg.name}');
        }
      }
    }
    for (final q in _questions) {
      q.syncFromCubes();
      if (q.isOverWeight) {
        errors.add('${l.question} ${q.number}: ${l.maxTwoTalakin}');
      }
    }
    if (errors.isNotEmpty) {
      setState(() => _formError = errors.join('\n'));
      return;
    }
    setState(() => _formError = null);
    if (!_formKey.currentState!.validate()) {
      return;
    }

    if (errors.isNotEmpty) {
      setState(() => _formError = errors.join('\n'));
      return;
    }
    setState(() => _formError = null);

    if (!_taadiaActive) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(AppLocalizations.of(context)!.cannotEvaluateClosed),
          backgroundColor: cs.error,
        ),
      );
      return;
    }

    setState(() => _loading = true);

    final authService = Provider.of<AuthService>(context, listen: false);
    final evalService = Provider.of<EvaluationService>(context, listen: false);

    for (final q in _questions) {
      q.syncFromCubes();
    }
    final eval = Evaluation(
      id: _editingEvaluationId ?? '',
      taadiaId: widget.taadiaId,
      userId: authService.currentUser!.uid,
      evaluatorName: _evaluatorNameController.text.trim(),
      studentName: _studentNameController.text.trim(),
      categories: _taadiaCategories.isNotEmpty ? _category : [],
      classificationValues: _classificationValues,
      numQuestions: _numQuestions,
      numAhzab: 0,
      specialAhzab: _generateSummary(),
      rangeCriteria: _rangeCriteria.map((c) => c.toMap()).toList(),
      questions: List.from(_questions),
      note: _noteController.text.trim(),
      formula: widget.editingEvaluation?.formula ?? 'mahalia',
      createdAt: DateTime.now(),
    );

    final ok = await evalService.saveEvaluation(eval);
    if (mounted) {
      setState(() => _loading = false);
      if (ok) {
        _submitted = true;
        _draftCache.remove(_draftKey);
        _removePersistedDraft();
        final msg = _isEditing
            ? l.updated(_studentNameController.text.trim())
            : l.evaluated(_studentNameController.text.trim());
        showDialog(
          context: context,
          barrierDismissible: false,
          builder: (ctx) => Dialog(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 32),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.check_circle_outline_rounded, size: 56, color: cs.primary),
                  const SizedBox(height: 16),
                  Text(
                    _isEditing ? l.updated(_studentNameController.text.trim()) : l.evaluated(_studentNameController.text.trim()),
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      color: cs.onSurface,
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
        await Future.delayed(const Duration(milliseconds: 1500));
        if (mounted && Navigator.of(context).canPop()) {
          Navigator.of(context).pop();
        }
        widget.analytics.logEvent(
          name: _isEditing ? 'evaluation_updated' : 'evaluation_submitted',
          parameters: {
            'taadia_id': widget.taadiaId,
            'taadia_title': widget.taadiaTitle,
            'student_name': _studentNameController.text.trim(),
            'evaluator_name': _evaluatorNameController.text.trim(),
            'num_questions': _numQuestions,
            'is_editing': _isEditing.toString(),
          },
        );
        Navigator.pop(context, true);
      } else {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(l.localeName == 'ar' ? 'حدث خطأ أثناء الحفظ. حاول مرة أخرى.' : 'Save failed. Please try again.'),
              backgroundColor: cs.error,
              behavior: SnackBarBehavior.floating,
            ),
          );
        }
      }
    }
  }

  Future<void> _generateQuestions({int? singleIndex}) async {
    _hideAddRangeTooltip();
    final l = AppLocalizations.of(context)!;
    final cs = Theme.of(context).colorScheme;
    final count = singleIndex != null ? 1 : _numQuestions;
    if (count == 0) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('يرجى تحديد عدد الأسئلة أولاً'),
            backgroundColor: cs.error,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
      return;
    }
    if (!_hasValidRange()) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('يرجى تحديد الأحزاب أولاً'),
            backgroundColor: cs.error,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
      return;
    }
    setState(() => _isGenerating = true);
    try {
      final currentVerseIdx = (singleIndex != null &&
              singleIndex < _questionVerseIndices.length &&
              _questionVerseIndices[singleIndex] >= 0)
          ? _questionVerseIndices[singleIndex]
          : null;
      final (questions, indices) = await AiService.generateDetailed(
        ranges: _rangeCriteria.expand((c) => c.toQuestionRanges()).toList(),
        count: count,
        nearVerseIndex: currentVerseIdx,
      );
      if (mounted) {
        final allEmpty = questions.every((q) => q.isEmpty);
        if (allEmpty) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(l.generateFailed),
              backgroundColor: Theme.of(context).colorScheme.error,
            ),
          );
        } else if (singleIndex != null) {
          setState(() {
            _questions[singleIndex].questionText = questions[0];
            _questionVerseIndices[singleIndex] = indices.isNotEmpty ? indices[0] : -1;
          });
        } else {
          setState(() {
            while (_questions.length < count) {
              _questions.add(QuestionItem(number: _questions.length + 1));
            }
            if (_questions.length > count) {
              _questions = _questions.sublist(0, count);
            }
            for (int i = 0; i < _questions.length; i++) {
              _questions[i].questionText =
                  i < questions.length ? questions[i] : _questions[i].questionText;
            }
            _numQuestions = count;
            _resetVerseIndices();
            for (int i = 0; i < indices.length && i < _questionVerseIndices.length; i++) {
              _questionVerseIndices[i] = indices[i];
            }
          });
          final auth = Provider.of<AuthService>(context, listen: false);
          final uid = auth.currentUser?.uid;
          if (!auth.isAdmin && !_isEditing) {
            OnboardingOverlay.shouldShow('eval_onboarding_step3', userId: uid).then((should) {
              if (should && mounted) {
                _onboardingKey.currentState?.showStep(2);
                OnboardingOverlay.markSeen('eval_onboarding_step3', userId: uid);
              }
            });
          }
        }
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(l.generateFailed),
            backgroundColor: Theme.of(context).colorScheme.error,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isGenerating = false);
    }
  }

  bool _hasValidRange() {
    return _rangeCriteria.any((c) => c.isValid());
  }

  String _generateSummary() {
    final parts = _rangeCriteria
        .where((c) => c.isValid())
        .map((c) => c.summary())
        .toList();
    if (parts.isEmpty) return '';
    return parts.join(' + ');
  }

  void _initQuestions(int count) {
    if (count > _questions.length) {
      while (_questions.length < count) {
        _questions.add(QuestionItem(number: _questions.length + 1));
      }
    } else if (count < _questions.length) {
      _questions = _questions.sublist(0, count);
    }
    _renumberQuestions();
    _resetVerseIndices();
  }

  void _renumberQuestions() {
    for (int i = 0; i < _questions.length; i++) {
      _questions[i] = QuestionItem(
        number: i + 1,
        topCubes: _questions[i].topCubes,
        bottomCubes: _questions[i].bottomCubes,
        ichaarat: _questions[i].ichaarat,
        taalakin: _questions[i].taalakin,
        note: _questions[i].note,
        questionText: _questions[i].questionText,
      );
    }
  }

  void _resetVerseIndices() {
    _questionVerseIndices
      ..clear()
      ..addAll(List.generate(_questions.length, (_) => -1));
  }

  Widget _ayaNavButton({
    required IconData icon,
    required String tooltip,
    required bool enabled,
    required VoidCallback onPressed,
    required ColorScheme cs,
  }) {
    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: enabled ? onPressed : null,
        borderRadius: BorderRadius.circular(10),
        child: Container(
          padding: EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: enabled
                ? cs.primaryContainer.withValues(alpha: 0.4)
                : cs.surfaceContainerHighest.withValues(alpha: 0.3),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: enabled
                  ? cs.primary.withValues(alpha: 0.3)
                  : cs.outlineVariant.withValues(alpha: 0.3),
            ),
          ),
          child: Icon(
            icon,
            size: 18,
            color: enabled ? cs.primary : cs.outlineVariant,
          ),
        ),
      ),
    );
  }

  void _nextAya(int qIndex) {
    final verses = AiService.allVerses;
    if (verses.isEmpty) return;
    final currentIdx = _questionVerseIndices[qIndex];
    final nextIdx = currentIdx < 0 ? 0 : currentIdx + 1;
    if (nextIdx >= verses.length) return;
    setState(() {
      _questionVerseIndices[qIndex] = nextIdx;
      _questions[qIndex] = QuestionItem(
        number: _questions[qIndex].number,
        topCubes: _questions[qIndex].topCubes,
        bottomCubes: _questions[qIndex].bottomCubes,
        ichaarat: _questions[qIndex].ichaarat,
        taalakin: _questions[qIndex].taalakin,
        note: _questions[qIndex].note,
        questionText: AiService.questionText(verses[nextIdx]),
      );
    });
  }

  void _previousAya(int qIndex) {
    final verses = AiService.allVerses;
    if (verses.isEmpty) return;
    final currentIdx = _questionVerseIndices[qIndex];
    if (currentIdx <= 0) return;
    final prevIdx = currentIdx - 1;
    setState(() {
      _questionVerseIndices[qIndex] = prevIdx;
      _questions[qIndex] = QuestionItem(
        number: _questions[qIndex].number,
        topCubes: _questions[qIndex].topCubes,
        bottomCubes: _questions[qIndex].bottomCubes,
        ichaarat: _questions[qIndex].ichaarat,
        taalakin: _questions[qIndex].taalakin,
        note: _questions[qIndex].note,
        questionText: AiService.questionText(verses[prevIdx]),
      );
    });
  }

  void _showWeightError() {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(AppLocalizations.of(context)!.maxTwoTalakin),
        backgroundColor: Theme.of(context).colorScheme.error,
        duration: Duration(seconds: 2),
      ),
    );
  }

  void _showUncheckMessage(BuildContext context) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(AppLocalizations.of(context)!.uncheckQuestionFirst),
        backgroundColor: Theme.of(context).colorScheme.error,
        duration: Duration(seconds: 2),
      ),
    );
  }

  void _resetForm() {
    _studentNameController.clear();
    _noteController.clear();
    setState(() {
      _numQuestions = 0;
      _questions = [];
      _category = [];
      _editingEvaluationId = null;
      _formError = null;
      _oldAhzabText = '';
      _rangeCriteria.clear();
      _rangeCriteria.add(_RangeCriterion());
      _expandedCriteria
        ..clear()
        ..add(0);
    });
    _resetVerseIndices();
  }

  Future<void> _checkAndShowAddRangeTooltip() async {
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getBool('add_range_tooltip_seen') == true) return;
    if (!mounted) return;
    await Future.delayed(const Duration(seconds: 1));
    if (!mounted) return;
    setState(() => _showAddRangeTooltip = true);
    await prefs.setBool('add_range_tooltip_seen', true);
  }

  void _hideAddRangeTooltip() {
    if (_showAddRangeTooltip) setState(() => _showAddRangeTooltip = false);
  }

  Widget _buildAddRangeTooltip() {
    return GestureDetector(
      onTap: _hideAddRangeTooltip,
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: 0.0, end: 1.0),
        duration: const Duration(milliseconds: 350),
        curve: Curves.easeOutBack,
        builder: (context, value, child) {
          return Transform.scale(
            scale: value,
            alignment: Alignment.bottomCenter,
            child: child,
          );
        },
        child: Container(
          margin: const EdgeInsets.symmetric(horizontal: 32),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [
                Theme.of(context).colorScheme.primaryContainer,
                Theme.of(context).colorScheme.secondaryContainer,
              ],
            ),
            borderRadius: BorderRadius.circular(16),
            boxShadow: [
              BoxShadow(
                color: Theme.of(context).colorScheme.shadow.withValues(alpha: 0.15),
                blurRadius: 12,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.lightbulb_outline,
                size: 20,
                color: Theme.of(context).colorScheme.primary,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'يمكنك اضافة عدة سور أو أحزاب من هنا',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: Theme.of(context).colorScheme.onPrimaryContainer,
                  ),
                  textAlign: TextAlign.center,
                ),
              ),
               const SizedBox(width: 6),
              Icon(
                Icons.keyboard_arrow_down,
                size: 18,
                color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.6),
              ),
            ],
          ),
        ),
      ),
    );
  }


  void _showQuranOverlay(int verseIndex) {
    if (verseIndex < 0 || verseIndex >= AiService.allVerses.length) return;
    final verse = AiService.allVerses[verseIndex];
    final suraNo = verse['sura_no'] as int;
    final ayaNo = verse['aya_no'] as int;
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      barrierColor: Colors.black38,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) {
        final mq = MediaQuery.of(context);
        final maxH = mq.size.height - mq.padding.top - mq.viewInsets.bottom - 24;
        return ClipRRect(
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          child: SizedBox(
            height: maxH.clamp(200.0, mq.size.height),
            child: QuranReaderScreen(
              initialSurah: suraNo,
              initialAyah: ayaNo,
              pageKey: 'gen-$suraNo-$ayaNo',
            ),
          ),
        );
      },
    );
  }

  Widget _questionWidget(int index, AppLocalizations l, ColorScheme cs) {
    final q = _questions[index];

    final headerContent = Directionality(
      textDirection: TextDirection.ltr,
      child: Row(
        children: [
          Container(
            width: 28,
            height: 28,
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  cs.primary.withValues(alpha: 0.8),
                  cs.primary.withValues(alpha: 0.4),
                ],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Center(
              child: Text(
                '${q.number}',
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 12,
                  color: cs.onPrimary,
                ),
              ),
            ),
          ),
          SizedBox(width: 8),
          Expanded(
            child: Text(
              '${l.question} ${q.number}',
              textAlign: TextAlign.start,
              style: TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 13,
                color: cs.onSurface,
              ),
            ),
          ),
          Checkbox(
            value: q.isComplete,
            onChanged: (v) => setState(() => q.isComplete = v ?? false),
            visualDensity: VisualDensity.compact,
            materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
          ),
        ],
      ),
    );

    final navContent = Center(
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _ayaNavButton(
            icon: Icons.skip_previous,
            tooltip: 'Next Aya',
            enabled: true,
            onPressed: () => _nextAya(index),
            cs: cs,
          ),
          SizedBox(width: 2),
          _ayaNavButton(
            icon: Icons.refresh,
            tooltip: 'Regenerate',
            enabled: _versesLoaded && !_isGenerating && _generateEnabled && _hasValidRange(),
            onPressed: q.isComplete
                ? () => _showUncheckMessage(context)
                : () => _generateQuestions(singleIndex: index),
            cs: cs,
          ),
          SizedBox(width: 2),
          _ayaNavButton(
            icon: Icons.skip_next,
            tooltip: 'Previous Aya',
            enabled: true,
            onPressed: () => _previousAya(index),
            cs: cs,
          ),
          SizedBox(width: 2),
          KeyedSubtree(
            key: index == 0 ? _quranButtonKey : null,
            child: _ayaNavButton(
              icon: Icons.menu_book,
              tooltip: 'Open in Quran',
              enabled: true,
              onPressed: () => _showQuranOverlay(_questionVerseIndices[index]),
              cs: cs,
            ),
          ),
        ],
      ),
    );

    return Container(
      margin: EdgeInsets.zero,
      padding: EdgeInsets.fromLTRB(16, 16, 16, 8),
      decoration: BoxDecoration(
        color: q.isComplete ? cs.primary.withValues(alpha: 0.04) : cs.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: q.isComplete
              ? cs.primary.withValues(alpha: 0.3)
              : cs.outlineVariant.withValues(alpha: 0.5),
        ),
      ),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            headerContent,
            if (q.questionText.isNotEmpty) ...[
              SizedBox(height: 8),
              navContent,
                SizedBox(height: 8),
                Container(
                  constraints: BoxConstraints(maxHeight: 120),
                  padding: EdgeInsets.all(12),
                  clipBehavior: Clip.hardEdge,
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [
                        cs.primary.withValues(alpha: 0.08),
                        cs.secondary.withValues(alpha: 0.08),
                      ],
                      begin: Alignment.centerLeft,
                      end: Alignment.centerRight,
                    ),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: cs.primary.withValues(alpha: 0.15)),
                  ),
                  child: SingleChildScrollView(
                      child: Text(
                        q.questionText,
                        style: TextStyle(
                          fontSize: 14,
                          height: 1.6,
                          color: cs.onSurface,
                        ),
                        textDirection: TextDirection.rtl,
                        textAlign: TextAlign.right,
                    ),
                  ),
                ),
              ],
              SizedBox(height: 12),
              Directionality(
                textDirection: TextDirection.ltr,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          ...List.generate(q.tSetCount, (tSetIndex) {
                      final top1 = q.topCubes[tSetIndex * 2];
                      final top2 = q.topCubes[tSetIndex * 2 + 1];
                      final bottom = q.bottomCubes[tSetIndex];
                      return Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                            _QuestionCube(
                              key: ValueKey('q${index}t${tSetIndex}a'),
                              filled: top1,
                              color: cs.primary,
                              onTap: q.isComplete
                                  ? () => _showUncheckMessage(context)
                                  : () {
                                      setState(() {
                                        final old = q.topCubes.toList();
                                        q.topCubes[tSetIndex * 2] = !q.topCubes[tSetIndex * 2];
                                        q.syncFromCubes();
                                        if (q.isOverWeight) {
                                          q.topCubes = old;
                                          q.syncFromCubes();
                                          _showWeightError();
                                        }
                                      });
                                    },
                            ),
                            SizedBox(width: 2),
                            _QuestionCube(
                              key: ValueKey('q${index}t${tSetIndex}b'),
                              filled: top2,
                              color: cs.primary,
                              onTap: q.isComplete
                                  ? () => _showUncheckMessage(context)
                                  : () {
                                      setState(() {
                                        final old = q.topCubes.toList();
                                        q.topCubes[tSetIndex * 2 + 1] =
                                            !q.topCubes[tSetIndex * 2 + 1];
                                        q.syncFromCubes();
                                        if (q.isOverWeight) {
                                          q.topCubes = old;
                                          q.syncFromCubes();
                                          _showWeightError();
                                        }
                                      });
                                    },
                            ),
                            ],
                          ),
                          SizedBox(height: 2),
                        _QuestionCube(
                          key: ValueKey('q${index}t${tSetIndex}c'),
                          filled: bottom,
                          color: cs.secondary,
                          onTap: q.isComplete
                              ? () => _showUncheckMessage(context)
                              : () {
                                  setState(() {
                                    final newVal = !q.bottomCubes[tSetIndex];
                                    q.bottomCubes[tSetIndex] = newVal;
                                    if (newVal) {
                                      q.topCubes[tSetIndex * 2] = true;
                                      q.topCubes[tSetIndex * 2 + 1] = true;
                                    }
                                    q.syncFromCubes();
                                    if (q.isOverWeight) {
                                      final excess = q.weightedScore - 2.0;
                                      final needRemove = (excess / 0.25).ceil();
                                      final available = q.countRemovableIchaarat(skipTSet: tSetIndex);
                                      if (available >= needRemove) {
                                        q.deselectIchaarat(needRemove, skipTSet: tSetIndex);
                                        q.syncFromCubes();
                                      } else {
                                        q.bottomCubes[tSetIndex] = !newVal;
                                        if (newVal) {
                                          q.topCubes[tSetIndex * 2] = false;
                                          q.topCubes[tSetIndex * 2 + 1] = false;
                                        }
                                        q.syncFromCubes();
                                      }
                                      _showWeightError();
                                    }
                                  });
                                },
                        ),
                        ],
                      );
                    }),
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              IconButton(
                                icon: Icon(Icons.add, size: 18, color: cs.primary),
                                tooltip: 'Add T-set',
                                onPressed: q.isComplete
                                    ? () => _showUncheckMessage(context)
                                    : () {
                                        setState(() {
                                          q.addTSet();
                                          q.syncFromCubes();
                                          if (q.isOverWeight) {
                                            q.removeTSet();
                                            q.syncFromCubes();
                                            ScaffoldMessenger.of(context).showSnackBar(
                                              SnackBar(
                                                content: Text(AppLocalizations.of(context)!.maxTwoTalakin),
                                                backgroundColor: cs.error,
                                                duration: Duration(seconds: 2),
                                              ),
                                            );
                                          }
                                        });
                                      },
                              ),
                              IconButton(
                                icon: Icon(Icons.remove, size: 18, color: cs.error),
                                tooltip: 'Remove T-set',
                                onPressed: q.isComplete && q.tSetCount <= 1
                                    ? null
                                    : q.isComplete
                                        ? () => _showUncheckMessage(context)
                                        : q.tSetCount <= 1
                                            ? null
                                            : () {
                                                setState(() {
                                                  q.removeTSet();
                                                  q.syncFromCubes();
                                                });
                                              },
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
              ],
            ),
          ),
          SizedBox(height: 32),
          Directionality(
            textDirection: TextDirection.ltr,
            child: Container(
              padding: EdgeInsets.all(4),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    cs.primary.withValues(alpha: 0.06),
                    cs.secondary.withValues(alpha: 0.06),
                  ],
                ),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: cs.outlineVariant.withValues(alpha: 0.3)),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: _scoreBox(
                      Icons.notifications,
                      '${q.ichaarat}',
                      l.totalIchaarat,
                      cs.primary,
                    ),
                  ),
                  Container(
                  width: 1,
                  height: 36,
                  color: cs.outlineVariant.withValues(alpha: 0.3),
                ),
                Expanded(
                  child: _scoreBox(
                    Icons.record_voice_over,
                    '${q.taalakin}',
                    l.totalTaalakin,
                    cs.secondary,
                  ),
                ),
              ],
            ),
          ),
          ),
          SizedBox(height: 16),
          if (q.note.isNotEmpty) ...[
            Container(
              width: double.infinity,
              padding: EdgeInsets.all(4),
              decoration: BoxDecoration(
                color: cs.surfaceContainerHighest.withValues(alpha: 0.5),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                q.note,
                style: TextStyle(
                  fontSize: 12,
                  color: cs.onSurfaceVariant,
                  fontStyle: FontStyle.italic,
                ),
              ),
            ),
          ],
          _fieldContainer(
            cs: cs,
            child: TextField(
              textAlign: TextAlign.right,
              textDirection: TextDirection.rtl,
              minLines: 2,
              maxLines: 3,
              decoration: _fieldInputDecoration(
                cs: cs,
                hintText: l.enterNoteHint,
              ),
              style: TextStyle(fontSize: 12),
              readOnly: q.isComplete,
              onTap: q.isComplete ? () => _showUncheckMessage(context) : null,
              onChanged: q.isComplete ? null : (v) => q.note = v,
            ),
          ),
        ],
        ),
      ),
    );
  }

  Widget _fieldContainer({
    required Widget child,
    required ColorScheme cs,
  }) {
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        gradient: LinearGradient(
          colors: [
            cs.surface,
            cs.surfaceContainerHighest.withValues(alpha: 0.3),
          ],
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
        ),
        border: Border.all(
          color: cs.outlineVariant.withValues(alpha: 0.5),
        ),
        boxShadow: [
          BoxShadow(
            color: cs.primary.withValues(alpha: 0.04),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: child,
      ),
    );
  }

  InputDecoration _fieldInputDecoration({
    required ColorScheme cs,
    String? labelText,
    String? hintText,
    IconData? prefixIcon,
  }) {
    return InputDecoration(
      isDense: true,
      labelText: labelText,
      hintText: hintText,
      hintStyle: TextStyle(fontSize: 13),
      labelStyle: TextStyle(fontSize: 13),
      prefixIcon: prefixIcon != null ? Icon(prefixIcon, size: 17) : null,
      filled: true,
      fillColor: Colors.transparent,
      contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      border: InputBorder.none,
      enabledBorder: InputBorder.none,
      focusedBorder: InputBorder.none,
      errorBorder: InputBorder.none,
      focusedErrorBorder: InputBorder.none,
    );
  }

  Widget _scoreBox(IconData icon, String value, String label, Color color) {
    return Padding(
      padding: EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, size: 14, color: color),
          SizedBox(width: 4),
          Text(
            value,
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.bold,
              color: color,
            ),
          ),
          SizedBox(width: 4),
          Text(
            label,
            style: TextStyle(
              fontSize: 10,
              color: color,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCriterionCard(int index, ColorScheme cs) {
    final l = AppLocalizations.of(context)!;
    final c = _rangeCriteria[index];
    final isExpanded = _expandedCriteria.contains(index);

    if (!isExpanded) {
      final sum = c.summary();
      final typeLabels = {
        QuestionRangeType.allQuran: l.rangeAllQuran,
        QuestionRangeType.quarter: l.rangeQuarter,
        QuestionRangeType.hizbRange: l.rangeHizbRange,
        QuestionRangeType.surahs: l.rangeSurahs,
        QuestionRangeType.surahPages: l.rangeSurahPages,
        QuestionRangeType.surahAyahRange: l.rangeSurahAyahRange,
      };
      return InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: () => setState(() => _expandedCriteria.add(index)),
        child: Container(
        margin: EdgeInsets.only(bottom: 6),
        padding: EdgeInsets.symmetric(horizontal: 10, vertical: 0),
        height: 48,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          gradient: LinearGradient(
            colors: [
              cs.surface,
              cs.surfaceContainerHighest.withValues(alpha: 0.3),
            ],
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
          ),
          border: Border.all(color: Colors.black.withValues(alpha: 0.5), width: 1.2),
          boxShadow: [
            BoxShadow(
              color: cs.primary.withValues(alpha: 0.04),
              blurRadius: 10,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        child: Row(
          children: [
            SizedBox(width: 4),
            Container(
              padding: EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                color: cs.primary.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(4),
              ),
              child: Text(
                typeLabels[c.type] ?? '',
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: cs.primary),
              ),
            ),
            SizedBox(width: 6),
            Expanded(
              child: Text(
                sum.isNotEmpty ? sum : '—',
                style: TextStyle(fontSize: 14, color: cs.onSurface),
                overflow: TextOverflow.ellipsis,
              ),
            ),
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: cs.primary.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Icon(Icons.keyboard_arrow_down_rounded, size: 22, color: cs.primary),
            ),
            SizedBox(width: 12),
            if (_rangeCriteria.length > 1)
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                    color: Color(0xFFD4686E).withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: IconButton(
                  icon: Icon(Icons.close, size: 18, color: Color(0xFFD4686E)),
                  visualDensity: VisualDensity.compact,
                  padding: EdgeInsets.zero,
                  constraints: BoxConstraints(minWidth: 36, minHeight: 36),
                  onPressed: () {
                    setState(() {
                      _rangeCriteria.removeAt(index);
                      _expandedCriteria.remove(index);
                      final shifted = <int>{};
                      for (final e in _expandedCriteria) {
                        shifted.add(e > index ? e - 1 : e);
                      }
                      _expandedCriteria
                        ..clear()
                        ..addAll(shifted);
                    });
                  },
                ),
              ),
          ],
        ),
      ),
      );
    }

    final card = Container(
      margin: EdgeInsets.only(bottom: 8),
      padding: EdgeInsets.all(12),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        gradient: LinearGradient(
          colors: [
            cs.surface,
            cs.surfaceContainerHighest.withValues(alpha: 0.3),
          ],
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
        ),
        border: Border.all(color: Colors.black.withValues(alpha: 0.5), width: 1.2),
        boxShadow: [
          BoxShadow(
            color: cs.primary.withValues(alpha: 0.04),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: _dropdownWrapper(
                  cs: cs,
                  child: DropdownButton<QuestionRangeType>(
                    key: index == 0 ? _rangeTypeKey : ValueKey('range_type_$index'),
                    value: c.type,
                    isExpanded: true,
                    isDense: true,
                    padding: EdgeInsets.symmetric(horizontal: 12),
                    icon: Icon(Icons.keyboard_arrow_down_rounded, size: 20, color: cs.primary.withValues(alpha: 0.8)),
                    dropdownColor: cs.surface,
                    elevation: 4,
                    style: TextStyle(fontSize: 13, color: cs.onSurface),
                    items: [
                      DropdownMenuItem(value: QuestionRangeType.allQuran, child: Text(l.rangeAllQuran, style: TextStyle(fontSize: 13))),
                      DropdownMenuItem(value: QuestionRangeType.quarter, child: Text(l.rangeQuarter, style: TextStyle(fontSize: 13))),
                      DropdownMenuItem(value: QuestionRangeType.hizbRange, child: Text(l.rangeHizbRange, style: TextStyle(fontSize: 13))),
                      DropdownMenuItem(value: QuestionRangeType.surahs, child: Text(l.rangeSurahs, style: TextStyle(fontSize: 13))),
                      DropdownMenuItem(value: QuestionRangeType.surahPages, child: Text(l.rangeSurahPages, style: TextStyle(fontSize: 13))),
                      DropdownMenuItem(value: QuestionRangeType.surahAyahRange, child: Text(l.rangeSurahAyahRange, style: TextStyle(fontSize: 13))),
                    ],
                    onChanged: (v) {
                      if (v == null) return;
                      setState(() {
                        c.type = v;
                        if (v != QuestionRangeType.surahs && v != QuestionRangeType.surahAyahRange && v != QuestionRangeType.surahPages) {
                          c.surahNumbers.clear();
                        }
                        if (v != QuestionRangeType.surahAyahRange) {
                          c.ayaFrom = null;
                          c.ayaTo = null;
                        }
                        if (v != QuestionRangeType.surahPages) {
                          c.pageFrom = null;
                          c.pageTo = null;
                        }
                        if (v != QuestionRangeType.hizbRange) {
                          c.hizbFrom = null;
                          c.hizbTo = null;
                        }
                        if (v != QuestionRangeType.quarter) {
                          c.quarterNumbers.clear();
                        }
                      });
                    },
                  ),
                ),
              ),
              SizedBox(width: 12),
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: cs.primary.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: IconButton(
                  icon: Icon(Icons.keyboard_arrow_up_rounded, size: 20, color: cs.primary),
                  visualDensity: VisualDensity.compact,
                  padding: EdgeInsets.zero,
                  constraints: BoxConstraints(minWidth: 32, minHeight: 32),
                  onPressed: () => setState(() => _expandedCriteria.remove(index)),
                ),
              ),
              SizedBox(width: 12),
              if (_rangeCriteria.length > 1)
                Container(
                  width: 32,
                  height: 32,
                  decoration: BoxDecoration(
                  color: Color(0xFFD4686E).withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: IconButton(
                    icon: Icon(Icons.close, size: 16, color: Color(0xFFD4686E)),
                    visualDensity: VisualDensity.compact,
                    padding: EdgeInsets.zero,
                    constraints: BoxConstraints(minWidth: 32, minHeight: 32),
                    onPressed: () {
                      setState(() {
                        _rangeCriteria.removeAt(index);
                        _expandedCriteria.remove(index);
                        final shifted = <int>{};
                        for (final e in _expandedCriteria) {
                          shifted.add(e > index ? e - 1 : e);
                        }
                        _expandedCriteria
                          ..clear()
                          ..addAll(shifted);
                      });
                    },
                  ),
                ),
            ],
          ),
          SizedBox(height: 10),
          _buildCriterionInputs(index, cs),
        ],
      ),
    );
    return card;
  }

  Widget _dropdownWrapper({
    required Widget child,
    required ColorScheme cs,
  }) {
    return Container(
      height: 40,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        gradient: LinearGradient(
          colors: [
            cs.surface,
            cs.surfaceContainerHighest.withValues(alpha: 0.3),
          ],
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
        ),
        border: Border.all(
          color: cs.outlineVariant.withValues(alpha: 0.5),
        ),
        boxShadow: [
          BoxShadow(
            color: cs.primary.withValues(alpha: 0.04),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: DropdownButtonHideUnderline(child: child),
      ),
    );
  }

  Widget _buildCriterionInputs(int index, ColorScheme cs) {
    final l = AppLocalizations.of(context)!;
    final c = _rangeCriteria[index];
    switch (c.type) {
      case QuestionRangeType.allQuran:
        return const SizedBox.shrink();

      case QuestionRangeType.hizbRange:
        return Column(
          children: [
            Directionality(
              textDirection: TextDirection.ltr,
              child: Row(
                children: [
                  Expanded(child: _hizbDropdown(cs, c.hizbTo, (v) {
                    setState(() => c.hizbTo = v);
                  }, label: l.to)),
                  SizedBox(width: 8),
                  Expanded(child: _hizbDropdown(cs, c.hizbFrom, (v) {
                    setState(() {
                      c.hizbFrom = v;
                      if (c.hizbTo == null || c.hizbTo == c.hizbFrom) {
                        c.hizbTo = v;
                      }
                    });
                  }, label: l.from)),
                ],
              ),
            ),
            ...List.generate(c.hizbSubRanges.length, (i) {
              final sub = c.hizbSubRanges[i];
              return Padding(
                padding: EdgeInsets.only(top: 8),
                child: Directionality(
                  textDirection: TextDirection.ltr,
                  child: Row(
                    children: [
                      Expanded(child: _hizbDropdown(cs, sub.$2, (v) {
                        setState(() => c.hizbSubRanges[i] = (sub.$1, v));
                      }, label: l.to)),
                      SizedBox(width: 8),
                      Expanded(child: _hizbDropdown(cs, sub.$1, (v) {
                        setState(() {
                          c.hizbSubRanges[i] = (v, (sub.$2 == null || sub.$2 == sub.$1) ? v : sub.$2);
                        });
                      }, label: l.from)),
                    ],
                  ),
                ),
              );
            }),
            SizedBox(height: 8),
            _subRangeButtons(cs,
              onAdd: () => setState(() => c.hizbSubRanges.add((null, null))),
              onRemove: c.hizbSubRanges.isNotEmpty
                  ? () => setState(() => c.hizbSubRanges.removeLast())
                  : () {},
            ),
          ],
        );

      case QuestionRangeType.surahs:
        return Column(
          children: [
            Directionality(
              textDirection: TextDirection.ltr,
              child: Row(
                children: [
                  Expanded(child: _surahDropdown(cs, c.surahTo ?? c.surahFrom, (v) {
                    setState(() => c.surahTo = v);
                  }, hintText: l.to)),
                  SizedBox(width: 8),
                  Expanded(child: _surahDropdown(cs, c.surahFrom, (v) {
                    setState(() => c.surahFrom = v);
                  }, hintText: l.from)),
                ],
              ),
            ),
            ...List.generate(c.surahSubRanges.length, (i) {
              final sub = c.surahSubRanges[i];
              return Padding(
                padding: EdgeInsets.only(top: 8),
                child: Directionality(
                  textDirection: TextDirection.ltr,
                  child: Row(
                    children: [
                      Expanded(child: _surahDropdown(cs, sub.$2 ?? sub.$1, (v) {
                        setState(() => c.surahSubRanges[i] = (sub.$1, v));
                      }, hintText: l.to)),
                      SizedBox(width: 8),
                      Expanded(child: _surahDropdown(cs, sub.$1, (v) {
                        setState(() => c.surahSubRanges[i] = (v, sub.$2));
                      }, hintText: l.from)),
                    ],
                  ),
                ),
              );
            }),
            SizedBox(height: 8),
            _subRangeButtons(cs,
              onAdd: () => setState(() => c.surahSubRanges.add((null, null))),
              onRemove: c.surahSubRanges.isNotEmpty
                  ? () => setState(() => c.surahSubRanges.removeLast())
                  : () {},
            ),
          ],
        );

      case QuestionRangeType.surahPages: {
        final suraNo = c.surahNumbers.isNotEmpty ? c.surahNumbers.first : null;
        final pageRange = suraNo != null ? AiService.surahPageRange(suraNo) : null;
        return Column(
          children: [
            _surahDropdown(cs, suraNo, (v) {
              setState(() {
                c.surahNumbers.clear();
                if (v != null) c.surahNumbers.add(v);
                c.pageFrom = null;
                c.pageTo = null;
              });
            }, hintText: c.surahNumbers.isNotEmpty ? l.addSurah : l.selectSurah),
            if (suraNo != null && pageRange != null) ...[
              SizedBox(height: 8),
              Directionality(
                textDirection: TextDirection.ltr,
                child: Row(
                  children: [
                    Expanded(
                      child: _pageDropdown(
                        cs,
                        c.pageTo != null ? c.pageTo! - pageRange.$1 + 1 : null,
                        (v) => setState(() => c.pageTo = v != null ? v + pageRange.$1 - 1 : null),
                        label: l.toPage,
                        count: pageRange.$2 - pageRange.$1 + 1,
                      ),
                    ),
                    SizedBox(width: 8),
                    Expanded(
                      child: _pageDropdown(
                        cs,
                        c.pageFrom != null ? c.pageFrom! - pageRange.$1 + 1 : null,
                        (v) {
                          setState(() {
                            final absPage = v != null ? v + pageRange.$1 - 1 : null;
                            c.pageFrom = absPage;
                            c.pageTo = absPage;
                          });
                        },
                        label: l.fromPage,
                        count: pageRange.$2 - pageRange.$1 + 1,
                      ),
                    ),
                  ],
                ),
              ),
            ],
            ...List.generate(c.surahPageSubRanges.length, (i) {
              final sub = c.surahPageSubRanges[i];
              final subSuraNo = sub.$1;
              final subPr = subSuraNo != null ? AiService.surahPageRange(subSuraNo) : null;
              return Padding(
                padding: EdgeInsets.only(top: 8),
                child: Column(
                  children: [
                    _surahDropdown(cs, subSuraNo, (v) {
                      setState(() => c.surahPageSubRanges[i] = (v, null, null));
                    }, hintText: l.selectSurah),
                    if (subSuraNo != null && subPr != null) ...[
                      SizedBox(height: 8),
                      Directionality(
                        textDirection: TextDirection.ltr,
                        child: Row(
                          children: [
                            Expanded(
                              child: _pageDropdown(
                                cs,
                                sub.$3 != null ? sub.$3! - subPr.$1 + 1 : null,
                                (v) => setState(() => c.surahPageSubRanges[i] = (sub.$1, sub.$2, v != null ? v + subPr.$1 - 1 : null)),
                                label: l.toPage,
                                count: subPr.$2 - subPr.$1 + 1,
                              ),
                            ),
                            SizedBox(width: 8),
                            Expanded(
                              child: _pageDropdown(
                                cs,
                                sub.$2 != null ? sub.$2! - subPr.$1 + 1 : null,
                                (v) {
                                  setState(() {
                                    final absPage = v != null ? v + subPr.$1 - 1 : null;
                                    c.surahPageSubRanges[i] = (sub.$1, absPage, absPage);
                                  });
                                },
                                label: l.fromPage,
                                count: subPr.$2 - subPr.$1 + 1,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              );
            }),
            SizedBox(height: 8),
            _subRangeButtons(cs,
              onAdd: () => setState(() => c.surahPageSubRanges.add((null, null, null))),
              onRemove: c.surahPageSubRanges.isNotEmpty
                  ? () => setState(() => c.surahPageSubRanges.removeLast())
                  : () {},
            ),
          ],
        );
      }

      case QuestionRangeType.surahAyahRange: {
        final suraNo = c.surahNumbers.isNotEmpty ? c.surahNumbers.first : null;
        final ayaCount = suraNo != null ? (AiService.surahAyaCount(suraNo) ?? 0) : 0;
        return Column(
          children: [
            _surahDropdown(cs, suraNo, (v) {
              setState(() {
                c.surahNumbers.clear();
                if (v != null) c.surahNumbers.add(v);
                c.ayaFrom = null;
                c.ayaTo = null;
              });
            }, hintText: c.surahNumbers.isNotEmpty ? l.addSurah : l.selectSurah),
            if (suraNo != null && ayaCount > 0) ...[
              SizedBox(height: 8),
              Directionality(
                textDirection: TextDirection.ltr,
                child: Row(
                  children: [
                    Expanded(
                      child: _verseDropdown(cs, c.ayaTo, (v) {
                        setState(() => c.ayaTo = v);
                      }, label: l.toAyah, count: ayaCount),
                    ),
                    SizedBox(width: 8),
                    Expanded(
                      child: _verseDropdown(cs, c.ayaFrom, (v) {
                        setState(() {
                          c.ayaFrom = v;
                          if (c.ayaTo == null || c.ayaTo == c.ayaFrom) {
                            c.ayaTo = v;
                          }
                        });
                      }, label: l.fromAyah, count: ayaCount),
                    ),
                  ],
                ),
              ),
            ],
            ...List.generate(c.surahAyahSubRanges.length, (i) {
              final sub = c.surahAyahSubRanges[i];
              final subSuraNo = sub.$1;
              final subAyaCount = subSuraNo != null ? (AiService.surahAyaCount(subSuraNo) ?? 0) : 0;
              return Padding(
                padding: EdgeInsets.only(top: 8),
                child: Column(
                  children: [
                    _surahDropdown(cs, subSuraNo, (v) {
                      setState(() => c.surahAyahSubRanges[i] = (v, null, null));
                    }, hintText: l.selectSurah),
                    if (subSuraNo != null && subAyaCount > 0) ...[
                      SizedBox(height: 8),
                      Directionality(
                        textDirection: TextDirection.ltr,
                        child: Row(
                          children: [
                            Expanded(
                              child: _verseDropdown(cs, sub.$3, (v) {
                                setState(() => c.surahAyahSubRanges[i] = (sub.$1, sub.$2, v));
                              }, label: l.toAyah, count: subAyaCount),
                            ),
                            SizedBox(width: 8),
                            Expanded(
                              child: _verseDropdown(cs, sub.$2, (v) {
                                setState(() {
                                  c.surahAyahSubRanges[i] = (sub.$1, v, v);
                                });
                              }, label: l.fromAyah, count: subAyaCount),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              );
            }),
            SizedBox(height: 8),
            _subRangeButtons(cs,
              onAdd: () => setState(() => c.surahAyahSubRanges.add((null, null, null))),
              onRemove: c.surahAyahSubRanges.isNotEmpty
                  ? () => setState(() => c.surahAyahSubRanges.removeLast())
                  : () {},
            ),
          ],
        );
      }

      case QuestionRangeType.quarter:
        return _quarterSelector(cs, c);
    }
  }

  Widget _subRangeButtons(ColorScheme cs, {required VoidCallback onAdd, required VoidCallback onRemove}) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        GestureDetector(
          onTap: onAdd,
          child: Container(
            padding: EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: cs.primary.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(16),
            ),
            child: Icon(Icons.add_circle_outline_rounded, size: 22, color: cs.primary),
          ),
        ),
        SizedBox(width: 6),
        GestureDetector(
          onTap: onRemove,
          child: Container(
            padding: EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: cs.primary.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(16),
            ),
            child: Icon(Icons.remove_circle_outline_rounded, size: 22, color: cs.primary),
          ),
        ),
      ],
    );
  }

  Widget _hizbDropdown(ColorScheme cs, int? value, ValueChanged<int?> onChanged, {required String label}) {
    return _dropdownWrapper(
      cs: cs,
      child: DropdownButton<int>(
        value: value,
        isExpanded: true,
        padding: EdgeInsets.symmetric(horizontal: 12, vertical: 4),
        hint: Text(label, style: TextStyle(fontSize: 15, color: cs.onSurfaceVariant)),
        icon: Icon(Icons.keyboard_arrow_down_rounded, size: 22, color: cs.primary.withValues(alpha: 0.8)),
        dropdownColor: cs.surface,
        elevation: 4,
        style: TextStyle(fontSize: 15, color: cs.onSurface),
        items: List.generate(60, (i) => i + 1).map((n) {
          return DropdownMenuItem(value: n, child: Text('$n', style: TextStyle(fontSize: 15)));
        }).toList(),
        onChanged: onChanged,
      ),
    );
  }

  Widget _surahDropdown(ColorScheme cs, int? value, ValueChanged<int?> onChanged, {required String hintText}) {
    final surahs = AiService.surahList;
    return _dropdownWrapper(
      cs: cs,
      child: DropdownButton<int>(
        value: value,
        isExpanded: true,
        isDense: true,
        padding: EdgeInsets.symmetric(horizontal: 12),
        hint: Text(hintText, style: TextStyle(fontSize: 13, color: cs.onSurfaceVariant)),
        icon: Icon(Icons.keyboard_arrow_down_rounded, size: 20, color: cs.primary.withValues(alpha: 0.8)),
        dropdownColor: cs.surface,
        elevation: 4,
        style: TextStyle(fontSize: 13, color: cs.onSurface),
        items: surahs.map((s) {
          final no = s['number'] as int;
          final name = s['nameAr'] as String? ?? '';
          return DropdownMenuItem(value: no, child: Text('$no. $name', style: TextStyle(fontSize: 13)));
        }).toList(),
        onChanged: onChanged,
      ),
    );
  }

  Widget _pageDropdown(ColorScheme cs, int? value, ValueChanged<int?> onChanged, {required String label, required int count}) {
    return _dropdownWrapper(
      cs: cs,
      child: DropdownButton<int>(
        value: value,
        isExpanded: true,
        isDense: true,
        padding: EdgeInsets.symmetric(horizontal: 12),
        hint: Text(label, style: TextStyle(fontSize: 13, color: cs.onSurfaceVariant)),
        icon: Icon(Icons.keyboard_arrow_down_rounded, size: 20, color: cs.primary.withValues(alpha: 0.8)),
        dropdownColor: cs.surface,
        elevation: 4,
        style: TextStyle(fontSize: 13, color: cs.onSurface),
        items: List.generate(count, (i) => i + 1).map((n) {
          return DropdownMenuItem(value: n, child: Text('$n', style: TextStyle(fontSize: 13)));
        }).toList(),
        onChanged: onChanged,
      ),
    );
  }

  Widget _verseDropdown(ColorScheme cs, int? value, ValueChanged<int?> onChanged, {required String label, required int count}) {
    return _dropdownWrapper(
      cs: cs,
      child: DropdownButton<int>(
        value: value,
        isExpanded: true,
        isDense: true,
        padding: EdgeInsets.symmetric(horizontal: 12),
        hint: Text(label, style: TextStyle(fontSize: 13, color: cs.onSurfaceVariant)),
        icon: Icon(Icons.keyboard_arrow_down_rounded, size: 20, color: cs.primary.withValues(alpha: 0.8)),
        dropdownColor: cs.surface,
        elevation: 4,
        style: TextStyle(fontSize: 13, color: cs.onSurface),
        items: List.generate(count, (i) => i + 1).map((n) {
          return DropdownMenuItem(value: n, child: Text('$n', style: TextStyle(fontSize: 13)));
        }).toList(),
        onChanged: onChanged,
      ),
    );
  }

  Widget _quarterSelector(ColorScheme cs, _RangeCriterion c) {
    final l = AppLocalizations.of(context)!;
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      children: List.generate(4, (i) {
        final q = i + 1;
        final selected = c.quarterNumbers.contains(q);
        return ChoiceChip(
          label: Text(l.quarterLabel(q), style: TextStyle(fontSize: 12)),
          selected: selected,
          selectedColor: cs.primary.withValues(alpha: 0.15),
          visualDensity: VisualDensity.compact,
          onSelected: _isGenerating
              ? null
              : (val) {
                  setState(() {
                    if (val) {
                      c.quarterNumbers.add(q);
                    } else {
                      c.quarterNumbers.remove(q);
                    }
                  });
                },
        );
      }),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final cs = Theme.of(context).colorScheme;
    final isRtl = l.localeName == 'ar';
    final auth = Provider.of<AuthService>(context, listen: false);
    final userId = auth.currentUser?.uid;
    return Stack(
      children: [
        PopScope(
          canPop: true,
          onPopInvokedWithResult: (didPop, _) {
            if (!didPop || _submitted) return;
            _draftCache[_draftKey] = _captureDraft();
            _persistDraft();
          },
          child: AppScaffold(
          title: widget.taadiaTitle,
          actions: [
              IconButton(
                icon: Icon(Icons.menu_book),
                tooltip: 'القرآن',
                onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => QuranReaderScreen(pageKey: 'eval-appbar')),
            ),
          ),
      ],
      body: Directionality(
        textDirection: isRtl ? TextDirection.rtl : TextDirection.ltr,
        child: _taadiaActive
          ? GestureDetector(
              behavior: HitTestBehavior.translucent,
              onTap: () {
                if (_expandedCriteria.isNotEmpty) {
                  setState(() => _expandedCriteria.clear());
                }
              },
              child: SingleChildScrollView(
              controller: _scrollController,
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              padding: EdgeInsets.all(20),
              // Bouncing would let a fast fling run past the end of the page,
              // past the Save Taadia button, and leave the header stuck
              // part-collapsed with the content detached from it.
              physics: const ClampingScrollPhysics(),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      l.studentEvaluation,
                      style: TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.bold,
                        color: cs.onSurface,
                      ),
                    ),
                    SizedBox(height: 12),
                    Builder(builder: (ctx) {
                      // Was: Provider.of<TaadiaService>(ctx, listen: true).
                      // Listening at the root of the build made the whole
                      // 3600-line form -- every range criterion card, the
                      // question pager and all of its built pages -- rebuild on
                      // *any* TaadiaService notification. TaadiaService notifies
                      // on connectivity changes, on every offline-queue flush
                      // and when the background Quran downloader reports
                      // progress, so scrolling or swiping between questions
                      // would interleave with a full form rebuild and drop
                      // frames for no reason.
                      //
                      // context.select watches only the description string, so
                      // the rest of the form is untouched by unrelated service
                      // traffic and only this box rebuilds if it really changed.
                      final description = context.select<TaadiaService, String>(
                        (ts) => ts.taadias
                            .where((t) => t.id == widget.taadiaId)
                            .firstOrNull
                            ?.description ??
                            '',
                      );
                      if (description.trim().isEmpty) return SizedBox.shrink();
                      return Padding(
                        padding: EdgeInsets.only(bottom: 12),
                        child: Container(
                          width: double.infinity,
                          padding: EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                          decoration: BoxDecoration(
                            color: cs.primary.withValues(alpha: 0.08),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: cs.primary.withValues(alpha: 0.2)),
                          ),
                          child: Text(
                            description,
                            style: TextStyle(
                              fontSize: 14,
                              height: 1.5,
                              color: cs.onSurface,
                            ),
                            textDirection: isRtl ? TextDirection.rtl : TextDirection.ltr,
                            textAlign: isRtl ? TextAlign.right : TextAlign.left,
                          ),
                        ),
                      );
                    }),
                    SizedBox(height: 8),
                    _fieldContainer(
                      cs: cs,
                      child: TextFormField(
                        controller: _evaluatorNameController,
                        decoration: _fieldInputDecoration(
                          cs: cs,
                          labelText: l.evaluatorName,
                          hintText: l.yourNameHint,
                          prefixIcon: Icons.person_outline,
                        ),
                        textInputAction: TextInputAction.next,
                      ),
                    ),
                    SizedBox(height: 16),
                    _fieldContainer(
                      cs: cs,
                      child: TextFormField(
                        controller: _studentNameController,
                        decoration: _fieldInputDecoration(
                          cs: cs,
                          labelText: l.studentName,
                          hintText: l.studentNameHint,
                          prefixIcon: Icons.school_outlined,
                        ),
                        textInputAction: TextInputAction.done,
                        onFieldSubmitted: (_) => _submit(),
                      ),
                    ),
                    if (widget.classifications.isNotEmpty) ...[
                      SizedBox(height: 16),
                      ...widget.classifications.asMap().entries.map((entry) {
                        final i = entry.key;
                        final cfg = entry.value;
                        final savedValue = _classificationValues[cfg.name];
                        final validValue = cfg.options.contains(savedValue) ? savedValue : null;
                        return Padding(
                          padding: EdgeInsets.only(bottom: 12),
                          child: _fieldContainer(
                            cs: cs,
                            child: DropdownButtonFormField<String>(
                              key: ValueKey('class_${cfg.name}'),
                              initialValue: validValue,
                              autovalidateMode: AutovalidateMode.disabled,
                              validator: (val) {
                                if (val == null || val.isEmpty) {
                                  return isRtl ? 'اختر كلمة' : 'Please select an option';
                                }
                                return null;
                              },
                              icon: Icon(Icons.keyboard_arrow_down_rounded, size: 22, color: cs.primary.withValues(alpha: 0.8)),
                    dropdownColor: cs.surface,
                              elevation: 4,
                              style: TextStyle(fontSize: 14, color: cs.onSurface),
                              decoration: _fieldInputDecoration(
                                cs: cs,
                                labelText: cfg.name.isNotEmpty
                                    ? cfg.name
                                    : '${l.select} ${i + 1}',
                                hintText: l.select,
                                prefixIcon: Icons.label_outline,
                              ),
                              items: cfg.options.map((opt) {
                                return DropdownMenuItem(
                                  value: opt,
                                  child: Text(opt, style: TextStyle(color: cs.onSurface)),
                                );
                              }).toList(),
                              onChanged: (val) {
                                setState(() {
                                  if (val != null) {
                                    _classificationValues[cfg.name] = val;
                                  }
                                });
                              },
                            ),
                          ),
                        );
                      }),
                    ],
                    if (_taadiaCategories.isNotEmpty) ...[
                      SizedBox(height: 16),
                      Container(
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: cs.outlineVariant),
                        ),
                        padding: EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Icon(Icons.category_outlined, size: 20, color: cs.primary),
                                SizedBox(width: 8),
                                Text(
                                  l.selectCategory,
                                  style: TextStyle(color: cs.onSurfaceVariant),
                                ),
                              ],
                            ),
                            SizedBox(height: 12),
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: _taadiaCategories.map((cat) {
                                final selected = _category.contains(cat);
                                return FilterChip(
                                  label: Text(cat),
                                  selected: selected,
          selectedColor: cs.primary.withValues(alpha: 0.15),
                                  checkmarkColor: cs.primary,
                                  onSelected: (val) {
                                    setState(() {
                                      if (val) {
                                        _category.add(cat);
                                      } else {
                                        _category.remove(cat);
                                      }
                                    });
                                  },
                                );
                              }).toList(),
                            ),
                          ],
                        ),
                      ),
                    ],

                    SizedBox(height: 16),
                    _fieldContainer(
                      cs: cs,
                      child: DropdownButtonFormField<int>(
                        value: _numQuestions > 0 ? _numQuestions : null,
                        icon: Icon(Icons.keyboard_arrow_down_rounded, size: 18, color: cs.primary.withValues(alpha: 0.8)),
                        dropdownColor: cs.surface,
                        elevation: 4,
                        style: TextStyle(fontSize: 13, color: cs.onSurface),
                        decoration: _fieldInputDecoration(
                          cs: cs,
                          labelText: l.numberOfQuestions,
                          prefixIcon: Icons.quiz_outlined,
                        ),
                        items: List.generate(60, (i) => i + 1).map((n) {
                          return DropdownMenuItem(
                            value: n,
                            child: Text('$n'),
                          );
                        }).toList(),
                        onChanged: (val) {
                          final count = val ?? 0;
                          setState(() {
                            _numQuestions = count;
                            _initQuestions(count);
                          });
                        },
                      ),
                    ),
                    SizedBox(height: 16),

                    // Range summary banner
                    if (_oldAhzabText.isNotEmpty && _generateSummary().isNotEmpty)
                      Padding(
                        padding: EdgeInsets.only(bottom: 12),
                        child: Container(
                          width: double.infinity,
                          padding: EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: cs.tertiary.withValues(alpha: 0.08),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: cs.tertiary.withValues(alpha: 0.2)),
                          ),
                          child: Row(
                            children: [
                              Icon(Icons.info_outline, size: 18, color: cs.tertiary),
                              SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  l.previousRange(_generateSummary()),
                    style: TextStyle(fontSize: 13, color: cs.onSurface),
                                ),
                              ),
                              IconButton(
                                icon: Icon(Icons.close, size: 16, color: cs.onSurfaceVariant),
                                onPressed: () => setState(() => _oldAhzabText = ''),
                                visualDensity: VisualDensity.compact,
                              ),
                            ],
                          ),
                        ),
                      ),

                    ...List.generate(_rangeCriteria.length, (i) =>
                        _buildCriterionCard(i, cs)),

                    // Add criterion button
                    Center(
                      child: Stack(
                        clipBehavior: Clip.none,
                        children: [
                          Container(
                            key: _addRangeKey,
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                color: cs.primary.withValues(alpha: 0.4),
                                width: 1.5,
                              ),
                              color: cs.primaryContainer.withValues(alpha: 0.2),
                            ),
                            child: InkWell(
                              borderRadius: BorderRadius.circular(14),
                              onTap: () {
                                setState(() {
                                  _rangeCriteria.add(_RangeCriterion());
                                  final newLen = _rangeCriteria.length;
                                  if (newLen >= 3) {
                                    _expandedCriteria
                                      ..clear()
                                      ..add(newLen - 1);
                                  } else {
                                    _expandedCriteria
                                      ..clear()
                                      ..addAll(List.generate(newLen, (i) => i));
                                  }
                                });
                              },
                              child: Padding(
                                padding: EdgeInsets.symmetric(horizontal: 24, vertical: 14),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Container(
                                      padding: EdgeInsets.all(6),
                                      decoration: BoxDecoration(
                                        color: cs.primary,
                                        shape: BoxShape.circle,
                                      ),
                                      child: Icon(Icons.add, size: 16, color: cs.onPrimary),
                                    ),
                                    SizedBox(width: 10),
                                    Text(
                                      l.addRange,
                                      style: TextStyle(
                                        fontWeight: FontWeight.w600,
                                        fontSize: 14,
                                        color: cs.primary,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                          if (_showAddRangeTooltip)
                            Positioned(
                              bottom: 60,
                              left: 0,
                              right: 0,
                              child: _buildAddRangeTooltip(),
                            ),
                        ],
                      ),
                    ),
                    SizedBox(height: 16),

                    // Generate button
                    Directionality(
                      textDirection: TextDirection.ltr,
                      child: Row(
                        children: [
                          Expanded(
                            child: SizedBox(
                              width: double.infinity,
                              child: ElevatedButton.icon(
                                key: _generateKey,
                                icon: _isGenerating
                                    ? SizedBox(
                                        width: 18, height: 18,
                                        child: CircularProgressIndicator(strokeWidth: 2, color: cs.onPrimary),
                                      )
                                    : Icon(Icons.auto_awesome, size: 18),
                                label: Text(l.generateQuestions),
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: cs.primary,
                                  foregroundColor: cs.onPrimary,
                                  padding: EdgeInsets.symmetric(vertical: 14),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                ),
                                onPressed: (!_versesLoaded || _isGenerating || !_generateEnabled) ? null : () => _generateQuestions(),
                              ),
                            ),
                          ),
                          SizedBox(width: 12),
                            Switch(
                              value: _generateEnabled,
                              onChanged: (v) => setState(() {
                                _generateEnabled = v;
                                if (!v) {
                                  for (final q in _questions) {
                                    q.questionText = '';
                                  }
                                }
                              }),
                            ),
                        ],
                      ),
                    ),

                    SizedBox(height: 16),
                    if (_questions.isNotEmpty) ...[
                      Text(
                        l.questions,
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                          color: cs.onSurface,
                        ),
                      ),
                      SizedBox(height: 16),
                      _QuestionPager(
                          controller: _pageController,
                          itemCount: _questions.length,
                          itemBuilder: (i) => _questionWidget(i, l, cs),
                        ),
                      SizedBox(height: 12),
                      Center(
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(
                                  color: cs.primary.withValues(alpha: 0.4),
                                  width: 1.5,
                                ),
                                color: cs.primaryContainer.withValues(alpha: 0.2),
                              ),
                              child: InkWell(
                                borderRadius: BorderRadius.circular(14),
                                onTap: _questions.length < 60
                                    ? () {
                                        final currentIdx = _pageController.page?.round() ?? 0;
                                        setState(() {
                                          _questions.add(QuestionItem(
                                              number: _questions.length + 1));
                                          _numQuestions = _questions.length;
                                        });
                                        _resetVerseIndices();
                                        WidgetsBinding.instance.addPostFrameCallback((_) {
                                          _pageController.animateToPage(
                                            currentIdx,
                                            duration: Duration(milliseconds: 200),
                                            curve: Curves.easeInOut,
                                          );
                                        });
                                      }
                                    : null,
                                child: Padding(
                                  padding: EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Container(
                                        padding: EdgeInsets.all(4),
                                        decoration: BoxDecoration(
                                          color: _questions.length < 60 ? cs.primary : cs.onSurfaceVariant.withValues(alpha: 0.3),
                                          shape: BoxShape.circle,
                                        ),
                                        child: Icon(Icons.add, size: 12, color: _questions.length < 60 ? cs.onPrimary : cs.onSurfaceVariant),
                                      ),
                                      SizedBox(width: 6),
                                      Text(
                                        l.add,
                                        style: TextStyle(
                                          fontWeight: FontWeight.w600,
                                          fontSize: 12,
                                          color: _questions.length < 60 ? cs.primary : cs.onSurfaceVariant,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                            SizedBox(width: 12),
                            Container(
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(
                                  color: cs.primary.withValues(alpha: 0.4),
                                  width: 1.5,
                                ),
                                color: cs.primaryContainer.withValues(alpha: 0.2),
                              ),
                              child: InkWell(
                                borderRadius: BorderRadius.circular(14),
                                onTap: _questions.length > 1
                                    ? () {
                                        final curIdx = _pageController.page?.round() ?? 0;
                                        setState(() {
                                          _questions.removeLast();
                                          _numQuestions = _questions.length;
                                        });
                                        _resetVerseIndices();
                                        final newIdx = curIdx.clamp(0, _questions.length - 1);
                                        _pageController.animateToPage(
                                          newIdx,
                                          duration: Duration(milliseconds: 200),
                                          curve: Curves.easeInOut,
                                        );
                                      }
                                    : null,
                                child: Padding(
                                  padding: EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Container(
                                        padding: EdgeInsets.all(4),
                                        decoration: BoxDecoration(
                                          color: _questions.length > 1 ? cs.primary : cs.onSurfaceVariant.withValues(alpha: 0.3),
                                          shape: BoxShape.circle,
                                        ),
                                        child: Icon(Icons.remove, size: 12, color: _questions.length > 1 ? cs.onPrimary : cs.onSurfaceVariant),
                                      ),
                                      SizedBox(width: 6),
                                      Text(
                                        l.remove,
                                        style: TextStyle(
                                          fontWeight: FontWeight.w600,
                                          fontSize: 12,
                                          color: _questions.length > 1 ? cs.primary : cs.onSurfaceVariant,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      SizedBox(height: 16),
                    ],
                    Text(
                      l.note,
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        color: cs.onSurface,
                      ),
                    ),
                    SizedBox(height: 8),
                    _fieldContainer(
                      cs: cs,
                      child: TextFormField(
                        controller: _noteController,
                        maxLines: 3,
                        decoration: _fieldInputDecoration(
                          cs: cs,
                          hintText: l.enterNoteHint,
                        ),
                      ),
                    ),
                    if (_formError != null)
                      Padding(
                        padding: EdgeInsets.only(top: 16),
                        child: Container(
                          width: double.infinity,
                          padding: EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: cs.error.withValues(alpha: 0.08),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: cs.error.withValues(alpha: 0.3),
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: _formError!
                                .split('\n')
                                .map(
                                  (e) => Padding(
                                    padding: EdgeInsets.only(bottom: 4),
                                    child: Row(
                                      children: [
                                        Icon(
                                          Icons.error_outline,
                                          size: 16,
                                          color: cs.error,
                                        ),
                                        SizedBox(width: 8),
                                        Expanded(
                                          child: Text(
                                            e,
                                            style: TextStyle(
                                              color: cs.error,
                                              fontSize: 13,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                )
                                .toList(),
                          ),
                        ),
                      ),
                    SizedBox(height: 24),
                    SizedBox(
                        width: double.infinity,
                        height: 50,
                        child: ElevatedButton(
                          onPressed: _loading ? null : _submit,
                        child: _loading
                            ? SizedBox(
                                  width: 24,
                                  height: 24,
                                  child: CircularProgressIndicator(
                                    color: cs.onPrimary,
                                    strokeWidth: 2.5,
                                  ),
                                )
                            : Text(
                                _isEditing
                                    ? l.updateEvaluation
                                    : l.saveEvaluation,
                                style: TextStyle(fontSize: 16),
                              ),
                      ),
                    ),
                    SizedBox(height: 32),
                  ],
                ),
              ),
            )
            )
          : Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.lock_outline, size: 64, color: cs.outlineVariant),
                  SizedBox(height: 16),
                  Text(
                    l.taadiaClosed,
                    style: TextStyle(fontSize: 18, color: cs.primary),
                  ),
                  SizedBox(height: 8),
                  TextButton(
                onPressed: () => Navigator.pop(context),
                    child: Text(l.goBack),
                  ),
                ],
              ),
            ),
          ),
        ),
        ),
        OnboardingOverlay(
          key: _onboardingKey,
          storageKey: 'eval_onboarding_v3',
          userId: userId,
          steps: [
            OnboardingStep(
              targetKey: _rangeTypeKey,
              title: isRtl ? 'اختر مقدار الحفظ' : 'Choose Memorization Amount',
              description: isRtl
                  ? 'اختر مقدار الحفظ من هنا'
                  : 'Choose the memorization amount from here',
              icon: Icons.menu_book_outlined,
            ),
            OnboardingStep(
              targetKey: _generateKey,
              title: isRtl ? 'توليد الأسئلة' : 'Generate Questions',
              description: isRtl
                  ? 'اضغط هنا لتوليد الأسئلة بناءً على النطاق المحدد'
                  : 'Tap here to generate questions based on your selected range',
              icon: Icons.auto_awesome,
              isLast: true,
            ),
            OnboardingStep(
              targetKey: _quranButtonKey,
              title: isRtl ? 'فتح في القرآن' : 'Open in Quran',
              description: isRtl
                  ? 'اضغط هنا لفتح الآية في القرآن بعد توليد السؤال'
                  : 'Tap here to open the verse in Quran after question is generated',
              icon: Icons.menu_book,
            ),
          ],
        ),
      ],
    );
  }

  void _showShortcutPanel() {
    _shortcutIndex = 0;
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetContext) {
        return StatefulBuilder(
          builder: (ctx, setSheetState) {
            return DraggableScrollableSheet(
              expand: false,
              initialChildSize: 0.65,
              maxChildSize: 0.95,
              minChildSize: 0.35,
              builder: (ctx2, sc) {
                final cs = Theme.of(context).colorScheme;
                return _shortcutBody(cs, setSheetState, sc, ctx2);
              },
            );
          },
        );
      },
    );
  }

  Widget _shortcutBody(ColorScheme cs, void Function(void Function()) setSheetState,
      ScrollController sc, BuildContext sheetCtx) {
    final q = _questions[_shortcutIndex];
    final l = AppLocalizations.of(context)!;
    return SingleChildScrollView(
      controller: sc,
      padding: EdgeInsets.all(16),
      child: Column(
        children: [
          Center(
            child: Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: cs.outlineVariant,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          SizedBox(height: 12),
          Row(
            children: [
              IconButton(
                icon: Icon(Icons.arrow_upward, size: 20),
                visualDensity: VisualDensity.compact,
                onPressed: _shortcutIndex > 0
                    ? () => setSheetState(() => _shortcutIndex--)
                    : null,
              ),
              IconButton(
                icon: Icon(Icons.arrow_downward, size: 20),
                visualDensity: VisualDensity.compact,
                onPressed: _shortcutIndex < _questions.length - 1
                    ? () => setSheetState(() => _shortcutIndex++)
                    : null,
              ),
              SizedBox(width: 8),
              Text('${_shortcutIndex + 1} / ${_questions.length}',
                  style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 15,
                      color: cs.onSurface)),
              Spacer(),
              IconButton(
                icon: Icon(Icons.fullscreen, size: 20),
                visualDensity: VisualDensity.compact,
                tooltip: 'Expand',
                onPressed: () => Navigator.pop(sheetCtx),
              ),
            ],
          ),
          if (q.questionText.isNotEmpty) ...[
            SizedBox(height: 8),
            Container(
              width: double.infinity,
              padding: EdgeInsets.all(12),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    cs.primary.withValues(alpha: 0.08),
                    cs.secondary.withValues(alpha: 0.08),
                  ],
                ),
                borderRadius: BorderRadius.circular(10),
                border:
                    Border.all(color: cs.primary.withValues(alpha: 0.15)),
              ),
              child: Text(q.questionText,
                  style: TextStyle(fontSize: 13, height: 1.5),
                  textDirection: TextDirection.rtl,
                  textAlign: TextAlign.right),
            ),
          ],
          SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: List.generate(q.tSetCount, (tSetIndex) {
                    final top1 = q.topCubes[tSetIndex * 2];
                    final top2 = q.topCubes[tSetIndex * 2 + 1];
                    final bottom = q.bottomCubes[tSetIndex];
                    return Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            _shortcutCube(
                              filled: top1,
                              color: cs.primary,
                              onTap: () {
                                setSheetState(() {
                                  final old = q.topCubes.toList();
                                  q.topCubes[tSetIndex * 2] =
                                      !q.topCubes[tSetIndex * 2];
                                  q.syncFromCubes();
                                  if (q.isOverWeight) {
                                    q.topCubes = old;
                                    q.syncFromCubes();
                                  }
                                });
                              },
                            ),
                            SizedBox(width: 3),
                            _shortcutCube(
                              filled: top2,
                              color: cs.primary,
                              onTap: () {
                                setSheetState(() {
                                  final old = q.topCubes.toList();
                                  q.topCubes[tSetIndex * 2 + 1] =
                                      !q.topCubes[tSetIndex * 2 + 1];
                                  q.syncFromCubes();
                                  if (q.isOverWeight) {
                                    q.topCubes = old;
                                    q.syncFromCubes();
                                  }
                                });
                              },
                            ),
                          ],
                        ),
                        SizedBox(height: 3),
                        _shortcutCube(
                          filled: bottom,
                          color: cs.secondary,
                          onTap: () {
                            setSheetState(() {
                              final newVal = !q.bottomCubes[tSetIndex];
                              q.bottomCubes[tSetIndex] = newVal;
                              if (newVal) {
                                q.topCubes[tSetIndex * 2] = true;
                                q.topCubes[tSetIndex * 2 + 1] = true;
                              }
                              q.syncFromCubes();
                              if (q.isOverWeight) {
                                final excess = q.weightedScore - 2.0;
                                final needRemove = (excess / 0.25).ceil();
                                final available = q.countRemovableIchaarat(skipTSet: tSetIndex);
                                if (available >= needRemove) {
                                  q.deselectIchaarat(needRemove, skipTSet: tSetIndex);
                                  q.syncFromCubes();
                                } else {
                                  q.bottomCubes[tSetIndex] = !newVal;
                                  if (newVal) {
                                    q.topCubes[tSetIndex * 2] = false;
                                    q.topCubes[tSetIndex * 2 + 1] = false;
                                  }
                                  q.syncFromCubes();
                                }
                                _showWeightError();
                              }
                            });
                          },
                        ),
                      ],
                    );
                  }),
                ),
              ),
              Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    icon: Icon(Icons.add, size: 16, color: cs.primary),
                    visualDensity: VisualDensity.compact,
                    constraints: BoxConstraints(minWidth: 28, minHeight: 28),
                    onPressed: () {
                      setSheetState(() {
                        q.addTSet();
                        q.syncFromCubes();
                        if (q.isOverWeight) {
                          q.removeTSet();
                          q.syncFromCubes();
                        }
                      });
                    },
                  ),
                  IconButton(
                    icon: Icon(Icons.remove, size: 16, color: cs.error),
                    visualDensity: VisualDensity.compact,
                    constraints: BoxConstraints(minWidth: 28, minHeight: 28),
                    onPressed: q.tSetCount > 1
                        ? () => setSheetState(() {
                              q.removeTSet();
                              q.syncFromCubes();
                            })
                        : null,
                  ),
                ],
              ),
            ],
          ),
          SizedBox(height: 10),
          Row(
            children: [
              Icon(Icons.notifications, size: 14, color: cs.primary),
              SizedBox(width: 4),
              Text('${q.ichaarat}',
                  style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.bold,
                      color: cs.primary)),
              SizedBox(width: 4),
              Text('Ichaarat',
                  style: TextStyle(
                      fontSize: 10,
                      color: cs.primary,
                      fontWeight: FontWeight.w600)),
              SizedBox(width: 16),
              Icon(Icons.record_voice_over, size: 14, color: cs.secondary),
              SizedBox(width: 4),
              Text('${q.taalakin}',
                  style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.bold,
                      color: cs.secondary)),
              SizedBox(width: 4),
              Text('Taalakin',
                  style: TextStyle(
                      fontSize: 10,
                      color: cs.secondary,
                      fontWeight: FontWeight.w600)),
            ],
          ),
          SizedBox(height: 10),
          if (q.note.isNotEmpty) ...[
            Container(
              width: double.infinity,
              padding: EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: cs.surfaceContainerHighest.withValues(alpha: 0.5),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(q.note,
                  style: TextStyle(
                      fontSize: 12,
                      color: cs.onSurfaceVariant,
                      fontStyle: FontStyle.italic)),
            ),
            SizedBox(height: 8),
          ],
          _fieldContainer(
            cs: cs,
            child: TextField(
              decoration: _fieldInputDecoration(
                cs: cs,
                hintText: l.enterNoteHint,
              ),
              style: TextStyle(fontSize: 13),
              onChanged: (v) {
                q.note = v;
                setSheetState(() {});
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _shortcutCube({
    required bool filled,
    required Color color,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: Duration(milliseconds: 150),
        width: 28,
        height: 28,
        decoration: BoxDecoration(
          color: filled ? color.withValues(alpha: 0.15) : Colors.transparent,
          borderRadius: BorderRadius.circular(5),
          border: Border.all(
            color: filled ? color : color.withValues(alpha: 0.4),
            width: filled ? 2 : 1,
          ),
        ),
        child: filled
            ? Center(
                child: Icon(Icons.close, size: 14, color: color))
            : null,
      ),
    );
  }
}

class _QuestionPager extends StatefulWidget {
  final PageController controller;
  final int itemCount;
  final Widget Function(int index) itemBuilder;

  const _QuestionPager({
    required this.controller,
    required this.itemCount,
    required this.itemBuilder,
  });

  @override
  State<_QuestionPager> createState() => _QuestionPagerState();
}

class _QuestionPagerState extends State<_QuestionPager> {
  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Column(
      children: [
        SizedBox(
          height: 420,
          child: NotificationListener<ScrollNotification>(
            // Returning true here stopped the page's own vertical scroll
            // notifications from ever reaching AppScaffold, so the header
            // stopped following the scroll. Let them bubble; AppScaffold
            // already filters out non-vertical and nested (depth > 0) ones.
            onNotification: (_) => false,
            child: Directionality(
              textDirection: TextDirection.ltr,
              child: PageView.builder(
                controller: widget.controller,
                itemCount: widget.itemCount,
                itemBuilder: (_, i) => RepaintBoundary(
                  child: widget.itemBuilder(i),
                ),
              ),
            ),
          ),
        ),
        if (widget.itemCount > 1) ...[
          SizedBox(height: 12),
          _DotsNav(
            controller: widget.controller,
            count: widget.itemCount,
            cs: cs,
          ),
        ],
      ],
    );
  }
}

class _DotsNav extends StatefulWidget {
  final PageController controller;
  final int count;
  final ColorScheme cs;

  const _DotsNav({
    required this.controller,
    required this.count,
    required this.cs,
  });

  @override
  State<_DotsNav> createState() => _DotsNavState();
}

class _DotsNavState extends State<_DotsNav> {
  int _index = 0;

  @override
  void initState() {
    super.initState();
    _index = widget.controller.initialPage;
    widget.controller.addListener(_onScroll);
  }

  @override
  void didUpdateWidget(covariant _DotsNav old) {
    super.didUpdateWidget(old);
    if (old.controller != widget.controller) {
      old.controller.removeListener(_onScroll);
      widget.controller.addListener(_onScroll);
      _index = widget.controller.initialPage;
    }
    if (_index >= widget.count) {
      _index = widget.count - 1;
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onScroll);
    super.dispose();
  }

  void _onScroll() {
    final page = widget.controller.page;
    if (page == null) return;
    final nearest = page.round();
    if (nearest != _index) {
      setState(() => _index = nearest);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = widget.cs;
    final count = widget.count;
    final canPrev = _index > 0;
    final canNext = _index < count - 1;

    final dotSize = count <= 10 ? 10.0 : count <= 20 ? 8.0 : 6.0;
    final dotSpacing = dotSize + 3;

    return Center(
      child: Container(
        padding: EdgeInsets.symmetric(horizontal: 6, vertical: 5),
        decoration: BoxDecoration(
          color: cs.surfaceContainerHighest.withValues(alpha: 0.5),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: cs.outlineVariant.withValues(alpha: 0.5)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            GestureDetector(
              onTap: canNext
                  ? () => widget.controller.nextPage(
                      duration: Duration(milliseconds: 300),
                      curve: Curves.easeInOut,
                    )
                  : null,
              child: Icon(Icons.chevron_left, size: 16, color: canNext ? cs.onSurface : cs.outlineVariant),
            ),
            SizedBox(width: 4),
            SizedBox(
              width: count * dotSpacing,
              height: dotSize + 2,
              child: Stack(
                clipBehavior: Clip.hardEdge,
                children: [
                  ...List.generate(count, (i) {
                    final isActive = i == _index;
                    return AnimatedPositioned(
                      duration: Duration(milliseconds: 250),
                      curve: Curves.easeInOut,
                      left: i * dotSpacing,
                      top: isActive ? 0 : (dotSize + 2 - dotSize) / 2,
                      child: AnimatedContainer(
                        duration: Duration(milliseconds: 250),
                        width: dotSize,
                        height: isActive ? dotSize + 2 : dotSize,
                        decoration: BoxDecoration(
                          color: isActive
                              ? cs.primary
                              : i < _index
                                  ? cs.primary.withValues(alpha: 0.3)
                                  : cs.outline,
                          borderRadius: BorderRadius.circular(dotSize / 2),
                        ),
                      ),
                    );
                  }),
                ],
              ),
            ),
            SizedBox(width: 4),
            GestureDetector(
              onTap: canPrev
                  ? () => widget.controller.previousPage(
                      duration: Duration(milliseconds: 300),
                      curve: Curves.easeInOut,
                    )
                  : null,
              child: Icon(Icons.chevron_right, size: 16, color: canPrev ? cs.onSurface : cs.outlineVariant),
            ),
          ],
        ),
      ),
    );
  }
}
