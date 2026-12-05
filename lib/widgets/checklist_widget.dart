import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:percent_indicator/percent_indicator.dart';

import 'package:kinetic_notes/models/checklist_item.dart';
import 'package:kinetic_notes/providers/checklist_provider.dart';
import 'package:kinetic_notes/widgets/progressive_checkbox.dart';

/// Container widget that manages a list of ProgressiveCheckbox items for a note.
///
/// Features:
/// - ReorderableListView of ProgressiveCheckbox widgets
/// - "Add item" text field at bottom with "+" icon
/// - Header showing completion stats: "3/7 tasks • 54% average"
/// - Progress bar across the top showing overall completion
/// - Swipe to delete individual items
/// - Each item uses ChecklistProvider for state
class ChecklistWidget extends StatefulWidget {
  /// Optional explicit controller (e.g. [EmbeddedChecklistController] for
  /// document-positioned checklist groups). When omitted, reads
  /// [ChecklistProvider] from the widget tree.
  final ChecklistController? controller;

  /// Called whenever the checklist state changes (for saving).
  final VoidCallback? onChanged;

  const ChecklistWidget({
    super.key,
    this.controller,
    this.onChanged,
  });

  @override
  State<ChecklistWidget> createState() => _ChecklistWidgetState();
}

/// Dedicated bordered container box for a Progressive Checklist group, with an
/// overall Show/Hide control and optional group removal action.
class ProgressiveChecklistContainer extends StatelessWidget {
  final ChecklistController controller;
  final String title;
  final bool isVisible;
  final VoidCallback onToggleVisibility;
  final VoidCallback? onChanged;
  final VoidCallback? onRemoveGroup;
  final EdgeInsetsGeometry margin;

