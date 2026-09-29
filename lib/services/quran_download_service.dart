import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:ta3dia/services/quran_cache.dart';

class QuranDownloadService {
  static const _baseUrl =
      'https://raw.githubusercontent.com/quranpedia/quran-svg/main/mushafs/qalon/kfqc/svg';
  static const totalPages = 604;
  static const _concurrency = 6;

  final Set<int> _downloading = {};
  final Set<int> _completed = {};
  Directory? _cacheDir;
  final QuranCache _webCache = QuranCache();
  int _downloadedCount = 0;
  bool _stopRequested = false;

  int get downloadedCount => _downloadedCount;
  int get totalToDownload => totalPages;
  bool get isComplete => _completed.length >= totalPages;
  double get progress => totalPages > 0 ? _completed.length / totalPages : 0;
  bool get isDownloading => !_stopRequested && _downloading.isNotEmpty;

  static final instance = QuranDownloadService._();
  QuranDownloadService._();

  Future<void> init() async {
    if (kIsWeb) {
      await _webCache.init();
      _completed.addAll(await _webCache.getCompletedPages());
      _downloadedCount = _completed.length;
      debugPrint('QuranDownloadService: init done ($_downloadedCount/$totalPages in IndexedDB)');
      return;
    }
    try {
      final appDir = await getApplicationDocumentsDirectory();
      _cacheDir = Directory('${appDir.path}/quran_svg');
      if (!await _cacheDir!.exists()) {
        await _cacheDir!.create(recursive: true);
      }
      final files = <File>[];
      for (final entity in _cacheDir!.listSync()) {
        if (entity is! File) continue;
        final match = RegExp(r'^(\d+)\.svg$')
            .firstMatch(entity.uri.pathSegments.last);
        if (match == null) continue;
        _completed.add(int.parse(match.group(1)!));
        files.add(entity);
      }
      _downloadedCount = _completed.length;
      debugPrint('QuranDownloadService: init done ($_downloadedCount/$totalPages on disk)');
      unawaited(_compressUncached(files));
    } catch (e) {
      debugPrint('QuranDownloadService: init disk cache failed: $e');
    }
  }

  Future<void> _compressUncached(List<File> files) async {
    for (final file in files) {
      try {
        if (await _isGzipped(file)) continue;
        await file.writeAsBytes(await compute(_gzipBytes, await file.readAsBytes()));
      } catch (_) {}
    }
  }

  static Future<bool> _isGzipped(File file) async {
    final handle = await file.open();
    try {
      final header = await handle.read(2);
      return header.length == 2 && header[0] == 0x1f && header[1] == 0x8b;
    } finally {
      await handle.close();
    }
  }

  Future<String?> getLocalSvg(int page) async {
    if (kIsWeb) {
      return _webCache.getPage(page);
    }
    if (_cacheDir == null) return null;
    final file = File('${_cacheDir!.path}/${page.toString().padLeft(3, '0')}.svg');
    if (await file.exists()) {
      try {
        final bytes = await file.readAsBytes();
        if (bytes.length >= 2 && bytes[0] == 0x1f && bytes[1] == 0x8b) {
          return utf8.decode(gzip.decode(bytes));
        }
        return utf8.decode(bytes);
      } catch (e) {
        debugPrint('QuranDownloadService: failed to read page $page: $e');
      }
    }
    return null;
  }

  Future<void> savePageContent(int page, String svgContent) async {
    if (page < 1 || page > totalPages) return;
    if (_completed.contains(page)) return;
    _completed.add(page);
    _downloadedCount = _completed.length;
    if (kIsWeb) {
      await _webCache.savePage(page, svgContent);
      await _webCache.saveCompletedPages(_completed);
    } else if (_cacheDir != null) {
      try {
        final file = File('${_cacheDir!.path}/${page.toString().padLeft(3, '0')}.svg');
        await file.writeAsBytes(await compute(_gzipString, svgContent));
      } catch (e) {
        debugPrint('QuranDownloadService: failed to write page $page to disk: $e');
      }
    }
  }

  Future<void> downloadPage(int page) async {
    if (page < 1 || page > totalPages) return;
    if (_completed.contains(page) || _downloading.contains(page)) return;

    _downloading.add(page);
    try {
      final url = '$_baseUrl/${page.toString().padLeft(3, '0')}.svg';
      final response = await http.get(Uri.parse(url));
      if (response.statusCode == 200) {
        _completed.add(page);
        _downloadedCount = _completed.length;

        if (kIsWeb) {
          await _webCache.savePage(page, response.body);
          await _webCache.saveCompletedPages(_completed);
        } else if (_cacheDir != null) {
          try {
            final file = File('${_cacheDir!.path}/${page.toString().padLeft(3, '0')}.svg');
            await file.writeAsBytes(await compute(_gzipString, response.body));
          } catch (e) {
            debugPrint('QuranDownloadService: failed to write page $page to disk: $e');
          }
        }

        debugPrint('QuranDownloadService: page $page saved (${_completed.length}/$totalPages)');
      }
    } catch (e) {
      debugPrint('QuranDownloadService: failed to download page $page: $e');
    } finally {
      _downloading.remove(page);
    }
  }

  Future<void> startBackgroundDownload() async {
    _stopRequested = false;
    final pagesToDownload = <int>[];
    for (var p = 1; p <= totalPages; p++) {
      if (!_completed.contains(p)) {
        pagesToDownload.add(p);
      }
    }

    if (pagesToDownload.isEmpty) {
      debugPrint('QuranDownloadService: all pages already cached');
      return;
    }

    debugPrint('QuranDownloadService: downloading ${pagesToDownload.length} pages in background');

    for (var i = 0; i < pagesToDownload.length; i += _concurrency) {
      if (_stopRequested) {
        debugPrint('QuranDownloadService: download stopped by user');
        return;
      }
      final batch = pagesToDownload.sublist(
        i,
        (i + _concurrency).clamp(0, pagesToDownload.length),
      );
      await Future.wait(batch.map(downloadPage));
    }

    debugPrint('QuranDownloadService: background download complete! ${_completed.length}/$totalPages');
  }

  void stopDownload() {
    _stopRequested = true;
  }
}

List<int> _gzipString(String s) => gzip.encode(utf8.encode(s));

List<int> _gzipBytes(List<int> b) => gzip.encode(b);
