import 'dart:convert';

/// String manipulation utilities for Kinetic Notes.
class StringUtils {
  StringUtils._();

  // ── Wiki-link extraction ───────────────────────────────────────────────

  /// Pattern that matches `[[Note Name]]` style wiki-links.
  static final RegExp _wikiLinkPattern = RegExp(r'\[\[(.+?)\]\]');

  /// Extracts all wiki-link targets from [content].
  ///
  /// ```
  /// extractWikiLinks('See [[Meeting Notes]] and [[Ideas]]')
  /// // → ['Meeting Notes', 'Ideas']
  /// ```
  static List<String> extractWikiLinks(String content) {
    if (content.isEmpty) return const [];
    return _wikiLinkPattern
        .allMatches(content)
        .map((m) => m.group(1)!.trim())
        .where((s) => s.isNotEmpty)
        .toList();
  }

  // ── Hashtag extraction ─────────────────────────────────────────────────

  /// Pattern matching `#tag` and `#tag/subtag` (Unicode word chars supported).
  static final RegExp _hashtagPattern =
      RegExp(r'(?<=\s|^)#([\w][\w/]*)', unicode: true);

  /// Extracts all hashtags from [content] (without the leading `#`).
  ///
  /// ```
  /// extractHashtags('Working on #flutter and #dart/utils')
  /// // → ['flutter', 'dart/utils']
  /// ```
  static List<String> extractHashtags(String content) {
    if (content.isEmpty) return const [];
    return _hashtagPattern
        .allMatches(content)
        .map((m) => m.group(1)!)
        .where((s) => s.isNotEmpty)
        .toList();
  }

  // ── Truncation ─────────────────────────────────────────────────────────

  /// Truncates [text] to at most [maxLength] characters, appending an
  /// ellipsis (`…`) if it was shortened.
  static String truncate(String text, int maxLength) {
    if (text.length <= maxLength) return text;
    if (maxLength <= 0) return '';
    if (maxLength <= 1) return '…';
    return '${text.substring(0, maxLength - 1)}…';
  }

  // ── HTML stripping ─────────────────────────────────────────────────────

  /// Naïve HTML tag removal. Replaces `<br>` / `<p>` with newlines and
  /// strips all remaining tags.
  static String stripHtml(String html) {
    if (html.isEmpty) return '';
    String result = html
        .replaceAll(RegExp(r'<br\s*/?>'), '\n')
        .replaceAll(RegExp(r'</?p[^>]*>'), '\n')
        .replaceAll(RegExp(r'<[^>]+>'), '')
        .replaceAll(RegExp(r'&nbsp;'), ' ')
        .replaceAll(RegExp(r'&amp;'), '&')
        .replaceAll(RegExp(r'&lt;'), '<')
        .replaceAll(RegExp(r'&gt;'), '>')
        .replaceAll(RegExp(r'&quot;'), '"')
        .replaceAll(RegExp(r'&#39;'), "'");
    // Collapse multiple blank lines.
    result = result.replaceAll(RegExp(r'\n{3,}'), '\n\n').trim();
    return result;
  }

  // ── Quill Delta → plain text ───────────────────────────────────────────

  /// Extracts plain text from a Quill Delta JSON string and returns a
  /// preview excerpt of at most [maxLength] characters.
  ///
  /// If [deltaJson] is malformed or empty the method returns an empty string
  /// instead of throwing.
  ///
  /// Quill Delta format example:
  /// ```json
  /// [{"insert":"Hello world\n"}]
  /// ```
  static String generateExcerpt(String deltaJson, int maxLength) {
    if (deltaJson.isEmpty) return '';
    try {
      final dynamic decoded = jsonDecode(deltaJson);
      final List<dynamic> ops;

      if (decoded is List) {
        ops = decoded;
      } else if (decoded is Map && decoded.containsKey('ops')) {
        ops = decoded['ops'] as List<dynamic>;
      } else {
        return '';
      }

      final buffer = StringBuffer();
      for (final op in ops) {
        if (op is Map<String, dynamic>) {
          final insert = op['insert'];
          if (insert is String) {
            buffer.write(insert);
          } else if (insert is Map) {
            // Embeds (images, videos, etc.) – replace with a placeholder space.
            buffer.write(' ');
          }
        }
        // Stop early if we already have more than enough characters.
        if (buffer.length > maxLength * 2) break;
      }

      // Normalise whitespace and trim.
      final plain = buffer
          .toString()
          .replaceAll(RegExp(r'\s+'), ' ')
          .trim();

      return truncate(plain, maxLength);
    } catch (_) {
      return '';
    }
  }
}
