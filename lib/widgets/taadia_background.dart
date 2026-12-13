import 'package:flutter/material.dart';
import 'package:ta3dia/services/pexels_background_service.dart';

class TaadiaBackground extends StatelessWidget {
  final Widget child;
  final bool showWatermark;

  const TaadiaBackground({
    super.key,
    required this.child,
    this.showWatermark = true,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final isDark = cs.brightness == Brightness.dark;

    return ValueListenableBuilder<String?>(
      valueListenable: PexelsBackgroundService.instance.imageUrlNotifier,
      builder: (context, pexelsUrl, _) {
        if (pexelsUrl != null) {
          // Same ResizeImage key the service precaches with, so this hits the
          // image cache instead of re-decoding a full-screen bitmap on every
          // route push.
          final provider = ResizeImage(
            NetworkImage(pexelsUrl),
            width: PexelsBackgroundService.decodeWidth,
          );
          // The boundary wraps the backdrop only, and the child sits beside it
          // as a sibling instead of inside it. With the scrolling content in
          // the same boundary, every scroll frame had to re-raster the
          // full-screen BoxFit.cover photo and the alpha overlay together with
          // the content; as a separate cached layer the backdrop is rastered
          // once and the scroll only moves the content layer.
          return Stack(
            fit: StackFit.expand,
            children: [
              RepaintBoundary(
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    Image(
                      image: provider,
                      fit: BoxFit.cover,
                      filterQuality: FilterQuality.low,
                      gaplessPlayback: true,
                      errorBuilder: (_, __, ___) => Container(color: cs.surface),
                    ),
                    ColoredBox(
                      color: isDark
                          ? const Color(0xFF3E3A36).withValues(alpha: 0.75)
                          : const Color(0xFFF5F0EB).withValues(alpha: 0.80),
                    ),
                  ],
                ),
              ),
              child,
            ],
          );
        }

        return ColoredBox(
          color: isDark ? const Color(0xFF3E3A36) : const Color(0xFFF5F0EB),
          child: child,
        );
      },
    );
  }
}

class TaadiaHeader extends StatelessWidget {
  final String? title;
  final String? subtitle;

  const TaadiaHeader({
    super.key,
    this.title,
    this.subtitle,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (title != null) ...[
          Text(
            title!,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 34,
              fontWeight: FontWeight.bold,
              color: cs.onSurface,
            ),
          ),
        ],
        if (subtitle != null) ...[
          const SizedBox(height: 6),
          Text(
            subtitle!,
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 14, color: cs.onSurfaceVariant),
          ),
        ],
      ],
    );
  }
}

class TaadiaFormCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry? padding;

  const TaadiaFormCard({super.key, required this.child, this.padding});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;

    return Container(
      padding: padding ?? const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: cs.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: cs.outlineVariant.withValues(alpha: 0.5)),
      ),
      child: child,
    );
  }
}
