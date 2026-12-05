import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_quill/flutter_quill.dart' as quill;

/// Supported bullet and ordered list styles in the Kinetic Notes editor.
enum EditorListStyle {
  solidDisc('bullet', 'Solid Bullet', '•'),
  hollowCircle('bullet-circle', 'Hollow Circle', '○'),
  square('bullet-square', 'Square Bullet', '▪'),
  numbered('ordered', 'Numbered (1, 2, 3)', '1.'),
  alphaUpper('ordered-alpha-upper', 'Uppercase (A, B, C)', 'A.'),
  alphaLower('ordered-alpha-lower', 'Lowercase (a, b, c)', 'a.');

  const EditorListStyle(this.deltaValue, this.label, this.previewMarker);

  final String deltaValue;
  final String label;
  final String previewMarker;

  bool get isOrdered =>
      this == numbered || this == alphaUpper || this == alphaLower;

  bool get isBullet =>
      this == solidDisc || this == hollowCircle || this == square;

  quill.Attribute<String?> get attribute {
    switch (this) {
      case EditorListStyle.solidDisc:
        return quill.Attribute.ul;
      case EditorListStyle.numbered:
        return quill.Attribute.ol;
      case EditorListStyle.hollowCircle:
      case EditorListStyle.square:
      case EditorListStyle.alphaUpper:
      case EditorListStyle.alphaLower:
        return quill.ListAttribute(deltaValue);
    }
  }

  static EditorListStyle? fromDeltaValue(dynamic value) {
    if (value is! String) return null;
    for (final style in EditorListStyle.values) {
      if (style.deltaValue == value) return style;
    }
    return null;
  }
}

/// Custom line-level attributes stored on `\n` operations in Quill Delta JSON
/// for progressive checklist items.
class EditorChecklistAttributes {
  EditorChecklistAttributes._();

  static const String progressKey = 'progress';
  static const String commentKey = 'check-comment';

  static quill.Attribute<int?> progress(int? value) =>
      quill.Attribute<int?>(progressKey, quill.AttributeScope.block, value);

  static quill.Attribute<String?> comment(String? value) =>
      quill.Attribute<String?>(commentKey, quill.AttributeScope.block, value);
}

/// Parses a Quill color string (`#RRGGBB`, `#AARRGGBB`, `#RGB`, or named color).
Color? parseQuillColor(dynamic raw) {
  if (raw is! String) return null;
  final s = raw.trim();
  if (s.isEmpty) return null;

  const named = <String, Color>{
    'transparent': Colors.transparent,
    'black': Colors.black,
    'white': Colors.white,
    'red': Colors.red,
    'redAccent': Colors.redAccent,
    'amber': Colors.amber,
    'yellow': Colors.yellow,
    'teal': Colors.teal,
    'purple': Colors.purple,
    'pink': Colors.pink,
    'orange': Colors.orange,
    'deepOrange': Colors.deepOrange,
    'indigo': Colors.indigo,
    'lime': Colors.lime,
    'grey': Colors.grey,
    'blueGrey': Colors.blueGrey,
    'green': Colors.green,
    'lightGreen': Colors.lightGreen,
    'blue': Colors.blue,
    'lightBlue': Colors.lightBlue,
    'cyan': Colors.cyan,
    'brown': Colors.brown,
  };
  if (named.containsKey(s)) return named[s];

  if (s.startsWith('rgba(') && s.endsWith(')')) {
    final parts = s.substring(5, s.length - 1).split(',');
    if (parts.length == 4) {
      final r = int.tryParse(parts[0].trim());
      final g = int.tryParse(parts[1].trim());
      final b = int.tryParse(parts[2].trim());
      final a = double.tryParse(parts[3].trim());
      if (r != null && g != null && b != null && a != null) {
        return Color.fromRGBO(r, g, b, a);
      }
    }
    return null;
  }

  var hex = s.startsWith('#') ? s.substring(1) : s;
  if (hex.length == 3) {
    hex = hex.split('').map((c) => '$c$c').join();
  }
  if (hex.length == 6) {
    hex = 'FF$hex';
  }
  if (hex.length != 8) return null;
  final value = int.tryParse(hex, radix: 16);
  return value != null ? Color(value) : null;
}

