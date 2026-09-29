import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

const _duas = [
  'رَبِّ زِدْنِي عِلْمًا – طه 114',
  'رَبِّ اشْرَحْ لِي صَدْرِي – طه 25',
  'وَيَسِّرْ لِي أَمْرِي – طه 26',
  'وَاحْلُلْ عُقْدَةً مِّن لِّسَانِي – طه 27',
  'رَبِّ هَبْ لِي حُكْمًا – الشعراء 83',
  'وَأَلْحِقْنِي بِالصَّالِحِينَ – الشعراء 83',
  'وَاجْعَل لِّي لِسَانَ صِدْقٍ فِي الْآخِرِينَ – الشعراء 84',
  'وَاجْعَلْنِي مِن وَرَثَةِ جَنَّةِ النَّعِيمِ – الشعراء 85',
  'وَلَا تُخْزِنِي يَوْمَ يُبْعَثُونَ – الشعراء 87',
  'رَبِّ هَبْ لِي مِنَ الصَّالِحِينَ – الصافات 100',
  'رَبِّ هَبْ لِي مِن لَّدُنكَ ذُرِّيَّةً طَيِّبَةً إِنَّكَ سَمِيعُ الدُّعَاءِ – آل عمران 38',
  'رَبِّ لَا تَذَرْنِي فَرْدًا وَأَنتَ خَيْرُ الْوَارِثِينَ – الأنبياء 89',
  'رَبِّ إِنِّي لَمَا أَنزَلْتَ إِلَيَّ مِنْ خَيْرٍ فَقِيرٌ – القصص 24',
  'رَبِّ مَسَّنِي الضَّرُّ وَأَنتَ أَرْحَمُ الرَّاحِمِينَ – الأنبياء 83',
  'رَبِّ اغْفِرْ وَارْحَمْ وَأَنتَ خَيْرُ الرَّاحِمِينَ – المؤمنون 118',
  'رَبِّ اغْفِرْ لِي – الأعراف 151',
  'رَبِّ اغْفِرْ لِي وَلِوَالِدَيَّ – إبراهيم 41',
  'رَبِّ اغْفِرْ لِي وَلِأَخِي وَأَدْخِلْنَا فِي رَحْمَتِكَ وَأَنتَ أَرْحَمُ الرَّاحِمِينَ – الأعراف 151',
  'رَبِّ أَنزِلْنِي مَنزِلًا مُّبَارَكًا وَأَنتَ خَيْرُ الْمُنزِلِينَ – المؤمنون 29',
  'رَبِّ أَعُوذُ بِكَ مِنْ هَمَزَاتِ الشَّيَاطِينِ – المؤمنون 97',
  'وَأَعُوذُ بِكَ رَبِّ أَن يَحْضُرُونِ – المؤمنون 98',
  'رَبِّ نَجِّنِي مِنَ الْقَوْمِ الظَّالِمِينَ – القصص 21',
  'رَبِّ نَجِّنِي وَأَهْلِي مِمَّا يَعْمَلُونَ – الشعراء 169',
  'رَبِّ انصُرْنِي بِمَا كَذَّبُونِ – المؤمنون 26',
  'رَبَّنَا تَقَبَّلْ مِنَّا إِنَّكَ أَنتَ السَّمِيعُ العَلِيمُ – البقرة 127',
  'وَتُبْ عَلَيْنَا إِنَّكَ أَنتَ التَّوَّابُ الرَّحِيمُ – البقرة 128',
  'رَبَّنَا آتِنَا فِي الدُّنْيَا حَسَنَةً وَفِي الْآخِرَةِ حَسَنَةً وَقِنَا عَذَابَ النَّارِ – البقرة 201',
  'رَبَّنَا لَا تُزِغْ قُلُوبَنَا بَعْدَ إِذْ هَدَيْتَنَا وَهَبْ لَنَا مِن لَّدُنكَ رَحْمَةً إِنَّكَ أَنتَ الْوَهَّابُ – آل عمران 8',
  'رَبَّنَا اغْفِرْ لَنَا ذُنُوبَنَا وَإِسْرَافَنَا فِي أَمْرِنَا وَثَبِّتْ أَقْدَامَنَا وَانصُرْنَا عَلَى الْقَوْمِ الْكَافِرِينَ – آل عمران 147',
  'رَبَّنَا اغْفِرْ لَنَا ذُنُوبَنَا وَكَفِّرْ عَنَّا سَيِّئَاتِنَا وَتَوَفَّنَا مَعَ الْأَبْرَارِ – آل عمران 193',
  'رَبَّنَا لَا تُؤَاخِذْنَا إِن نَّسِينَا أَوْ أَخْطَأْنَا – البقرة 286',
  'رَبَّنَا وَلَا تَحْمِلْ عَلَيْنَا إِصْرًا كَمَا حَمَلْتَهُ عَلَى الَّذِينَ مِن قَبْلِنَا – البقرة 286',
  'رَبَّنَا وَلَا تُحَمِّلْنَا مَا لَا طَاقَةَ لَنَا بِهِ – البقرة 286',
  'وَاعْفُ عَنَّا وَاغْفِرْ لَنَا وَارْحَمْنَا أَنتَ مَوْلَانَا فَانصُرْنَا عَلَى الْقَوْمِ الْكَافِرِينَ – البقرة 286',
  'رَبَّنَا أَفْرِغْ عَلَيْنَا صَبْرًا وَثَبِّتْ أَقْدَامَنَا وَانصُرْنَا عَلَى الْقَوْمِ الْكَافِرِينَ – البقرة 250',
  'رَبَّنَا افْتَحْ بَيْنَنَا وَبَيْنَ قَوْمِنَا بِالْحَقِّ وَأَنتَ خَيْرُ الْفَاتِحِينَ – الأعراف 89',
  'رَبَّنَا أَفْرِغْ عَلَيْنَا صَبْرًا وَتَوَفَّنَا مُسْلِمِينَ – الأعراف 126',
  'رَبَّنَا ظَلَمْنَا أَنفُسَنَا وَإِن لَّمْ تَغْفِرْ لَنَا وَتَرْحَمْنَا لَنَكُونَنَّ مِنَ الْخَاسِرِينَ – الأعراف 23',
  'لَا إِلَهَ إِلَّا أَنتَ سُبْحَانَكَ إِنِّي كُنتُ مِنَ الظَّالِمِينَ – الأنبياء 87',
  'رَبِّ أَوْزِعْنِي أَنْ أَشْكُرَ نِعْمَتَكَ الَّتِي أَنْعَمْتَ عَلَيَّ وَعَلَى وَالِدَيَّ وَأَنْ أَعْمَلَ صَالِحًا تَرْضَاهُ وَأَدْخِلْنِي بِرَحْمَتِكَ فِي عِبَادِكَ الصَّالِحِينَ – النمل 19',
  'رَبِّ أَوْزِعْنِي أَنْ أَشْكُرَ نِعْمَتَكَ الَّتِي أَنْعَمْتَ عَلَيَّ وَعَلَى وَالِدَيَّ وَأَنْ أَعْمَلَ صَالِحًا تَرْضَاهُ وَأُصْلِحْ لِي فِي ذُرِّيَّتِي إِنِّي تُبْتُ إِلَيْكَ وَإِنِّي مِنَ الْمُسْلِمِينَ – الأحقاف 15',
  'رَبِّ اجْعَلْنِي مُقِيمَ الصَّلَاةِ وَمِن ذُرِّيَّتِي رَبَّنَا وَتَقَبَّلْ دُعَاءِ – إبراهيم 40',
  'رَبِّ اغْفِرْ لِي وَلِوَالِدَيَّ وَلِلْمُؤْمِنِينَ يَوْمَ يَقُومُ الْحِسَابُ – إبراهيم 41',
  'رَبِّ اجْعَلْ هَذَا الْبَلَدَ آمِنًا وَاجْنُبْنِي وَبَنِيَّ أَن نَّعْبُدَ الْأَصْنَامَ – إبراهيم 35',
  'رَبَّنَا عَلَيْكَ تَوَكَّلْنَا وَإِلَيْكَ أَنَبْنَا وَإِلَيْكَ الْمَصِيرُ – الممتحنة 4',
  'رَبَّنَا لَا تَجْعَلْنَا فِتْنَةً لِّلَّذِينَ كَفَرُوا وَاغْفِرْ لَنَا رَبَّنَا إِنَّكَ أَنتَ الْعَزِيزُ الْحَكِيمُ – الممتحنة 5',
];