  const ProgressiveChecklistContainer({
    super.key,
    required this.controller,
    this.title = 'Progressive Checklist',
    required this.isVisible,
    required this.onToggleVisibility,
    this.onChanged,
    this.onRemoveGroup,
    this.margin = const EdgeInsets.symmetric(vertical: 8),
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final totalCount = controller.totalCount;
        final completedCount = controller.completedCount;
        final headerText = totalCount > 0
            ? '$title ($completedCount/$totalCount)'
            : title;

        return Container(
          margin: margin,
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: colorScheme.surface,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: colorScheme.outlineVariant),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Icon(
                    Icons.checklist_rtl,
                    size: 18,
                    color: colorScheme.primary,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      headerText,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: colorScheme.primary,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  TextButton.icon(
                    onPressed: onToggleVisibility,
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      visualDensity: VisualDensity.compact,
                    ),
                    icon: Icon(
                      isVisible
                          ? Icons.visibility_off_outlined
                          : Icons.visibility_outlined,
                      size: 16,
                      color: colorScheme.primary,
                    ),
                    label: Text(
                      isVisible ? 'Hide Checklist' : 'Show Checklist',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: colorScheme.primary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  if (onRemoveGroup != null) ...[
                    const SizedBox(width: 2),
                    Tooltip(
                      message: 'Remove Checklist',
                      child: InkWell(
                        onTap: onRemoveGroup,
                        borderRadius: BorderRadius.circular(12),
                        child: Padding(
                          padding: const EdgeInsets.all(4),
                          child: Icon(
                            Icons.close_rounded,
                            size: 16,
                            color: colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
              if (isVisible) ...[
                const SizedBox(height: 8),
                ChecklistWidget(
                  controller: controller,
                  onChanged: onChanged,
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}

class _ChecklistWidgetState extends State<ChecklistWidget> {
  final TextEditingController _addItemController = TextEditingController();
  final FocusNode _addItemFocus = FocusNode();

  @override
  void dispose() {
    _addItemController.dispose();
    _addItemFocus.dispose();
    super.dispose();
  }

  void _addItem(ChecklistController provider) {
    final text = _addItemController.text.trim();
    if (text.isEmpty) return;
    provider.addItem(text);
    _addItemController.clear();
    _addItemFocus.requestFocus();
    widget.onChanged?.call();
  }

  @override
  Widget build(BuildContext context) {
    final explicit = widget.controller;
    if (explicit != null) {
      return ListenableBuilder(
        listenable: explicit,
        builder: (context, _) => _buildBody(context, explicit),
      );
    }

    return Consumer<ChecklistProvider>(
      builder: (context, provider, _) => _buildBody(context, provider),
    );
  }

  Widget _buildBody(BuildContext context, ChecklistController provider) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final items = provider.items;
    final completedCount = provider.completedCount;
    final totalCount = provider.totalCount;
    final avgPercent = provider.averagePercentage;
    final overallCompletion = provider.overallCompletion;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        // Overall progress bar
        if (totalCount > 0) ...[
          LinearPercentIndicator(
            lineHeight: 4.0,
            percent: overallCompletion.clamp(0.0, 1.0),
            backgroundColor: colorScheme.surfaceContainerHighest,
            progressColor: _getProgressColor(overallCompletion),
            padding: EdgeInsets.zero,
            barRadius: const Radius.circular(2),
            animation: true,
            animationDuration: 300,
          ),
          const SizedBox(height: 8),

          // Stats header
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Text(
              '$completedCount/$totalCount tasks • ${avgPercent.toStringAsFixed(0)}% average',
              style: theme.textTheme.labelSmall?.copyWith(
                color: colorScheme.onSurfaceVariant,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
          const SizedBox(height: 8),
        ],

        // Checklist items
        if (items.isNotEmpty)
          ReorderableListView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            buildDefaultDragHandles: false,
            itemCount: items.length,
            onReorder: (oldIndex, newIndex) {
              provider.reorder(oldIndex, newIndex);
              widget.onChanged?.call();
            },
            proxyDecorator: (child, index, animation) {
              return AnimatedBuilder(
                animation: animation,
                builder: (context, child) {
                  final elevationValue =
                      Tween<double>(begin: 0, end: 4).animate(animation);
                  return Material(
                    elevation: elevationValue.value,
                    color: colorScheme.surfaceContainerLow,
                    borderRadius: BorderRadius.circular(8),
                    child: child,
                  );
                },
                child: child,
              );
            },
            itemBuilder: (context, index) {
              final item = items[index];
              return _ChecklistItemRow(
                key: ValueKey(item.id),
                item: item,
                index: index,
                onPercentageChanged: (percentage) {
                  provider.updatePercentage(item.id, percentage);
                  widget.onChanged?.call();
                },
                onCommentChanged: (comment) {
                  provider.updateComment(item.id, comment);
                  widget.onChanged?.call();
                },
                onDismissed: () {
                  provider.removeItem(item.id);
                  widget.onChanged?.call();
                },
              );
            },
          ),

        // Add item field
        const SizedBox(height: 8),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Row(
            children: [
              Icon(
                Icons.add_circle_outline,
                size: 20,
                color: colorScheme.primary,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: TextField(
                  controller: _addItemController,
                  focusNode: _addItemFocus,
                  textCapitalization: TextCapitalization.sentences,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: colorScheme.onSurface,
                  ),
                  decoration: InputDecoration(
                    hintText: 'Add new item...',
                    hintStyle: theme.textTheme.bodyMedium?.copyWith(
                      color:
                          colorScheme.onSurfaceVariant.withValues(alpha: 0.5),
                    ),
                    border: InputBorder.none,
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(vertical: 8),
                  ),
                  textInputAction: TextInputAction.done,
                  onSubmitted: (_) => _addItem(provider),
                ),
              ),
              IconButton(
                onPressed: () => _addItem(provider),
                icon: Icon(
                  Icons.add,
                  color: colorScheme.primary,
                ),
                iconSize: 20,
                visualDensity: VisualDensity.compact,
              ),
            ],
          ),
        ),
      ],
    );
  }

  Color _getProgressColor(double completion) {
    if (completion < 0.33) return Colors.orange.shade400;
    if (completion < 0.67) return Colors.lightGreen.shade500;
    return Colors.green.shade600;
  }
}

/// A single checklist item row with swipe-to-delete and drag handle.
class _ChecklistItemRow extends StatelessWidget {
  final ChecklistItem item;
  final int index;
  final ValueChanged<int> onPercentageChanged;
  final ValueChanged<String> onCommentChanged;
  final VoidCallback onDismissed;

  const _ChecklistItemRow({
    super.key,
    required this.item,
    required this.index,
    required this.onPercentageChanged,
    required this.onCommentChanged,
    required this.onDismissed,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return Dismissible(
      key: ValueKey('dismiss_${item.id}'),
      direction: DismissDirection.endToStart,
      onDismissed: (_) => onDismissed(),
      background: Container(
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 16),
        decoration: BoxDecoration(
          color: colorScheme.errorContainer,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Icon(
          Icons.delete_outline,
          color: colorScheme.onErrorContainer,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 2, horizontal: 4),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Drag handle
            ReorderableDragStartListener(
              index: index,
              child: Padding(
                padding: const EdgeInsets.only(top: 2, right: 4),
                child: Icon(
                  Icons.drag_indicator,
                  size: 18,
                  color: colorScheme.onSurfaceVariant.withValues(alpha: 0.4),
                ),
              ),
            ),

            // Progressive checkbox
            Expanded(
              child: ProgressiveCheckbox(
                item: item,
                onPercentageChanged: onPercentageChanged,
                onCommentChanged: onCommentChanged,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