/// Converts a Flutter [Color] to `#AARRGGBB` hex string for Quill Delta.
String colorToQuillHex(Color color) {
  int toByte(double v) => (v * 255.0).round() & 0xff;
  final a = toByte(color.a).toRadixString(16).padLeft(2, '0');
  final r = toByte(color.r).toRadixString(16).padLeft(2, '0');
  final g = toByte(color.g).toRadixString(16).padLeft(2, '0');
  final b = toByte(color.b).toRadixString(16).padLeft(2, '0');
  return '#$a$r$g$b'.toUpperCase();
}

/// Resolves the marker color for a [quill.Line] from its first colored text run,
/// falling back to [defaultColor]. Never leaks colors from adjacent lines.
Color resolveLineMarkerColor(quill.Line line, Color defaultColor) {
  for (final child in line.children) {
    if (child is quill.QuillText && child.value.isNotEmpty) {
      final colorAttr = child.style.attributes[quill.Attribute.color.key];
      final parsed = parseQuillColor(colorAttr?.value);
      if (parsed != null) return parsed;
      return defaultColor;
    }
  }
  return defaultColor;
}

/// Resolves the representative font size for a [quill.Line].
double resolveLineFontSize(quill.Line line, double defaultFontSize) {
  for (final child in line.children) {
    if (child is quill.QuillText && child.value.isNotEmpty) {
      final sizeAttr = child.style.attributes[quill.Attribute.size.key];
      final val = sizeAttr?.value;
      if (val is num) return val.toDouble();
      if (val is String) {
        switch (val) {
          case 'small':
            return 12;
          case 'large':
            return 18;
          case 'huge':
            return 22;
          default:
            final parsed = double.tryParse(val);
            if (parsed != null) return parsed;
        }
      }
      break;
    }
  }
  return defaultFontSize;
}

/// Computes the 1-based item index for [targetLine] within its contiguous
/// ordered list sequence, accounting for nested indentation levels.
int computeOrderedListPosition(quill.Line targetLine) {
  final parent = targetLine.parent;
  if (parent is! quill.Block) return 1;
  final root = parent.parent;
  if (root is! quill.Root) return 1;

  final targetListValue =
      parent.style.attributes[quill.Attribute.list.key]?.value;
  if (targetListValue is! String) return 1;

  final targetIndent = _blockIndent(parent);

  // Walk backwards to find the start of the contiguous list run.
  final blocks = <quill.Block>[];
  quill.Node? cursor = parent;
  while (cursor is quill.Block) {
    final listVal = cursor.style.attributes[quill.Attribute.list.key]?.value;
    if (listVal == null) break;
    final indent = _blockIndent(cursor);
    if (listVal != targetListValue && indent <= targetIndent) {
      break;
    }
    blocks.insert(0, cursor);
    cursor = cursor.previous;
  }

  final levelCounts = <int, int>{};
  var lastIndent = 0;

  for (final block in blocks) {
    final listVal = block.style.attributes[quill.Attribute.list.key]?.value;
    final indent = _blockIndent(block);

    for (final child in block.children) {
      if (child is! quill.Line) continue;

      if (indent < lastIndent) {
        levelCounts.removeWhere((lvl, _) => lvl > indent);
      }
      lastIndent = indent;

      if (listVal == targetListValue) {
        final nextCount = (levelCounts[indent] ?? 0) + 1;
        levelCounts[indent] = nextCount;
        if (identical(child, targetLine)) {
          return nextCount;
        }
      }
    }
  }

  return 1;
}

int _blockIndent(quill.Block block) {
  final raw = block.style.attributes[quill.Attribute.indent.key]?.value;
  if (raw is int) return raw;
  if (raw is num) return raw.toInt();
  return 0;
}

