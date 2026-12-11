import 'dart:io';

import 'package:flutter/material.dart';

Widget buildPlatformImage(String source, {BoxFit fit = BoxFit.contain}) {
  final trimmed = source.trim();
  if (trimmed.isEmpty) {
    return const _BrokenImagePlaceholder();
  }

  final uri = Uri.tryParse(trimmed);
  final isRemote = uri != null &&
      (uri.scheme == 'http' ||
          uri.scheme == 'https' ||
          uri.scheme == 'data' ||
          uri.scheme == 'blob');

  if (isRemote) {
    return Image.network(
      trimmed,
      fit: fit,
      errorBuilder: (context, error, stackTrace) =>
          const _BrokenImagePlaceholder(),
    );
  }

  if (uri != null && uri.scheme == 'content') {
    return const _BrokenImagePlaceholder();
  }

  final file = File(trimmed);
  if (!file.existsSync() || file.lengthSync() <= 0) {
    return const _BrokenImagePlaceholder();
  }

  return Image.file(
    file,
    fit: fit,
    errorBuilder: (context, error, stackTrace) =>
        const _BrokenImagePlaceholder(),
  );
}

class _BrokenImagePlaceholder extends StatelessWidget {
  const _BrokenImagePlaceholder();

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Container(
      height: 120,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.4),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.broken_image_outlined,
              color: colorScheme.onSurfaceVariant),
          const SizedBox(height: 6),
          Text(
            'Image unavailable',
            style: TextStyle(color: colorScheme.onSurfaceVariant, fontSize: 12),
          ),
        ],
      ),
    );
  }
}
