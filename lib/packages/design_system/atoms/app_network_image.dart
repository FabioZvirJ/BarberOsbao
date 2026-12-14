import 'dart:collection';
import 'dart:convert';
import 'dart:typed_data';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

/// Resolve URLs de imagem do app (http/https ou data:image base64) com cache.
///
/// - http(s): [CachedNetworkImageProvider], com cache em disco no mobile/desktop
///   e cache HTTP do navegador na web.
/// - data:image: os bytes decodificados são guardados num LRU. Antes o base64
///   era decodificado a cada rebuild e cada MemoryImage novo furava o cache.
/// - [cacheWidth]: decodifica no tamanho exibido. Uma miniatura de 40 px não
///   ocupa memória de uma foto de 3000 px.
class AppImageResolver {
  AppImageResolver._();

  static const int _maxDataUris = 64;
  static final LinkedHashMap<int, Uint8List> _dataUriCache = LinkedHashMap();

  static Uint8List? _decodeDataUri(String uri) {
    final key = uri.hashCode;
    final cached = _dataUriCache.remove(key);
    if (cached != null) {
      _dataUriCache[key] = cached; // move para o fim (mais recente)
      return cached;
    }
    final comma = uri.indexOf(',');
    if (comma == -1) return null;
    try {
      final bytes = base64Decode(uri.substring(comma + 1));
      _dataUriCache[key] = bytes;
      if (_dataUriCache.length > _maxDataUris) {
        _dataUriCache.remove(_dataUriCache.keys.first);
      }
      return bytes;
    } catch (_) {
      return null;
    }
  }

  static ImageProvider? provider(String? url, {int? cacheWidth}) {
    final trimmed = url?.trim() ?? '';
    if (trimmed.isEmpty) return null;

    ImageProvider? base;
    if (trimmed.startsWith('data:image')) {
      final bytes = _decodeDataUri(trimmed);
      if (bytes != null) base = MemoryImage(bytes);
    } else if (trimmed.startsWith('http://') || trimmed.startsWith('https://')) {
      base = CachedNetworkImageProvider(trimmed);
    }
    if (base == null) return null;
    return cacheWidth != null && cacheWidth > 0
        ? ResizeImage(base, width: cacheWidth, allowUpscaling: false)
        : base;
  }

  /// Largura em pixels físicos para decodificar uma imagem exibida com [logicalWidth].
  static int? cacheWidthFor(BuildContext context, double? logicalWidth) {
    if (logicalWidth == null || !logicalWidth.isFinite) return null;
    final dpr = MediaQuery.maybeDevicePixelRatioOf(context) ?? 2.0;
    return (logicalWidth * dpr).ceil();
  }
}

class AppNetworkImage extends StatelessWidget {
  final String url;
  final double? width;
  final double? height;
  final BoxFit fit;
  final Widget Function(BuildContext context)? errorBuilder;
  final bool showLoading;

  const AppNetworkImage({
    super.key,
    required this.url,
    this.width,
    this.height,
    this.fit = BoxFit.cover,
    this.errorBuilder,
    this.showLoading = false,
  });

  @override
  Widget build(BuildContext context) {
    final provider = AppImageResolver.provider(
      url,
      cacheWidth: AppImageResolver.cacheWidthFor(context, width),
    );
    final fallback = errorBuilder?.call(context) ?? SizedBox(width: width, height: height);
    if (provider == null) return fallback;

    return Image(
      image: provider,
      width: width,
      height: height,
      fit: fit,
      gaplessPlayback: true,
      errorBuilder: (context, error, stackTrace) => fallback,
      loadingBuilder: showLoading
          ? (context, child, progress) {
              if (progress == null) return child;
              return const Center(
                child: SizedBox(
                  width: 24,
                  height: 24,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              );
            }
          : null,
    );
  }
}