/// Formats an ordered marker string (`1.`, `A.`, `a.`, `i.`) for [style],
/// 1-based [number], and nesting [indentLevel].
String formatOrderedMarker(
  EditorListStyle style,
  int number,
  int indentLevel,
) {
  final safeNum = math.max(1, number);
  switch (style) {
    case EditorListStyle.numbered:
      final mod = indentLevel % 3;
      if (mod == 1) return '${_toAlpha(safeNum, uppercase: false)}.';
      if (mod == 2) return '${_toRoman(safeNum)}.';
      return '$safeNum.';
    case EditorListStyle.alphaUpper:
      final mod = indentLevel % 3;
      if (mod == 1) return '${_toAlpha(safeNum, uppercase: false)}.';
      if (mod == 2) return '${_toRoman(safeNum)}.';
      return '${_toAlpha(safeNum, uppercase: true)}.';
    case EditorListStyle.alphaLower:
      final mod = indentLevel % 3;
      if (mod == 1) return '${_toRoman(safeNum)}.';
      if (mod == 2) return '$safeNum.';
      return '${_toAlpha(safeNum, uppercase: false)}.';
    case EditorListStyle.solidDisc:
    case EditorListStyle.hollowCircle:
    case EditorListStyle.square:
      return style.previewMarker;
  }
}

String _toAlpha(int n, {required bool uppercase}) {
  final buffer = StringBuffer();
  var current = n;
  final baseCode = uppercase ? 65 : 97;
  while (current > 0) {
    current--;
    buffer.write(String.fromCharCode((current % 26) + baseCode));
    current ~/= 26;
  }
  return buffer.toString().split('').reversed.join();
}

String _toRoman(int input) {
  const values = [1000, 900, 500, 400, 100, 90, 50, 40, 10, 9, 5, 4, 1];
  const numerals = [
    'm',
    'cm',
    'd',
    'cd',
    'c',
    'xc',
    'l',
    'xl',
    'x',
    'ix',
    'v',
    'iv',
    'i',
  ];
  var num = input;
  final buffer = StringBuffer();
  for (var i = 0; i < values.length; i++) {
    while (num >= values[i]) {
      buffer.write(numerals[i]);
      num -= values[i];
    }
  }
  return buffer.toString();
}

/// Callback invoked when an inline progressive checklist line changes state.
typedef ProgressiveChecklistTapCallback = void Function(
  int lineOffset,
  int percentage,
  String comment,
);

