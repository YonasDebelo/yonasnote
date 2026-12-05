import 'package:flutter/material.dart';

/// Named color swatch for text and highlight pickers.
class EditorColorSwatch {
  final String name;
  final Color color;

  const EditorColorSwatch(this.name, this.color);
}

/// Curated text color swatches covering black, white, red, blue, green,
/// orange, purple, and additional accessible tones.
const List<EditorColorSwatch> kEditorTextColors = [
  EditorColorSwatch('Black', Color(0xFF111111)),
  EditorColorSwatch('Charcoal', Color(0xFF424242)),
  EditorColorSwatch('Slate Grey', Color(0xFF757575)),
  EditorColorSwatch('White', Color(0xFFFFFFFF)),
  EditorColorSwatch('Red', Color(0xFFD32F2F)),
  EditorColorSwatch('Rose', Color(0xFFC2185B)),
  EditorColorSwatch('Orange', Color(0xFFEF6C00)),
  EditorColorSwatch('Amber', Color(0xFFF59E0B)),
  EditorColorSwatch('Green', Color(0xFF2E7D32)),
  EditorColorSwatch('Teal', Color(0xFF00796B)),
  EditorColorSwatch('Cyan', Color(0xFF0288D1)),
  EditorColorSwatch('Blue', Color(0xFF1976D2)),
  EditorColorSwatch('Indigo', Color(0xFF3F51B5)),
  EditorColorSwatch('Purple', Color(0xFF7B1FA2)),
  EditorColorSwatch('Violet', Color(0xFF9C27B0)),
  EditorColorSwatch('Brown', Color(0xFF6D4C41)),
];

/// Curated highlight background colors suitable for both light and dark modes.
const List<EditorColorSwatch> kEditorHighlightColors = [
  EditorColorSwatch('Sun Yellow', Color(0x66FDE047)),
  EditorColorSwatch('Amber Glow', Color(0x66FBBF24)),
  EditorColorSwatch('Mint Green', Color(0x664ADE80)),
  EditorColorSwatch('Teal Mist', Color(0x662DD4BF)),
  EditorColorSwatch('Sky Blue', Color(0x6660A5FA)),
  EditorColorSwatch('Lavender', Color(0x66C084FC)),
  EditorColorSwatch('Soft Pink', Color(0x66F472B6)),
  EditorColorSwatch('Coral Red', Color(0x66F87171)),
  EditorColorSwatch('Warm Peach', Color(0x66FB923C)),
  EditorColorSwatch('Neutral Tint', Color(0x4D9CA3AF)),
];

/// Shows a bottom sheet for selecting either text color or highlight color,
/// including preset swatches, a "Default / Clear" reset action, and a full
/// custom HSV/Hex color picker.
Future<void> showEditorColorPickerSheet({
  required BuildContext context,
  required bool isHighlight,
  required Color? currentColor,
  required ValueChanged<Color?> onColorSelected,
}) async {
  final swatches = isHighlight ? kEditorHighlightColors : kEditorTextColors;
  final title = isHighlight ? 'Highlight Color' : 'Text Color';

  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (ctx) {
      final theme = Theme.of(ctx);
      final colorScheme = theme.colorScheme;

      return SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(
                    isHighlight
                        ? Icons.format_color_fill
                        : Icons.format_color_text,
                    color: colorScheme.primary,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      title,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  TextButton.icon(
                    onPressed: () {
                      onColorSelected(null);
                      Navigator.of(ctx).pop();
                    },
                    icon: const Icon(Icons.format_color_reset, size: 18),
                    label: Text(isHighlight ? 'No Highlight' : 'Default'),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: swatches.map((swatch) {
                  final isSelected = currentColor != null &&
                      currentColor.toARGB32() == swatch.color.toARGB32();
                  return Tooltip(
                    message: swatch.name,
                    child: InkWell(
                      onTap: () {
                        onColorSelected(swatch.color);
                        Navigator.of(ctx).pop();
                      },
                      borderRadius: BorderRadius.circular(22),
                      child: Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          color: swatch.color,
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: isSelected
                                ? colorScheme.primary
                                : colorScheme.outline.withValues(alpha: 0.45),
                            width: isSelected ? 3 : 1.2,
                          ),
                          boxShadow: isSelected
                              ? [
                                  BoxShadow(
                                    color: colorScheme.primary
                                        .withValues(alpha: 0.35),
                                    blurRadius: 6,
                                  ),
                                ]
                              : null,
                        ),
                        child: isSelected
                            ? Icon(
                                Icons.check,
                                size: 20,
                                color: ThemeData.estimateBrightnessForColor(
                                          swatch.color,
                                        ) ==
                                        Brightness.dark
                                    ? Colors.white
                                    : Colors.black87,
                              )
                            : null,
                      ),
                    ),
                  );
                }).toList(),
              ),
              const SizedBox(height: 18),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  icon: const Icon(Icons.colorize),
                  label: const Text('Custom Color Picker'),
                  onPressed: () async {
                    Navigator.of(ctx).pop();
                    final picked = await showCustomColorDialog(
                      context: context,
                      initialColor: currentColor ??
                          (isHighlight
                              ? const Color(0x66FDE047)
                              : colorScheme.primary),
                      allowOpacity: isHighlight,
                    );
                    if (picked != null) {
                      onColorSelected(picked);
                    }
                  },
                ),
              ),
            ],
          ),
        ),
      );
    },
  );
}

