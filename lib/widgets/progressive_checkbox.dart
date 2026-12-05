import 'package:flutter/material.dart';

import 'package:kinetic_notes/models/checklist_item.dart';

/// THE KEY CUSTOM WIDGET — Progressive Checklist Item.
///
/// Visual structure:
/// - Custom painted checkbox (24×24) acting as a progress gauge:
///   * Empty when 0%
///   * Partially filled with green from bottom-up matching percentage
///   * Full green with checkmark at 100%
///   * Animated fill transitions
/// - Expanded text (with strikethrough at 100%)
/// - Expand caret icon button (rotates when expanded)
/// - AnimatedContainer for comment dropdown with a TextField
///
/// Gestures:
/// - Tap checkbox: toggle between 0% and 100%
/// - Long press checkbox: show percentage input modal with slider + text field
/// - Tap caret: expand/collapse comment section
class ProgressiveCheckbox extends StatefulWidget {
  /// The checklist item data.
  final ChecklistItem item;

  /// Called when the percentage changes.
  final ValueChanged<int> onPercentageChanged;

  /// Called when the comment text changes.
  final ValueChanged<String> onCommentChanged;

  /// Called when the item text changes.
  final ValueChanged<String>? onTextChanged;

  const ProgressiveCheckbox({
    super.key,
    required this.item,
    required this.onPercentageChanged,
    required this.onCommentChanged,
    this.onTextChanged,
  });

  @override
  State<ProgressiveCheckbox> createState() => _ProgressiveCheckboxState();
}