/// Builds custom leading widgets for all 6 list styles and inline progressive
/// checklists in `QuillEditorConfig.customLeadingBlockBuilder`.
Widget? buildCustomLeadingBlock(
  BuildContext context,
  quill.Node node,
  quill.LeadingConfig config, {
  required Color defaultTextColor,
  required double baseFontSize,
  required double lineHeightMultiplier,
  required bool isReadOnly,
  required ProgressiveChecklistTapCallback onProgressiveCheckChanged,
}) {
  if (node is! quill.Line) return null;

  final listAttr = node.style.attributes[quill.Attribute.list.key];
  if (listAttr == null) return null;

  final markerColor = resolveLineMarkerColor(node, defaultTextColor);
  final fontSize = resolveLineFontSize(node, baseFontSize);

  // Progressive Checklist item
  if (listAttr == quill.Attribute.checked ||
      listAttr == quill.Attribute.unchecked) {
    final progressRaw =
        node.style.attributes[EditorChecklistAttributes.progressKey]?.value;
    final int percentage;
    if (progressRaw is num) {
      percentage = progressRaw.toInt().clamp(0, 100);
    } else {
      percentage = listAttr == quill.Attribute.checked ? 100 : 0;
    }
    final commentRaw =
        node.style.attributes[EditorChecklistAttributes.commentKey]?.value;
    final comment = commentRaw is String ? commentRaw : '';

    return _InlineProgressiveCheckboxLeading(
      lineOffset: node.documentOffset,
      fontSize: fontSize,
      lineHeightMultiplier: lineHeightMultiplier,
      percentage: percentage,
      comment: comment,
      enabled: !isReadOnly,
      onChanged: (pct, updatedComment) => onProgressiveCheckChanged(
        node.documentOffset,
        pct,
        updatedComment,
      ),
    );
  }

  final style = EditorListStyle.fromDeltaValue(listAttr.value);
  if (style == null) return null;

  final defaultStyles = quill.QuillStyles.getStyles(context, true);
  final numberWidthBuilder = defaultStyles?.lists?.numberPointWidthBuilder ??
      quill.TextBlockUtils.defaultNumberPointWidthBuilder;

  if (style.isOrdered) {
    final block = node.parent;
    final indentLevel = block is quill.Block ? _blockIndent(block) : 0;
    final count = block is quill.Block ? block.children.length : 1;
    final position = computeOrderedListPosition(node);
    final label = formatOrderedMarker(style, position, indentLevel);
    final width = math.max(
      numberWidthBuilder(baseFontSize, math.max(count, position)),
      baseFontSize * 2.0,
    );

    return Container(
      alignment: AlignmentDirectional.topEnd,
      width: width,
      padding: EdgeInsetsDirectional.only(end: baseFontSize * 0.45),
      child: Text(
        label,
        style: TextStyle(
          fontSize: fontSize,
          height: lineHeightMultiplier,
          color: markerColor,
          fontWeight: FontWeight.w500,
        ),
      ),
    );
  }

  // Unordered bullet markers (solid disc, hollow circle, square)
  final markerSize = (fontSize * 0.40).clamp(5.0, 9.0);
  final rowHeight = fontSize * lineHeightMultiplier;
  final width = numberWidthBuilder(baseFontSize, 1);

  return Container(
    width: width,
    height: rowHeight,
    alignment: AlignmentDirectional.centerEnd,
    padding: EdgeInsetsDirectional.only(end: baseFontSize * 0.55),
    child: _BulletMarkerGlyph(
      style: style,
      size: markerSize,
      color: markerColor,
    ),
  );
}

class _BulletMarkerGlyph extends StatelessWidget {
  const _BulletMarkerGlyph({
    required this.style,
    required this.size,
    required this.color,
  });

  final EditorListStyle style;
  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) {
    switch (style) {
      case EditorListStyle.solidDisc:
        return Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            color: color,
            shape: BoxShape.circle,
          ),
        );
      case EditorListStyle.hollowCircle:
        return Container(
          width: size + 0.5,
          height: size + 0.5,
          decoration: BoxDecoration(
            color: Colors.transparent,
            shape: BoxShape.circle,
            border: Border.all(color: color, width: 1.5),
          ),
        );
      case EditorListStyle.square:
        return Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(1.5),
          ),
        );
      case EditorListStyle.numbered:
      case EditorListStyle.alphaUpper:
      case EditorListStyle.alphaLower:
        return const SizedBox.shrink();
    }
  }
}

/// Inline progressive checkbox gauge rendered in the leading slot of a Quill
/// checklist line. Tap toggles 0% <-> 100%; long-press opens the progress slider
/// and optional item comment modal.
class _InlineProgressiveCheckboxLeading extends StatefulWidget {
  const _InlineProgressiveCheckboxLeading({
    required this.lineOffset,
    required this.fontSize,
    required this.lineHeightMultiplier,
    required this.percentage,
    required this.comment,
    required this.enabled,
    required this.onChanged,
  });

  final int lineOffset;
  final double fontSize;
  final double lineHeightMultiplier;
  final int percentage;
  final String comment;
  final bool enabled;
  final void Function(int percentage, String comment) onChanged;

  @override
  State<_InlineProgressiveCheckboxLeading> createState() =>
      _InlineProgressiveCheckboxLeadingState();
}

