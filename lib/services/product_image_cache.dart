import 'dart:convert';
import 'dart:io';
import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// Persistent on-disk cache for product images.
///
/// Files are stored at `<app-documents>/product_images/<md5(url)>.<ext>`
/// so the local path is fully determined by the remote URL — no DB column
/// needed. Once an image has been downloaded once it loads from disk
/// forever after, which keeps search results and cart lines working with
/// no internet connection.
class ProductImageCache {
  static Directory? _dir;

  /// Memoized file-existence results so ListView rebuilds don't stat the
  /// disk on every frame.
  static final Map<String, File?> _memo = {};

  /// URLs with a download currently running — dedupes repeated calls from
  /// rebuilding widgets.
  static final Set<String> _inFlight = {};

  static Future<Directory> _imageDir() async {
    if (_dir != null) return _dir!;
    final docs = await getApplicationDocumentsDirectory();
    _dir = Directory(p.join(docs.path, 'product_images'));
    if (!await _dir!.exists()) {
      await _dir!.create(recursive: true);
    }
    return _dir!;
  }

  static String _fileNameFor(String url) {
    final ext = p.extension(url.split('?').first).toLowerCase();
    // Keep a sane extension for Image.file's decoder sniffing; default jpg
    // matches the backend's ~800px JPEGs.
    final safeExt = (ext.isNotEmpty && ext.length <= 5) ? ext : '.jpg';
    return '${md5.convert(utf8.encode(url))}$safeExt';
  }

  static Future<File> _fileFor(String url) async {
    final dir = await _imageDir();
    return File(p.join(dir.path, _fileNameFor(url)));
  }

  /// The locally-cached file for [url], or null if it hasn't been
  /// downloaded yet. Safe to call during build — result is memoized.
  static Future<File?> cachedFile(String url) async {
    if (url.isEmpty) return null;
    if (_memo.containsKey(url)) return _memo[url];
    try {
      final f = await _fileFor(url);
      _memo[url] = await f.exists() ? f : null;
    } catch (_) {
      _memo[url] = null;
    }
    return _memo[url];
  }

  /// Downloads [url] into the local cache if not already present.
  /// Fire-and-forget safe: concurrent calls for the same URL collapse to
  /// one request and network failures are swallowed — an offline device
  /// simply retries on the next display.
  static Future<File?> download(String url) async {
    if (url.isEmpty) return null;
    final existing = await cachedFile(url);
    if (existing != null) return existing;
    if (_inFlight.contains(url)) return null;
    _inFlight.add(url);
    try {
      final resp = await http
          .get(Uri.parse(url))
          .timeout(const Duration(seconds: 15));
      if (resp.statusCode == 200 && resp.bodyBytes.isNotEmpty) {
        final f = await _fileFor(url);
        await f.writeAsBytes(resp.bodyBytes, flush: true);
        _memo[url] = f;
        return f;
      }
    } catch (_) {
      // Offline or server error — stays uncached, retried on next display.
    } finally {
      _inFlight.remove(url);
    }
    return null;
  }

  /// Bulk-download every URL in [urls] that isn't already on disk —
  /// called after product sync so the whole catalog renders offline, not
  /// just images that happened to be displayed while online.
  ///
  /// Chunks requests (4 concurrent) to avoid hammering the network or
  /// starving the UI; already-cached files are skipped so an interrupted
  /// run resumes where it left off on the next sync. Failures are
  /// swallowed per-file via [download].
  static Future<void> prefetchAll(Iterable<String> urls) async {
    final pending = <String>[];
    for (final url in urls.toSet()) {
      if (url.isNotEmpty && await cachedFile(url) == null) {
        pending.add(url);
      }
    }
    if (pending.isEmpty) return;

    const batchSize = 4;
    for (var i = 0; i < pending.length; i += batchSize) {
      final end =
          (i + batchSize > pending.length) ? pending.length : i + batchSize;
      await Future.wait(pending.sublist(i, end).map(download));
    }
  }

  /// Drop a cached file (e.g. corrupt/unreadable) so the next display
  /// re-downloads it.
  static Future<void> evict(String url) async {
    _memo.remove(url);
    try {
      final f = await _fileFor(url);
      if (await f.exists()) await f.delete();
    } catch (_) {}
  }

  /// Deletes cached files that no longer map to a current product image
  /// URL — called after a FULL catalog sync (incremental syncs don't see
  /// the whole catalog so they can't judge what's stale).
  static Future<void> prune(Set<String> validUrls) async {
    try {
      final dir = await _imageDir();
      final keep = validUrls.map(_fileNameFor).toSet();
      await for (final entity in dir.list()) {
        if (entity is File && !keep.contains(p.basename(entity.path))) {
          try {
            await entity.delete();
          } catch (_) {}
        }
      }
      _memo.removeWhere((url, file) => !validUrls.contains(url));
    } catch (_) {}
  }
}
