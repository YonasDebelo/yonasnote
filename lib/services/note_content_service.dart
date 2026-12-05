import 'dart:convert';
import 'package:kinetic_notes/models/checklist_item.dart';
import 'package:kinetic_notes/utils/string_utils.dart';

/// Service for analyzing, extracting, and processing note content.
class NoteContentService {
  NoteContentService._internal();
  static final NoteContentService instance = NoteContentService._internal();

  /// Converts Quill Delta JSON or raw text to plain text.
  String toPlainText(String contentJsonOrText) {
    if (contentJsonOrText.trim().isEmpty) return '';
    try {
      final decoded = jsonDecode(contentJsonOrText);
      final buffer = StringBuffer();
      final List<dynamic> ops;
      if (decoded is List) {
        ops = decoded;
      } else if (decoded is Map && decoded.containsKey('ops')) {
        ops = decoded['ops'] as List<dynamic>;
      } else {
        return contentJsonOrText;
      }

      for (final op in ops) {
        if (op is Map && op.containsKey('insert')) {
          final insert = op['insert'];
          if (insert is String) {
            buffer.write(insert);
          } else if (insert is Map) {
            // Embeds (image, progressive-checklist, etc.)
            final checklistRaw = insert['progressive-checklist'];
            if (checklistRaw is String && checklistRaw.isNotEmpty) {
              try {
                final group = ChecklistGroup.fromJsonString(checklistRaw);
                for (final item in group.items) {
                  if (item.text.isNotEmpty) buffer.write('${item.text} ');
                  if (item.comment.isNotEmpty) buffer.write('${item.comment} ');
                }
              } catch (_) {
                buffer.write(' ');
              }
            } else {
              buffer.write(' ');
            }
          }
        }
      }
      return buffer.toString().trim();
    } catch (_) {
      // Content is already plain text or unformatted
      return contentJsonOrText.trim();
    }
  }

  /// Extracts all `[[Note Name]]` wiki-links from the note content.
  List<String> parseWikiLinks(String content) {
    final text = toPlainText(content);
    return StringUtils.extractWikiLinks(text);
  }

  /// Extracts all `#hashtag` and `#project/phase1` hierarchical tags.
  List<String> parseHashtags(String content) {
    final text = toPlainText(content);
    return StringUtils.extractHashtags(text);
  }

  /// Creates a concise preview excerpt of the note.
  String generateExcerpt(String content, {int maxLength = 120}) {
    final text = toPlainText(content);
    return StringUtils.truncate(text.replaceAll('\n', ' '), maxLength);
  }
}