class _InlineProgressiveCheckboxLeadingState
    extends State<_InlineProgressiveCheckboxLeading>
    with SingleTickerProviderStateMixin {
  late AnimationController _animController;
  late Animation<double> _fillAnimation;
  late double _currentFill;

  @override
  void initState() {
    super.initState();
    _currentFill = widget.percentage / 100.0;
    _animController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 280),
    );
    _fillAnimation = Tween<double>(begin: _currentFill, end: _currentFill)
        .animate(CurvedAnimation(
      parent: _animController,
      curve: Curves.easeInOut,
    ));
  }

  @override
  void didUpdateWidget(covariant _InlineProgressiveCheckboxLeading oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.percentage != widget.percentage) {
      final target = widget.percentage / 100.0;
      _fillAnimation = Tween<double>(begin: _currentFill, end: target).animate(
        CurvedAnimation(parent: _animController, curve: Curves.easeInOut),
      );
      _animController
        ..reset()
        ..forward();
      _currentFill = target;
    }
  }

  @override
  void dispose() {
    _animController.dispose();
    super.dispose();
  }

  Color _fillColorFor(int pct) {
    if (pct == 0) return Colors.grey.shade400;
    if (pct < 50) return Colors.orange.shade400;
    if (pct < 100) return Colors.lightGreen.shade500;
    return Colors.green.shade600;
  }

  Future<void> _openProgressModal() async {
    if (!widget.enabled) return;
    var tempPct = widget.percentage;
    final pctController = TextEditingController(text: tempPct.toString());
    final commentController = TextEditingController(text: widget.comment);

    final result = await showDialog<({int pct, String comment})>(
      context: context,
      builder: (dialogContext) {
        final theme = Theme.of(dialogContext);
        return StatefulBuilder(
          builder: (ctx, setDialogState) {
            return AlertDialog(
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(18),
              ),
              title: const Text('Checklist Progress'),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SizedBox(
                      width: 48,
                      height: 48,
                      child: CustomPaint(
                        painter: _InlineCheckboxGaugePainter(
                          fillPercentage: tempPct / 100.0,
                          checkColor: Colors.white,
                          fillColor: _fillColorFor(tempPct),
                          borderColor: theme.colorScheme.outline,
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Slider(
                      value: tempPct.toDouble(),
                      min: 0,
                      max: 100,
                      divisions: 20,
                      label: '$tempPct%',
                      onChanged: (value) {
                        setDialogState(() {
                          tempPct = value.round();
                          pctController.text = tempPct.toString();
                        });
                      },
                    ),
                    SizedBox(
                      width: 90,
                      child: TextField(
                        controller: pctController,
                        keyboardType: TextInputType.number,
                        textAlign: TextAlign.center,
                        style: TextStyle(color: theme.colorScheme.onSurface),
                        decoration: const InputDecoration(
                          suffixText: '%',
                          isDense: true,
                          border: OutlineInputBorder(),
                        ),
                        onChanged: (v) {
                          final parsed = int.tryParse(v);
                          if (parsed != null && parsed >= 0 && parsed <= 100) {
                            setDialogState(() => tempPct = parsed);
                          }
                        },
                      ),
                    ),
                    const SizedBox(height: 14),
                    TextField(
                      controller: commentController,
                      maxLines: 2,
                      style: TextStyle(color: theme.colorScheme.onSurface),
                      decoration: const InputDecoration(
                        labelText: 'Note / Comment (optional)',
                        hintText: 'Add progress details...',
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(dialogContext).pop(),
                  child: const Text('Cancel'),
                ),
                FilledButton(
                  onPressed: () => Navigator.of(dialogContext).pop(
                    (pct: tempPct, comment: commentController.text.trim()),
                  ),
                  child: const Text('Apply'),
                ),
              ],
            );
          },
        );
      },
    );

    pctController.dispose();
    commentController.dispose();

    if (result != null) {
      widget.onChanged(result.pct, result.comment);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final boxSize = (widget.fontSize * 1.18).clamp(18.0, 24.0);
    final rowHeight = widget.fontSize * widget.lineHeightMultiplier;
    final hasPartial = widget.percentage > 0 && widget.percentage < 100;
    final tooltipText = [
      '${widget.percentage}% complete (long-press for slider)',
      if (widget.comment.isNotEmpty) 'Note: ${widget.comment}',
    ].join('\n');

    return Tooltip(
      message: tooltipText,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.enabled
            ? () {
                final next = widget.percentage == 100 ? 0 : 100;
                widget.onChanged(next, widget.comment);
              }
            : null,
        onLongPress: _openProgressModal,
        child: Container(
          height: rowHeight,
          alignment: AlignmentDirectional.centerEnd,
          padding: EdgeInsetsDirectional.only(end: widget.fontSize * 0.5),
          child: Stack(
            clipBehavior: Clip.none,
            alignment: Alignment.center,
            children: [
              AnimatedBuilder(
                animation: _fillAnimation,
                builder: (context, _) {
                  return SizedBox(
                    width: boxSize,
                    height: boxSize,
                    child: CustomPaint(
                      painter: _InlineCheckboxGaugePainter(
                        fillPercentage: _fillAnimation.value,
                        checkColor: Colors.white,
                        fillColor: _fillColorFor(widget.percentage),
                        borderColor: colorScheme.outline,
                      ),
                    ),
                  );
                },
              ),
              if (hasPartial)
                Positioned(
                  bottom: -7,
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 3, vertical: 0.5),
                    decoration: BoxDecoration(
                      color: colorScheme.surface,
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Text(
                      '${widget.percentage}%',
                      style: TextStyle(
                        fontSize: 8.5,
                        fontWeight: FontWeight.bold,
                        color: _fillColorFor(widget.percentage),
                        height: 1,
                      ),
                    ),
                  ),
                ),
              if (widget.comment.isNotEmpty)
                Positioned(
                  top: -2,
                  right: -2,
                  child: Container(
                    width: 6,
                    height: 6,
                    decoration: BoxDecoration(
                      color: colorScheme.primary,
                      shape: BoxShape.circle,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _InlineCheckboxGaugePainter extends CustomPainter {
  const _InlineCheckboxGaugePainter({
    required this.fillPercentage,
    required this.checkColor,
    required this.fillColor,
    required this.borderColor,
  });

  final double fillPercentage;
  final Color checkColor;
  final Color fillColor;
  final Color borderColor;

  @override
  void paint(Canvas canvas, Size size) {
    final borderRadius = BorderRadius.circular(4);
    final outerRect = Offset.zero & size;
    final rrect = borderRadius.resolve(TextDirection.ltr).toRRect(outerRect);

    final borderPaint = Paint()
      ..color = fillPercentage >= 1.0 ? fillColor : borderColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.8;
    canvas.drawRRect(rrect, borderPaint);

    if (fillPercentage > 0) {
      final clamped = fillPercentage.clamp(0.0, 1.0);
      final fillHeight = size.height * clamped;
      final fillRect = Rect.fromLTWH(
        1,
        size.height - fillHeight + 1,
        size.width - 2,
        math.max(0, fillHeight - 2),
      );
      canvas.save();
      canvas.clipRRect(rrect.deflate(1));
      canvas.drawRect(
        fillRect,
        Paint()
          ..color = fillColor
          ..style = PaintingStyle.fill,
      );
      canvas.restore();
    }

    if (fillPercentage >= 1.0) {
      final checkPaint = Paint()
        ..color = checkColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.2
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round;

      final path = Path()
        ..moveTo(size.width * 0.22, size.height * 0.50)
        ..lineTo(size.width * 0.42, size.height * 0.70)
        ..lineTo(size.width * 0.78, size.height * 0.30);

      canvas.drawPath(path, checkPaint);
    }
  }

  @override
  bool shouldRepaint(covariant _InlineCheckboxGaugePainter oldDelegate) {
    return oldDelegate.fillPercentage != fillPercentage ||
        oldDelegate.checkColor != checkColor ||
        oldDelegate.fillColor != fillColor ||
        oldDelegate.borderColor != borderColor;
  }
}
