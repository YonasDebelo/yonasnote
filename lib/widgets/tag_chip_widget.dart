import 'package:flutter/material.dart';
import 'package:kinetic_notes/models/tag.dart';

/// Tag chip widget for displaying tags with hierarchical styling.
///
/// For tags like `#project/phase1`, highlights the namespace prefix cleanly.
class TagChipWidget extends StatelessWidget {
  final Tag tag;
  final VoidCallback? onTap;
  final VoidCallback? onDelete;
  final bool isSelected;
  final bool compact;

  const TagChipWidget({
    super.key,
    required this.tag,
    this.onTap,
    this.onDelete,
    this.isSelected = false,
    this.compact = false,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tagColor = Color(tag.color);

    final hasNamespace = tag.name.contains('/');
    final prefix = hasNamespace ? '${tag.name.split('/').first}/' : '';
    final label = hasNamespace ? tag.name.substring(prefix.length) : tag.name;

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: EdgeInsets.symmetric(
          horizontal: compact ? 8 : 10,
          vertical: compact ? 2 : 4,
        ),
        decoration: BoxDecoration(
          color: isSelected
              ? tagColor.withOpacity(0.3)
              : tagColor.withOpacity(0.12),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: isSelected ? tagColor : tagColor.withOpacity(0.35),
            width: isSelected ? 1.5 : 1,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              '#',
              style: TextStyle(
                color: tagColor,
                fontWeight: FontWeight.bold,
                fontSize: compact ? 10 : 12,
              ),
            ),
            if (prefix.isNotEmpty)
              Text(
                prefix,
                style: TextStyle(
                  color: tagColor.withOpacity(0.7),
                  fontSize: compact ? 10 : 11,
                  fontWeight: FontWeight.w400,
                ),
              ),
            Text(
              label,
              style: TextStyle(
                color: theme.colorScheme.onSurface,
                fontSize: compact ? 11 : 12,
                fontWeight: FontWeight.w600,
              ),
            ),
            if (onDelete != null) ...[
              const SizedBox(width: 4),
              GestureDetector(
                onTap: onDelete,
                child: Icon(
                  Icons.close,
                  size: compact ? 12 : 14,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
