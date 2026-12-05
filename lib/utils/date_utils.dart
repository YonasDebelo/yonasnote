import 'package:intl/intl.dart';

/// Convenience date/time formatting helpers for Kinetic Notes.
class AppDateUtils {
  AppDateUtils._();

  /// Returns a human-friendly relative timestamp.
  ///
  /// Examples: "Just now", "5 min ago", "2 hr ago", "Yesterday", "Nov 5".
  static String formatRelative(DateTime dateTime) {
    final now = DateTime.now();
    final diff = now.difference(dateTime);

    if (diff.isNegative) {
      // Future date – just show the absolute date.
      return _formatAbsoluteShort(dateTime, now);
    }

    if (diff.inSeconds < 60) {
      return 'Just now';
    }
    if (diff.inMinutes < 60) {
      final m = diff.inMinutes;
      return '$m min ago';
    }
    if (diff.inHours < 24 && now.day == dateTime.day) {
      final h = diff.inHours;
      return '$h hr ago';
    }

    // Check "Yesterday"
    final yesterday = DateTime(now.year, now.month, now.day - 1);
    if (dateTime.year == yesterday.year &&
        dateTime.month == yesterday.month &&
        dateTime.day == yesterday.day) {
      return 'Yesterday';
    }

    return _formatAbsoluteShort(dateTime, now);
  }

  /// Full verbose format: "November 5, 2026, 3:45 PM".
  static String formatFull(DateTime dateTime) {
    return DateFormat('MMMM d, y, h:mm a').format(dateTime);
  }

  /// Compact format: "Nov 5, 3:45 PM".
  static String formatCompact(DateTime dateTime) {
    return DateFormat('MMM d, h:mm a').format(dateTime);
  }

  // ── Private helpers ────────────────────────────────────────────────────

  /// Short absolute date. Shows "Nov 5" for the current year, otherwise
  /// "Nov 5, 2025".
  static String _formatAbsoluteShort(DateTime dateTime, DateTime now) {
    if (dateTime.year == now.year) {
      return DateFormat('MMM d').format(dateTime);
    }
    return DateFormat('MMM d, y').format(dateTime);
  }
}
