import 'dart:io';
import 'package:flutter/material.dart';
import '../services/product_image_cache.dart';
import '../utils/theme.dart';

/// Renders a product's image_url as a rounded thumbnail. Falls back to a
/// placeholder icon when the URL is null/empty or fails to load — product
/// images are optional and most products may not have one.
///
/// Images are persisted to a local disk cache (ProductImageCache) the
/// first time they're downloaded, so subsequent renders — and fully
/// offline sessions — load straight from disk with no network needed.
class ProductThumbnail extends StatefulWidget {
  final String? imageUrl;
  final double size;

  const ProductThumbnail({super.key, this.imageUrl, this.size = 40});

  @override
  State<ProductThumbnail> createState() => _ProductThumbnailState();
}

class _ProductThumbnailState extends State<ProductThumbnail> {
  /// Local cached file once resolved; null while checking or when the
  /// image isn't on disk yet.
  File? _file;

  /// Whether the disk-cache lookup has completed — until then we show the
  /// loading placeholder instead of flashing a network fetch that the
  /// cache hit will replace a frame later.
  bool _resolved = false;

  @override
  void initState() {
    super.initState();
    _resolve();
  }

  @override
  void didUpdateWidget(ProductThumbnail oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.imageUrl != widget.imageUrl) {
      setState(() {
        _file = null;
        _resolved = false;
      });
      _resolve();
    }
  }

  Future<void> _resolve() async {
    final url = widget.imageUrl;
    if (url == null || url.isEmpty) {
      setState(() => _resolved = true);
      return;
    }

    final cached = await ProductImageCache.cachedFile(url);
    if (cached != null) {
      if (mounted) {
        setState(() {
          _file = cached;
          _resolved = true;
        });
      }
      return;
    }

    // Not on disk — display via network now and persist in the
    // background; the file swap keeps later renders (and offline
    // sessions) network-free.
    if (mounted) setState(() => _resolved = true);
    ProductImageCache.download(url).then((f) {
      if (f != null && mounted) setState(() => _file = f);
    });
  }

  @override
  Widget build(BuildContext context) {
    final url = widget.imageUrl;
    final file = _file;

    Widget child;
    if (file != null) {
      child = Image.file(
        file,
        width: widget.size,
        height: widget.size,
        fit: BoxFit.cover,
        cacheWidth: (widget.size * 2).round(),
        errorBuilder: (_, _, _) {
          // Corrupt/partial file — evict so the next display re-downloads.
          if (url != null) ProductImageCache.evict(url);
          return _placeholder();
        },
      );
    } else if (!_resolved) {
      child = _placeholder(loading: true);
    } else if (url != null && url.isNotEmpty) {
      child = Image.network(
        url,
        width: widget.size,
        height: widget.size,
        fit: BoxFit.cover,
        // Decode at ~2x display size — full 800px images don't need to
        // live in memory at native resolution for a thumbnail.
        cacheWidth: (widget.size * 2).round(),
        errorBuilder: (_, _, _) => _placeholder(),
        loadingBuilder: (context, child, progress) {
          if (progress == null) return child;
          return _placeholder(loading: true);
        },
      );
    } else {
      child = _placeholder();
    }

    return ClipRRect(
      borderRadius: BorderRadius.circular(6),
      child: Container(
        width: widget.size,
        height: widget.size,
        color: AppTheme.borderLight,
        child: child,
      ),
    );
  }

  Widget _placeholder({bool loading = false}) {
    return Center(
      child: loading
          ? SizedBox(
              width: widget.size * 0.4,
              height: widget.size * 0.4,
              child: const CircularProgressIndicator(strokeWidth: 2),
            )
          : Icon(
              Icons.inventory_2_outlined,
              size: widget.size * 0.55,
              color: AppTheme.textMuted,
            ),
    );
  }
}