/// Interactive HSV + Hex custom color picker dialog without external package
/// dependencies.
Future<Color?> showCustomColorDialog({
  required BuildContext context,
  required Color initialColor,
  bool allowOpacity = false,
}) async {
  var hsv = HSVColor.fromColor(initialColor);
  var alpha = allowOpacity ? initialColor.a : 1.0;
  final hexController = TextEditingController(
    text: _colorToHex6(hsv.toColor()),
  );

  final result = await showDialog<Color>(
    context: context,
    builder: (ctx) {
      final theme = Theme.of(ctx);
      final colorScheme = theme.colorScheme;

      return StatefulBuilder(
        builder: (ctx, setDialogState) {
          final previewColor = hsv.toColor().withValues(alpha: alpha);
          final isDarkPreview =
              ThemeData.estimateBrightnessForColor(previewColor) ==
                  Brightness.dark;

          void syncHexFromHsv() {
            hexController.text = _colorToHex6(hsv.toColor());
          }

          return AlertDialog(
            title: const Text('Custom Color'),
            content: SingleChildScrollView(
              child: SizedBox(
                width: 320,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // Live preview banner on both light and dark reference chips
                    Container(
                      height: 52,
                      decoration: BoxDecoration(
                        color: previewColor,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: colorScheme.outlineVariant),
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        '#${hexController.text.toUpperCase()}',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          color: isDarkPreview ? Colors.white : Colors.black87,
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),

                    // Hue slider
                    _SliderRow(
                      label: 'Hue',
                      value: hsv.hue,
                      min: 0,
                      max: 360,
                      activeColor: HSVColor.fromAHSV(1, hsv.hue, 1, 1).toColor(),
                      onChanged: (v) {
                        setDialogState(() {
                          hsv = hsv.withHue(v);
                          syncHexFromHsv();
                        });
                      },
                    ),

                    // Saturation slider
                    _SliderRow(
                      label: 'Saturation',
                      value: hsv.saturation,
                      min: 0,
                      max: 1,
                      activeColor: hsv.toColor(),
                      onChanged: (v) {
                        setDialogState(() {
                          hsv = hsv.withSaturation(v);
                          syncHexFromHsv();
                        });
                      },
                    ),

                    // Brightness slider
                    _SliderRow(
                      label: 'Brightness',
                      value: hsv.value,
                      min: 0,
                      max: 1,
                      activeColor: hsv.toColor(),
                      onChanged: (v) {
                        setDialogState(() {
                          hsv = hsv.withValue(v);
                          syncHexFromHsv();
                        });
                      },
                    ),

                    if (allowOpacity)
                      _SliderRow(
                        label: 'Opacity',
                        value: alpha,
                        min: 0.15,
                        max: 1.0,
                        activeColor: previewColor,
                        onChanged: (v) {
                          setDialogState(() => alpha = v);
                        },
                      ),

                    const SizedBox(height: 12),
                    TextField(
                      controller: hexController,
                      style: TextStyle(color: colorScheme.onSurface),
                      decoration: const InputDecoration(
                        labelText: 'Hex Code',
                        prefixText: '#',
                        hintText: '3F51B5',
                        isDense: true,
                        border: OutlineInputBorder(),
                      ),
                      maxLength: 6,
                      onChanged: (val) {
                        if (val.length == 6) {
                          final parsed = int.tryParse('FF$val', radix: 16);
                          if (parsed != null) {
                            setDialogState(() {
                              hsv = HSVColor.fromColor(Color(parsed));
                            });
                          }
                        }
                      },
                    ),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: () => Navigator.of(ctx).pop(previewColor),
                child: const Text('Apply Color'),
              ),
            ],
          );
        },
      );
    },
  );

  hexController.dispose();
  return result;
}

String _colorToHex6(Color c) {
  int toByte(double v) => (v * 255.0).round() & 0xff;
  return '${toByte(c.r).toRadixString(16).padLeft(2, '0')}'
          '${toByte(c.g).toRadixString(16).padLeft(2, '0')}'
          '${toByte(c.b).toRadixString(16).padLeft(2, '0')}'
      .toUpperCase();
}

class _SliderRow extends StatelessWidget {
  const _SliderRow({
    required this.label,
    required this.value,
    required this.min,
    required this.max,
    required this.activeColor,
    required this.onChanged,
  });

  final String label;
  final double value;
  final double min;
  final double max;
  final Color activeColor;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      children: [
        SizedBox(
          width: 72,
          child: Text(
            label,
            style: theme.textTheme.labelMedium,
          ),
        ),
        Expanded(
          child: Slider(
            value: value.clamp(min, max),
            min: min,
            max: max,
            activeColor: activeColor,
            onChanged: onChanged,
          ),
        ),
      ],
    );
  }
}