class _VersePopup {
  final int id;
  final String text;
  final Offset position;
  bool visible;

  _VersePopup({
    required this.id,
    required this.text,
    required this.position,
    this.visible = true,
  });
}

class _DotInfo {
  double x, y;
  final double radius;
  double vx, vy;
  double maxX, maxY;

  _DotInfo({
    required this.x,
    required this.y,
    required this.radius,
    required this.vx,
    required this.vy,
    required this.maxX,
    required this.maxY,
  });

  void update(math.Random rng) {
    vx += (rng.nextDouble() - 0.5) * 0.002;
    vy += (rng.nextDouble() - 0.5) * 0.002;
    vx = vx.clamp(-0.06, 0.06);
    vy = vy.clamp(-0.05, 0.05);
    x += vx;
    y += vy;
    if (x < 0 || x > maxX) { vx = -vx * 0.5; x = x.clamp(0.0, maxX); }
    if (y < 0 || y > maxY) { vy = -vy * 0.5; y = y.clamp(0.0, maxY); }
    if (x < 80 && y < 60) {
      vx = (rng.nextDouble() * 0.04).abs();
      vy = (rng.nextDouble() * 0.04).abs();
      x = 80;
      y = 60;
    }
  }
}

class IslamicHeader extends StatefulWidget implements PreferredSizeWidget {
  final String title;
  final String? subtitle;
  final double height;
  final Widget? leading;
  final List<Widget>? actions;

