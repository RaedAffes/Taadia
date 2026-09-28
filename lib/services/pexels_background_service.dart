import 'dart:convert';
import 'dart:math';
import 'package:flutter/widgets.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

class PexelsBackgroundService {
  static const _apiKey = 'TAX5AQ6Abeg8jke8sVjAqMJSQmn2qsmlDi8RTY43kYYvu019Aar9RpBr';
  static const _baseUrl = 'https://api.pexels.com/v1/search';
  static const _prefsKey = 'pexels_background_url';
  static const _maxImageWidth = 1440;

  /// Single fixed decode width shared by the precache and every widget that
  /// paints this image. The widget used to decode at the device width while
  /// the precache used the full download, so the two produced different
  /// image-cache keys and the full-screen decode was redone on every route
  /// push. The image is drawn behind an 80% opaque scrim, so a lower decode
  /// resolution is not visible.
  static const int decodeWidth = 1080;

  static final _queries = [
    'mosque interior',
    'grand mosque',
    'islamic architecture',
    'blue mosque',
    'mosque at sunset',
    'mosque dome minaret',
    'quran pages',
    'quran on stand',
    'open quran reading',
    'prayer mat mosque',
    'muslim praying silhouette',
    'ramadan lantern',
    'ramadan kareem lights',
    'crescent moon mosque',
    'eid mubarak celebration',
    'arabic calligraphy allah',
    'islamic geometric pattern',
    'arabesque ornament',
    'tasbih prayer beads',
    'kaaba mecca',
    'masjid al haram',
    'medina mosque',
    'masjid an nabawi',
    'hajj pilgrimage',
    'umrah tawaf',
    'mosque courtyard',
    'mihrab prayer hall',
    'stained glass mosque',
    'sunrise mosque',
    'sunset mosque',
    'desert mosque',
    'islamic arches',
    'ottoman mosque',
    'blue mosque istanbul',
    'sultan ahmed mosque',
    'suleymaniye mosque istanbul',
    'selimiye mosque edirne',
    'turkish mosque interior',
    'istanbul mosque sunset',
    'mosque bosphorus istanbul',
    'ottonan architecture turkey',
    'kocatepe mosque ankara',
    'mevlana mosque konya',
    'mosque minaret night',
    'bismillah calligraphy',
  ];

  static final instance = PexelsBackgroundService._();
  PexelsBackgroundService._();

  String? _cachedUrl;
  bool _loading = false;

  final ValueNotifier<String?> imageUrlNotifier = ValueNotifier<String?>(null);

  String? get imageUrl => _cachedUrl;

  Future<void> init() async {
    if (_loading) return;
    _loading = true;

    final prefs = await SharedPreferences.getInstance();
    final savedUrl = prefs.getString(_prefsKey);

    if (savedUrl != null) {
      _cachedUrl = savedUrl;
      imageUrlNotifier.value = _cachedUrl;
      _precacheImage(_cachedUrl!);
      debugPrint('PexelsBackgroundService: restored cached URL -> $_cachedUrl');
    }

    try {
      final rng = Random();
      final query = _queries[rng.nextInt(_queries.length)];
      final uri = Uri.parse('$_baseUrl?query=${Uri.encodeComponent(query)}&per_page=15&orientation=landscape');
      final response = await http.get(uri, headers: {'Authorization': _apiKey});
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        final photos = data['photos'] as List?;
        if (photos != null && photos.isNotEmpty) {
          final photo = photos[rng.nextInt(photos.length)];
          final src = photo['src'];
          final raw = src is Map
              ? (src['large2x'] ?? src['large']) as String?
              : null;
          final newUrl = raw == null
              ? null
              : (raw.contains('?') ? '$raw&w=$_maxImageWidth' : '$raw?w=$_maxImageWidth');
          if (newUrl == null) return;
          _cachedUrl = newUrl;
          imageUrlNotifier.value = _cachedUrl;
          await prefs.setString(_prefsKey, newUrl);
          _precacheImage(newUrl);
          debugPrint('PexelsBackgroundService: loaded image from "$query" -> $_cachedUrl');
        }
      } else {
        debugPrint('PexelsBackgroundService: API error ${response.statusCode}');
      }
    } catch (e) {
      debugPrint('PexelsBackgroundService: failed to load: $e');
    } finally {
      _loading = false;
    }
  }

  void _precacheImage(String url) {
    final context = _precacheContext;
    if (context == null || !context.mounted) return;
    try {
      precacheImage(
        ResizeImage(NetworkImage(url), width: decodeWidth),
        context,
      ).then((_) {
        debugPrint('PexelsBackgroundService: image precached successfully');
      }, onError: (Object e) {
        debugPrint('PexelsBackgroundService: precache error: $e');
      });
    } catch (e) {
      debugPrint('PexelsBackgroundService: precache failed: $e');
    }
  }

  BuildContext? _precacheContext;

  /// Supplied by the app shell so precaching can run off the root context.
  void attachContext(BuildContext context) {
    _precacheContext = context;
    final url = _cachedUrl;
    if (url != null) _precacheImage(url);
  }
}
