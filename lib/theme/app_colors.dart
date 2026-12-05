import 'package:flutter/material.dart';

class AppColors {
  AppColors._();

  /// Palette of pastel colors suitable for notes and folders.
  static List<Color> get palette => [
        const Color(0xFF3F51B5), // Deep Indigo / Primary
        const Color(0xFFEF9A9A), // Red
        const Color(0xFFFFCC80), // Orange
        const Color(0xFFFFF59D), // Yellow
        const Color(0xFFA5D6A7), // Green
        const Color(0xFF80CBC4), // Teal
        const Color(0xFF80DEEA), // Cyan
        const Color(0xFF90CAF9), // Blue
        const Color(0xFFCE93D8), // Purple
        const Color(0xFFF48FB1), // Pink
        const Color(0xFFBCAAA4), // Brown
        const Color(0xFFB0BEC5), // Grey
      ];
}

/// A curated palette of 12 pastel colours used for note and folder tinting.
///
/// Index 0 is "default" (transparent) so it gracefully falls back to the
/// surface colour of the current theme.
class AppNoteColors {
  AppNoteColors._();

  /// Ordered colour list. Access via index stored in the database.
  static const List<Color> colors = [
    Color(0x00000000), // 0  – default (transparent)
    Color(0xFFEF9A9A), // 1  – red
    Color(0xFFFFCC80), // 2  – orange
    Color(0xFFFFF59D), // 3  – yellow
    Color(0xFFA5D6A7), // 4  – green
    Color(0xFF80CBC4), // 5  – teal
    Color(0xFF80DEEA), // 6  – cyan
    Color(0xFF90CAF9), // 7  – blue
    Color(0xFFCE93D8), // 8  – purple
    Color(0xFFF48FB1), // 9  – pink
    Color(0xFFBCAAA4), // 10 – brown
    Color(0xFFB0BEC5), // 11 – grey
  ];

  /// Human-readable names matching each index in [colors].
  static const List<String> colorNames = [
    'Default',
    'Red',
    'Orange',
    'Yellow',
    'Green',
    'Teal',
    'Cyan',
    'Blue',
    'Purple',
    'Pink',
    'Brown',
    'Grey',
  ];

  /// Safely retrieve a colour by [index], falling back to transparent.
  static Color getColor(int index) {
    if (index < 0 || index >= colors.length) {
      return colors[0];
    }
    return colors[index];
  }

  /// Safely retrieve a colour name by [index].
  static String getColorName(int index) {
    if (index < 0 || index >= colorNames.length) {
      return colorNames[0];
    }
    return colorNames[index];
  }

  /// Dark-mode variants that are slightly dimmed so they don't blow out on
  /// dark surfaces.
  static const List<Color> darkColors = [
    Color(0x00000000), // 0  – default (transparent)
    Color(0xFF8E4C4C), // 1  – red
    Color(0xFF8E6A3C), // 2  – orange
    Color(0xFF8E8A3C), // 3  – yellow
    Color(0xFF4C7E50), // 4  – green
    Color(0xFF3C6E68), // 5  – teal
    Color(0xFF3C7E84), // 6  – cyan
    Color(0xFF4A6E96), // 7  – blue
    Color(0xFF6E4C7E), // 8  – purple
    Color(0xFF8E4C66), // 9  – pink
    Color(0xFF6E5C52), // 10 – brown
    Color(0xFF5C6A6E), // 11 – grey
  ];

  /// Returns the appropriate colour variant based on brightness.
  static Color getColorForBrightness(int index, Brightness brightness) {
    final palette = brightness == Brightness.dark ? darkColors : colors;
    if (index < 0 || index >= palette.length) {
      return palette[0];
    }
    return palette[index];
  }
}
