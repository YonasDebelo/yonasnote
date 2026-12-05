import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import 'package:kinetic_notes/models/note.dart';
import 'package:kinetic_notes/models/tag.dart';
import 'package:kinetic_notes/models/enums.dart';

/// Card widget for displaying a note in list or grid view.
///
/// Features:
/// - Title, 2-line excerpt, relative date, tag chips (max 3), pin icon, lock icon
/// - Left color strip matching note color
/// - Locked notes show "🔒 Locked Note" instead of title/excerpt
/// - Tapping navigates to editor (after auth if locked)
/// - Subtle Material 3 card elevation and rounded corners
/// - Grid mode: compact square card; List mode: horizontal card
/// - InkWell with splash effect
class NoteCard extends StatelessWidget {
  /// The note to display.
  final Note note;

  /// Tags associated with this note.
  final List<Tag> tags;

  /// Whether to render in grid (compact) or list (horizontal) mode.
  final ViewMode viewMode;

  /// Called when the card is tapped.
  final VoidCallback? onTap;

  /// Called when the card is long-pressed.
  final VoidCallback? onLongPress;

  const NoteCard({
    super.key,
    required this.note,
    this.tags = const [],
    this.viewMode = ViewMode.list,
    this.onTap,
    this.onLongPress,
  });

  @override
  Widget build(BuildContext context) {
    return viewMode == ViewMode.grid ? _buildGridCard(context) : _buildListCard(context);
  }

  /// Horizontal list-style card.
  Widget _buildListCard(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final noteColor = Color(note.color);
    final isLocked = note.isLocked;

    return Card(
      elevation: 0.5,
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        onLongPress: onLongPress,
        borderRadius: BorderRadius.circular(12),
        child: IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Left color strip
              Container(
                width: 5,
                decoration: BoxDecoration(
                  color: noteColor == const Color(0xFFFFFFFF)
                      ? colorScheme.primary
                      : noteColor,
                ),
              ),

              // Content area
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Title row with pin/lock icons
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              isLocked ? '🔒 Locked Note' : note.title,
                              style: theme.textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.w600,
                                color: isLocked
                                    ? colorScheme.onSurfaceVariant
                                    : colorScheme.onSurface,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          if (note.isPinned)
                            Padding(
                              padding: const EdgeInsets.only(left: 4),
                              child: Icon(
                                Icons.push_pin,
                                size: 16,
                                color: colorScheme.primary,
                              ),
                            ),
                          if (isLocked)
                            Padding(
                              padding: const EdgeInsets.only(left: 4),
                              child: Icon(
                                Icons.lock,
                                size: 16,
                                color: colorScheme.onSurfaceVariant,
                              ),
                            ),
                        ],
                      ),

                      if (!isLocked) ...[
                        const SizedBox(height: 4),
                        // Excerpt
                        Text(
                          _extractExcerpt(note.content),
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: colorScheme.onSurfaceVariant,
                          ),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],

                      const SizedBox(height: 6),

                      // Bottom row: date + tag chips
                      Row(
                        children: [
                          Text(
                            _formatRelativeDate(note.updatedAt),
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: colorScheme.onSurfaceVariant
                                  .withValues(alpha: 0.7),
                            ),
                          ),
                          if (tags.isNotEmpty) ...[
                            const SizedBox(width: 8),
                            Expanded(child: _buildTagChips(context)),
                          ] else
                            const Spacer(),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Compact grid-style square card.
  Widget _buildGridCard(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final noteColor = Color(note.color);
    final isLocked = note.isLocked;

    return Card(
      elevation: 0.5,
      margin: const EdgeInsets.all(4),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        onLongPress: onLongPress,
        borderRadius: BorderRadius.circular(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Top color strip
            Container(
              height: 4,
              color: noteColor == const Color(0xFFFFFFFF)
                  ? colorScheme.primary
                  : noteColor,
            ),

            Expanded(
              child: Padding(
                padding: const EdgeInsets.all(10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Title row with icons
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            isLocked ? '🔒 Locked' : note.title,
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w600,
                              fontSize: 13,
                              color: isLocked
                                  ? colorScheme.onSurfaceVariant
                                  : colorScheme.onSurface,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        if (note.isPinned)
                          Icon(
                            Icons.push_pin,
                            size: 14,
                            color: colorScheme.primary,
                          ),
                      ],
                    ),

                    if (!isLocked) ...[
                      const SizedBox(height: 4),
                      Expanded(
                        child: Text(
                          _extractExcerpt(note.content),
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: colorScheme.onSurfaceVariant,
                            fontSize: 11,
                          ),
                          maxLines: 3,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ] else
                      const Spacer(),

                    // Date
                    Text(
                      _formatRelativeDate(note.updatedAt),
                      style: theme.textTheme.labelSmall?.copyWith(
                        color:
                            colorScheme.onSurfaceVariant.withValues(alpha: 0.7),
                        fontSize: 10,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Build horizontal scrollable tag chips (max 3).
  Widget _buildTagChips(BuildContext context) {
    final displayTags = tags.take(3).toList();
    return Row(
      children: displayTags.map((tag) {
        return Padding(
          padding: const EdgeInsets.only(right: 4),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            decoration: BoxDecoration(
              color: Color(tag.color).withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(4),
            ),
            child: Text(
              '#${tag.leafName}',
              style: TextStyle(
                fontSize: 10,
                color: Color(tag.color),
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        );
      }).toList(),
    );
  }

  /// Extract plain text excerpt from content (Quill Delta JSON or plain text).
  String _extractExcerpt(String content) {
    // Try to extract plain text from Quill Delta JSON
    try {
      if (content.startsWith('[')) {
        // Simple extraction: pull "insert" strings from delta
        final insertPattern = RegExp(r'"insert"\s*:\s*"([^"]*)"');
        final matches = insertPattern.allMatches(content);
        final buffer = StringBuffer();
        for (final match in matches) {
          final text = match.group(1) ?? '';
          buffer.write(text.replaceAll(r'\n', ' '));
        }
        final result = buffer.toString().trim();
        return result.isEmpty ? 'Empty note' : result;
      }
    } catch (_) {
      // Fall through to raw content
    }
    return content.trim().isEmpty ? 'Empty note' : content.trim();
  }

  /// Format a date as a relative string.
  String _formatRelativeDate(DateTime date) {
    final now = DateTime.now();
    final diff = now.difference(date);

    if (diff.inMinutes < 1) return 'Just now';
    if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
    if (diff.inHours < 24) return '${diff.inHours}h ago';
    if (diff.inDays < 7) return '${diff.inDays}d ago';
    if (diff.inDays < 30) return '${(diff.inDays / 7).floor()}w ago';

    return DateFormat.MMMd().format(date);
  }
}
