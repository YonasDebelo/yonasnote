import 'package:flutter/widgets.dart';

Widget buildPlatformImage(String source, {BoxFit fit = BoxFit.contain}) {
  return Image.network(
    source,
    fit: fit,
    errorBuilder: (context, error, stackTrace) => const SizedBox.shrink(),
  );
}