  const IslamicHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.height = 200,
    this.leading,
    this.actions,
  });

  @override
  Size get preferredSize => const Size.fromHeight(200);

  @override
  State<IslamicHeader> createState() => _IslamicHeaderState();
}

class _IslamicHeaderState extends State<IslamicHeader>
    with SingleTickerProviderStateMixin {
  late Ticker _ticker;
  final List<_VersePopup> _popups = [];
  int _nextId = 0;
  Size _headerSize = Size.zero;

  static const int _dotCount = 35;
  static const double _hitRadius = 30;
  static const Duration _tickInterval = Duration(milliseconds: 32);
  static const double _kMaxHeight = 200.0;
  static const double _kMinHeight = 64.0;
  final ValueNotifier<int> _paintTrigger = ValueNotifier<int>(0);
  Duration _lastTickElapsed = Duration.zero;
  final math.Random _rng = math.Random(42);
  List<_DotInfo>? _dots;

  /// Set while the header is actively resizing, i.e. while the user is
  /// scrolling. Cleared [_kSettleDelay] after the last size change.
  bool _isCollapsing = false;
  Timer? _settleTimer;

  static const Duration _kSettleDelay = Duration(milliseconds: 180);

  /// True while the dot drift should be running: the header has room for it
  /// and is not currently being resized.
  bool get _shouldDrift {
    return !_isCollapsing && _collapseProgress < 1.0;
  }

  // Smooth content transitions based on height
  double get _collapseProgress {
    return ((_kMaxHeight - widget.height) / (_kMaxHeight - _kMinHeight))
        .clamp(0.0, 1.0);
  }

  void _initDots(Size size) {
    _dots = List.generate(_dotCount, (_) {
      double x, y;
      do {
        x = _rng.nextDouble() * size.width;
        y = _rng.nextDouble() * size.height;
      } while (x < 80 && y < 60);
      return _DotInfo(
        x: x,
        y: y,
        radius: _rng.nextDouble() * 2.5 + 0.8,
        vx: (_rng.nextDouble() - 0.5) * 0.08,
        vy: (_rng.nextDouble() - 0.5) * 0.06,
        maxX: size.width,
        maxY: size.height,
      );
    });
  }

  @override
  void initState() {
    super.initState();
    _ticker = createTicker(_onTick);
    _syncTicker();
  }

  /// The dot drift is decorative and it used to run unconditionally for the
  /// whole life of the widget -- a 31Hz repaint of the header whether or not
  /// anything on screen had changed, which competes with the page's own scroll
  /// for frame budget. It is pointless once the header is fully compacted
  /// (only [_kMinHeight] of it is left, and the dots sit behind the app bar
  /// content there), so the ticker is stopped for that whole range.
  ///
  /// It is also stopped *while the header is resizing*. AppScaffold drives the
  /// height from the scroll offset in 2px steps, so during a drag the header
  /// rebuilds and re-rasters on every step anyway; running a 31Hz repaint on top
  /// of that is what turned a fast fling into visible stutter. The dots are
  /// decoration behind a moving app bar, so freezing them for the duration of a
  /// scroll and resuming [_kSettleDelay] after it ends is not visible, and it
  /// hands the whole frame budget to the page that is actually moving.
  void _syncTicker() {
    if (_shouldDrift) {
      if (!_ticker.isActive) _ticker.start();
    } else {
      _ticker.stop();
    }
  }

  /// Arms (or re-arms) the settle timer, so the drift resumes shortly after the
  /// header stops moving rather than immediately on the first size change.
  void _markCollapsing() {
    _isCollapsing = true;
    _settleTimer?.cancel();
    _settleTimer = Timer(_kSettleDelay, () {
      _isCollapsing = false;
      _syncTicker();
    });
    _syncTicker();
  }

  void _onTick(Duration elapsed) {
    final dots = _dots;
    if (dots == null) return;
    if (elapsed - _lastTickElapsed < _tickInterval) return;
    _lastTickElapsed = elapsed;
    for (final dot in dots) {
      dot.update(_rng);
    }
    _paintTrigger.value++;
  }

  @override
  void didUpdateWidget(IslamicHeader oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.height != widget.height) {
      _markCollapsing();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_dots == null) {
      final size = MediaQuery.sizeOf(context);
      _initDots(Size(size.width, widget.height));
    }
  }

  @override
  void dispose() {
    _settleTimer?.cancel();
    _ticker.dispose();
    _paintTrigger.dispose();
    super.dispose();
  }

  Offset _getDotPosition(_DotInfo dot, Size size) {
    return Offset(dot.x, dot.y);
  }

  void _onTapDown(TapDownDetails details, Size size) {
    final tapPos = details.localPosition;
    _DotInfo? closest;
    double closestDist = _hitRadius;

    for (final dot in _dots!) {
      final dist = (tapPos - _getDotPosition(dot, size)).distance;
      final effectiveRadius = (dot.x < 80 && dot.y < 60) ? 0.0 : _hitRadius;
      if (dist < effectiveRadius) {
        closestDist = dist;
        closest = dot;
      }
    }

    if (closest == null) return;

    final rng = math.Random();
    final popup = _VersePopup(
      id: _nextId++,
      text: _duas[rng.nextInt(_duas.length)],
      position: tapPos,
    );

    setState(() => _popups.add(popup));

    Future.delayed(const Duration(seconds: 4), () {
      if (!mounted) return;
      setState(() => popup.visible = false);
      Future.delayed(const Duration(milliseconds: 400), () {
        if (!mounted) return;
        setState(() => _popups.removeWhere((p) => p.id == popup.id));
      });
    });
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final isDark = cs.brightness == Brightness.dark;
    final height = widget.height;
    final cp = _collapseProgress;
    final titleFontSize = 24.0 - cp * 6.0;
    final subtitleOpacity = 1.0 - cp * 0.85;
    final dividerWidth = 50.0 - cp * 20.0;
    final contentTopPadding = (widget.leading != null || widget.actions != null)
        ? 52.0 - cp * 40.0
        : 24.0 - cp * 14.0;
    final contentBottomPadding = 20.0 - cp * 15.0;
    final spacingBeforeDivider = 12.0 - cp * 8.0;

    return LayoutBuilder(
      builder: (context, constraints) {
        final size = Size(constraints.maxWidth, height);
        _headerSize = size;
        for (final dot in _dots!) {
          dot.maxX = size.width;
          dot.maxY = size.height;
        }

        return ClipRect(
          clipBehavior: Clip.hardEdge,
          child: SizedBox(
            height: height,
            width: double.infinity,
            child: Container(
              height: 200,
              width: double.infinity,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: isDark
                      ? [cs.surface, cs.primary.withValues(alpha: 0.3), cs.primary]
                      : [cs.primary, const Color(0xFF6B5D4F), const Color(0xFF4A3F35)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                boxShadow: [
                  BoxShadow(
                    color: cs.shadow.withValues(alpha: 0.15),
                    // 5, not 12: the header is re-rastered on every step of the
                    // collapse because its height changes, and a wide Gaussian
                    // blur over a full-width 200px box is the single most
                    // expensive thing in that repaint. 5 is visually the same
                    // soft edge for a shadow this faint.
                    blurRadius: 5,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
          child: GestureDetector(
            behavior: HitTestBehavior.translucent,
            onTapDown: (d) => _onTapDown(d, size),
            child: Stack(
              clipBehavior: Clip.hardEdge,
              children: [
                Positioned.fill(
                  child: RepaintBoundary(
                    child: CustomPaint(
                      painter: _DotsPainter(
                        dots: _dots!,
                        repaint: _paintTrigger,
                      ),
                    ),
                  ),
                ),
                if (height > 100)
                  for (final popup in _popups)
                  Positioned(
                    left: (popup.position.dx - 70).clamp(0.0, math.max(0.0, size.width - 160)),
                    top: (popup.position.dy < size.height * 0.4
                            ? popup.position.dy + 10
                            : popup.position.dy - 55)
                        .clamp(0.0, math.max(0.0, size.height - 80)),
                    width: 160,
                    child: AnimatedSlide(
                      offset: popup.visible ? Offset.zero : const Offset(0, -0.4),
                      duration: const Duration(milliseconds: 500),
                      curve: Curves.easeOutCubic,
                      child: AnimatedOpacity(
                        opacity: popup.visible ? 1.0 : 0.0,
                        duration: const Duration(milliseconds: 500),
                        curve: Curves.easeOutCubic,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 6),
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              colors: [
                                Colors.white.withValues(alpha: 0.18),
                                Colors.white.withValues(alpha: 0.10),
                              ],
                            ),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                                color: Colors.white.withValues(alpha: 0.25)),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.2),
                                blurRadius: 6,
                                offset: const Offset(0, 2),
                              ),
                            ],
                          ),
                          child: Text(
                            popup.text,
                            textAlign: TextAlign.center,
                            textDirection: TextDirection.rtl,
                            style: const TextStyle(
                              fontFamily: 'Amiri',
                              fontSize: 11,
                              color: Colors.white,
                              height: 1.6,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                Positioned(
                  top: math.min(MediaQuery.of(context).padding.top + 4, widget.height - 48),
                  left: 0,
                  right: 0,
                  child: Directionality(
                    textDirection: TextDirection.ltr,
                    child: IconTheme(
                      data: const IconThemeData(color: Colors.white),
                      child: Row(
                        children: [
                          if (widget.leading != null) widget.leading!,
                          const Spacer(),
                          if (widget.actions != null) ...[
                            ...widget.actions!,
                            const SizedBox(width: 8),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
                Positioned.fill(
                  child: Padding(
                    padding: EdgeInsets.only(
                      left: 24,
                      right: 24,
                      top: contentTopPadding,
                      bottom: contentBottomPadding,
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          widget.title,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: titleFontSize,
                            fontWeight: FontWeight.bold,
                            color: Colors.white,
                            letterSpacing: 0.5,
                          ),
                        ),
                        if (widget.subtitle != null &&
                            widget.subtitle!.isNotEmpty &&
                            subtitleOpacity > 0.05) ...[
                          const SizedBox(height: 6),
                          Text(
                            widget.subtitle!,
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 14 - cp * 2,
                              color: Colors.white.withValues(alpha: (0.85 * subtitleOpacity).clamp(0.0, 1.0)),
                              letterSpacing: 0.3,
                            ),
                          ),
                        ],
                        SizedBox(height: spacingBeforeDivider),
                        Container(
                          width: dividerWidth,
                          height: 2.5,
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: (0.4 * (1.0 - cp * 0.7)).clamp(0.0, 1.0)),
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
      },
    );
  }
}

class _DotsPainter extends CustomPainter {
  final List<_DotInfo> dots;

  _DotsPainter({required this.dots, required Listenable repaint})
      : super(repaint: repaint);
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..style = PaintingStyle.fill;

    for (final dot in dots) {
      final speed = math.sqrt(dot.vx * dot.vx + dot.vy * dot.vy);
      final opacity = speed / 2.0;

      paint.color = Colors.white.withValues(alpha: 0.30 + opacity * 0.45);
      canvas.drawCircle(Offset(dot.x, dot.y), dot.radius * 1.4, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _DotsPainter old) => false;
}