class _ProgressiveCheckboxState extends State<ProgressiveCheckbox>
    with SingleTickerProviderStateMixin {
  bool _isCommentExpanded = false;
  late TextEditingController _commentController;
  late AnimationController _fillAnimationController;
  late Animation<double> _fillAnimation;
  late double _currentFill;

  @override
  void initState() {
    super.initState();
    _commentController = TextEditingController(text: widget.item.comment);
    _currentFill = widget.item.percentage / 100.0;

    _fillAnimationController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 350),
    );
    _fillAnimation = Tween<double>(
      begin: _currentFill,
      end: _currentFill,
    ).animate(CurvedAnimation(
      parent: _fillAnimationController,
      curve: Curves.easeInOut,
    ));
  }

  @override
  void didUpdateWidget(covariant ProgressiveCheckbox oldWidget) {
    super.didUpdateWidget(oldWidget);

    if (oldWidget.item.percentage != widget.item.percentage) {
      _animateFillTo(widget.item.percentage / 100.0);
    }
    if (oldWidget.item.comment != widget.item.comment &&
        _commentController.text != widget.item.comment) {
      _commentController.text = widget.item.comment;
    }
  }

  void _animateFillTo(double target) {
    _fillAnimation = Tween<double>(
      begin: _currentFill,
      end: target,
    ).animate(CurvedAnimation(
      parent: _fillAnimationController,
      curve: Curves.easeInOut,
    ));
    _fillAnimationController
      ..reset()
      ..forward();
    _currentFill = target;
  }

  @override
  void dispose() {
    _commentController.dispose();
    _fillAnimationController.dispose();
    super.dispose();
  }

  void _toggleCheckbox() {
    final newPercentage = widget.item.percentage == 100 ? 0 : 100;
    widget.onPercentageChanged(newPercentage);
  }

  Future<void> _showPercentageModal() async {
    int tempPercentage = widget.item.percentage;
    final textController =
        TextEditingController(text: tempPercentage.toString());

    final result = await showDialog<int>(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (builderContext, setDialogState) {
            return AlertDialog(
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
              title: const Text('Set Progress'),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // Preview gauge
                  SizedBox(
                    width: 48,
                    height: 48,
                    child: CustomPaint(
                      painter: _CheckboxPainter(
                        fillPercentage: tempPercentage / 100.0,
                        checkColor: Colors.white,
                        fillColor: _getFillColor(tempPercentage),
                        borderColor: Theme.of(dialogContext)
                            .colorScheme
                            .outline,
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),

                  // Slider
                  Slider(
                    value: tempPercentage.toDouble(),
                    min: 0,
                    max: 100,
                    divisions: 20,
                    label: '$tempPercentage%',
                    onChanged: (value) {
                      setDialogState(() {
                        tempPercentage = value.round();
                        textController.text = tempPercentage.toString();
                      });
                    },
                  ),

                  const SizedBox(height: 8),

                  // Text field for manual entry
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      SizedBox(
                        width: 80,
                        child: TextField(
                          controller: textController,
                          keyboardType: TextInputType.number,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: Theme.of(dialogContext).colorScheme.onSurface,
                          ),
                          decoration: const InputDecoration(
                            suffix: Text('%'),
                            isDense: true,
                            border: OutlineInputBorder(),
                          ),
                          onChanged: (value) {
                            final parsed = int.tryParse(value);
                            if (parsed != null && parsed >= 0 && parsed <= 100) {
                              setDialogState(() {
                                tempPercentage = parsed;
                              });
                            }
                          },
                        ),
                      ),
                    ],
                  ),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(dialogContext),
                  child: const Text('Cancel'),
                ),
                FilledButton(
                  onPressed: () => Navigator.pop(dialogContext, tempPercentage),
                  child: const Text('Set'),
                ),
              ],
            );
          },
        );
      },
    );

    textController.dispose();

    if (result != null) {
      widget.onPercentageChanged(result);
    }
  }

  Color _getFillColor(int percentage) {
    if (percentage == 0) return Colors.grey.shade400;
    if (percentage < 50) return Colors.orange.shade400;
    if (percentage < 100) return Colors.lightGreen.shade500;
    return Colors.green.shade600;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isComplete = widget.item.percentage == 100;
    final hasComment = widget.item.comment.isNotEmpty;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        // Main row
        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            // Custom painted checkbox gauge
            GestureDetector(
              onTap: _toggleCheckbox,
              onLongPress: _showPercentageModal,
              child: AnimatedBuilder(
                animation: _fillAnimation,
                builder: (context, _) {
                  return SizedBox(
                    width: 24,
                    height: 24,
                    child: CustomPaint(
                      painter: _CheckboxPainter(
                        fillPercentage: _fillAnimation.value,
                        checkColor: Colors.white,
                        fillColor: _getFillColor(widget.item.percentage),
                        borderColor: colorScheme.outline,
                      ),
                    ),
                  );
                },
              ),
            ),
            const SizedBox(width: 10),

            // Text
            Expanded(
              child: Text(
                widget.item.text,
                style: theme.textTheme.bodyMedium?.copyWith(
                  decoration: isComplete ? TextDecoration.lineThrough : null,
                  decorationColor: colorScheme.onSurfaceVariant,
                  color: isComplete
                      ? colorScheme.onSurfaceVariant
                      : colorScheme.onSurface,
                ),
              ),
            ),

            // Percentage label
            if (widget.item.percentage > 0 && widget.item.percentage < 100)
              Padding(
                padding: const EdgeInsets.only(right: 4),
                child: Text(
                  '${widget.item.percentage}%',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: _getFillColor(widget.item.percentage),
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),

            // Expand caret for comment
            _CommentCaret(
              isExpanded: _isCommentExpanded,
              hasComment: hasComment,
              onTap: () {
                setState(() {
                  _isCommentExpanded = !_isCommentExpanded;
                });
              },
            ),
          ],
        ),

        // Comment dropdown
        AnimatedContainer(
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeInOut,
          height: _isCommentExpanded ? null : 0,
          clipBehavior: Clip.hardEdge,
          decoration: const BoxDecoration(),
          child: _isCommentExpanded
              ? Padding(
                  padding: const EdgeInsets.only(
                      left: 34, top: 6, bottom: 6, right: 8),
                  child: Container(
                    decoration: BoxDecoration(
                      color: colorScheme.surfaceContainerHighest
                          .withValues(alpha: 0.5),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: colorScheme.outlineVariant,
                        width: 0.5,
                      ),
                    ),
                    child: TextField(
                      controller: _commentController,
                      textCapitalization: TextCapitalization.sentences,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                      ),
                      maxLines: 3,
                      minLines: 1,
                      decoration: InputDecoration(
                        hintText: 'Add a comment...',
                        hintStyle: theme.textTheme.bodySmall?.copyWith(
                          color: colorScheme.onSurfaceVariant
                              .withValues(alpha: 0.5),
                        ),
                        contentPadding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 8),
                        border: InputBorder.none,
                        isDense: true,
                      ),
                      onChanged: widget.onCommentChanged,
                    ),
                  ),
                )
              : const SizedBox.shrink(),
        ),
      ],
    );
  }
}

/// Animated rotate caret for comment expand/collapse.
class _CommentCaret extends StatelessWidget {
  final bool isExpanded;
  final bool hasComment;
  final VoidCallback onTap;

  const _CommentCaret({
    required this.isExpanded,
    required this.hasComment,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return IconButton(
      onPressed: onTap,
      icon: AnimatedRotation(
        turns: isExpanded ? 0.5 : 0.0,
        duration: const Duration(milliseconds: 200),
        child: Icon(
          Icons.expand_more,
          size: 20,
          color: hasComment
              ? Theme.of(context).colorScheme.primary
              : Theme.of(context).colorScheme.onSurfaceVariant,
        ),
      ),
      iconSize: 20,
      padding: EdgeInsets.zero,
      constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
      visualDensity: VisualDensity.compact,
    );
  }
}

/// Custom painter for the progressive checkbox gauge.
///
/// Draws:
/// 1. Outer rounded rect border
/// 2. Inner filled rect from bottom, height = fillPercentage of total height
/// 3. At 100%, a white checkmark path on top
class _CheckboxPainter extends CustomPainter {
  final double fillPercentage;
  final Color checkColor;
  final Color fillColor;
  final Color borderColor;

  const _CheckboxPainter({
    required this.fillPercentage,
    required this.checkColor,
    required this.fillColor,
    required this.borderColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final borderRadius = BorderRadius.circular(4);
    final outerRect = Offset.zero & size;
    final rrect = borderRadius.resolve(TextDirection.ltr).toRRect(outerRect);

    // 1. Draw outer border
    final borderPaint = Paint()
      ..color = fillPercentage >= 1.0 ? fillColor : borderColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0;
    canvas.drawRRect(rrect, borderPaint);

    // 2. Draw fill from bottom up
    if (fillPercentage > 0) {
      final fillHeight = size.height * fillPercentage.clamp(0.0, 1.0);
      final fillRect = Rect.fromLTWH(
        1,
        size.height - fillHeight + 1,
        size.width - 2,
        fillHeight - 2,
      );

      // Clip to rounded rect to respect corners
      canvas.save();
      canvas.clipRRect(
          borderRadius.resolve(TextDirection.ltr).toRRect(outerRect).deflate(1));

      final fillPaint = Paint()
        ..color = fillColor
        ..style = PaintingStyle.fill;
      canvas.drawRect(fillRect, fillPaint);
      canvas.restore();
    }

    // 3. Draw checkmark at 100%
    if (fillPercentage >= 1.0) {
      final checkPaint = Paint()
        ..color = checkColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5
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
  bool shouldRepaint(covariant _CheckboxPainter oldDelegate) {
    return oldDelegate.fillPercentage != fillPercentage ||
        oldDelegate.checkColor != checkColor ||
        oldDelegate.fillColor != fillColor ||
        oldDelegate.borderColor != borderColor;
  }
}
