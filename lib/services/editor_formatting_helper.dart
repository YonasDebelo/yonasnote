import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_quill/flutter_quill.dart' as quill;

import 'package:kinetic_notes/models/checklist_item.dart';
import 'package:kinetic_notes/providers/link_provider.dart';
import 'package:kinetic_notes/widgets/editor/editor_embeds.dart';
import 'package:kinetic_notes/widgets/editor/editor_list_styles.dart';

/// Represents a wiki-link found at a document offset.
class WikiLinkHit {
  const WikiLinkHit({
    this.uri,
    required this.title,
  });

  final String? uri;
  final String title;
}

/// Pure formatting and insertion operations on a [quill.QuillController].
///
/// Designed for cursor preservation, backward-compatible Delta operations,
/// and unit testability without widget coupling.
class EditorFormattingHelper {
  EditorFormattingHelper._();

  /// Applies or toggles a [EditorListStyle] on the current selection while
  /// preserving all existing text and inline formatting.
  static void applyListStyle(
    quill.QuillController controller,
    EditorListStyle style,
  ) {
    final currentAttr =
        controller.getSelectionStyle().attributes[quill.Attribute.list.key];
    final targetAttr = style.attribute;

    if (currentAttr?.value == targetAttr.value) {
      controller.formatSelection(
        quill.Attribute.clone(quill.Attribute.list, null),
      );
    } else {
      controller.formatSelection(targetAttr);
    }
  }

  /// Inserts a restored Progressive Checklist container embed at the current
  /// cursor/selection without replacing selected text or disturbing surrounding
  /// paragraphs.
  static ChecklistGroup insertProgressiveChecklist(
    quill.QuillController controller, {
    String noteId = '',
    String title = 'Progressive Checklist',
    List<ChecklistItem> initialItems = const [],
  }) {
    final group = ChecklistGroup.create(
      noteId: noteId,
      title: title,
      isVisible: true,
      items: initialItems,
    );

    final selection = controller.selection;
    final docLen = controller.document.length;
    // Never replace selected text: insert after selection end if non-collapsed.
    var index = (selection.isCollapsed ? selection.start : selection.end)
        .clamp(0, docLen > 0 ? docLen - 1 : 0);

    final query = controller.document.queryChild(index);
    final line = query.node;
    final needsLeadingNewline =
        line is quill.Line && line.length > 1 && query.offset > 0;

    if (needsLeadingNewline) {
      controller.replaceText(
        index,
        0,
        '\n',
        TextSelection.collapsed(offset: index + 1),
      );
      index += 1;
    }

    final checklistEmbed = quill.BlockEmbed(
      kProgressiveChecklistEmbedType,
      group.toJsonString(),
    );
    controller.replaceText(
      index,
      0,
      checklistEmbed,
      TextSelection.collapsed(offset: index + 1),
    );

    final afterEmbed = index + 1;
    final plain = controller.document.toPlainText();
    final nextIsNewline =
        afterEmbed < plain.length && plain[afterEmbed] == '\n';
    final isAtDocumentEnd = afterEmbed >= controller.document.length - 1;

    if (!nextIsNewline || isAtDocumentEnd) {
      controller.replaceText(
        afterEmbed,
        0,
        '\n',
        TextSelection.collapsed(offset: afterEmbed + 1),
      );
    }

    // Ensure the embed line itself never inherits list/header/quote formatting
    // from surrounding lines.
    final embedLineQuery = controller.document.queryChild(index);
    final embedLine = embedLineQuery.node;
    if (embedLine is quill.Line) {
      final lineStyle = embedLine.style.attributes;
      final blockAttrs = <quill.Attribute<dynamic>>[
        quill.Attribute.list,
        quill.Attribute.header,
        quill.Attribute.blockQuote,
        quill.Attribute.codeBlock,
        quill.Attribute.indent,
      ];
      for (final attr in blockAttrs) {
        if (lineStyle.containsKey(attr.key)) {
          controller.formatText(
            index,
            0,
            quill.Attribute.clone(attr, null),
            // ignore: experimental_member_use
            shouldNotifyListeners: false,
          );
        }
      }
    }

    final maxCursor = math.max<int>(0, controller.document.length - 1);
    final targetCursor = (afterEmbed + 1).clamp(0, maxCursor);
    controller.updateSelection(
      TextSelection.collapsed(offset: targetCursor),
      quill.ChangeSource.local,
    );

    return group;
  }

  /// Indents or outdents the current selection.
  ///
  /// When decreasing indentation from a nested list (e.g. a nested bullet list
  /// inside a numbered list), automatically restores the enclosing parent
  /// level's list style (such as `1.`, `2.`, `3.`) so numbered lists continue
  /// seamlessly.
  static void indentSelection(
    quill.QuillController controller,
    bool isIncrease,
  ) {
    if (isIncrease) {
      controller.indentSelection(true);
      return;
    }

    final selection = controller.selection;
    final docLen = controller.document.length;
    if (docLen == 0) return;

    final start = selection.start.clamp(0, docLen - 1);
    final end = selection.end.clamp(0, docLen - 1);
    final targetLines = _linesInRange(controller.document, start, end);

    if (targetLines.isEmpty) {
      controller.indentSelection(false);
      return;
    }

    var changed = false;
    for (final line in targetLines) {
      if (_outdentLineOneLevel(controller, line)) {
        changed = true;
      }
    }

    if (changed) {
      final maxOffset = math.max(0, controller.document.length - 1);
      controller.updateSelection(
        TextSelection(
          baseOffset: selection.baseOffset.clamp(0, maxOffset),
          extentOffset: selection.extentOffset.clamp(0, maxOffset),
        ),
        quill.ChangeSource.local,
      );
    } else {
      controller.indentSelection(false);
    }
  }

  /// Handles pressing Enter on an empty nested list item (`indent >= 1`).
  ///
  /// Instead of exiting the entire list, steps out one indentation level and
  /// restores the parent level's list style (for example, returning from a
  /// nested bullet subcategory to the next `2.` numbered item).
  /// Returns `true` if handled.
  static bool stepOutNestedListOnEnter(
    quill.QuillController controller,
    int index,
  ) {
    return _stepOutEmptyNestedListAt(controller, index);
  }

  /// Handles Backspace at offset `0` of an empty nested list item (`indent >= 1`).
  ///
  /// When the editor deletes the preceding newline (`len == 1`, `data == ''`)
  /// while the collapsed cursor sits at `index + 1` (start of an empty nested
  /// list line), steps out one indentation level and restores the enclosing
  /// parent list style instead of merging lines. Returns `true` if handled so
  /// the caller aborts the original deletion.
  static bool stepOutNestedListOnBackspace(
    quill.QuillController controller,
    int index,
    int len,
    Object? data,
  ) {
    if (len != 1 || data is! String || data.isNotEmpty) return false;
    final selection = controller.selection;
    if (!selection.isCollapsed || selection.baseOffset != index + 1) {
      return false;
    }
    final plain = controller.document.toPlainText();
    if (index < 0 || index >= plain.length || plain[index] != '\n') {
      return false;
    }
    return _stepOutEmptyNestedListAt(controller, index + 1);
  }

  /// Handles Backspace when the collapsed cursor is at document offset `0`
  /// on an empty nested list item (`indent >= 1`).
  static bool stepOutNestedListAtStartOfDocument(
    quill.QuillController controller,
  ) {
    final selection = controller.selection;
    if (!selection.isCollapsed || selection.baseOffset != 0) return false;
    return _stepOutEmptyNestedListAt(controller, 0);
  }

  static bool _stepOutEmptyNestedListAt(
    quill.QuillController controller,
    int offset,
  ) {
    final docLen = controller.document.length;
    if (offset < 0 || offset >= docLen) return false;
    final query = controller.document.queryChild(offset);
    final line = query.node;
    if (line is! quill.Line) return false;

    // Only step out when the cursor is at offset 0 of an empty line ('\n').
    if (line.length > 1 || query.offset != 0) return false;

    final block = line.parent;
    final attrs = block is quill.Block
        ? block.style.attributes
        : line.style.attributes;
    if (!attrs.containsKey(quill.Attribute.list.key)) return false;

    if (!_outdentLineOneLevel(controller, line)) return false;

    controller.updateSelection(
      TextSelection.collapsed(offset: line.documentOffset),
      quill.ChangeSource.local,
    );
    return true;
  }

  static bool _outdentLineOneLevel(
    quill.QuillController controller,
    quill.Line line,
  ) {
    final block = line.parent;
    final attrs = block is quill.Block
        ? block.style.attributes
        : line.style.attributes;
    final currentIndent =
        (attrs[quill.Attribute.indent.key]?.value as num?)?.toInt() ?? 0;
    if (currentIndent < 1) return false;

    final targetIndent = currentIndent - 1;
    final listAttr = attrs[quill.Attribute.list.key];
    final enclosingListAttr = listAttr != null
        ? _findEnclosingListAttribute(
            controller.document,
            line.documentOffset,
            targetIndent,
          )
        : null;

    final lineOffset = line.documentOffset;
    final nextIndentAttr = targetIndent == 0
        ? quill.Attribute.clone(quill.Attribute.indentL1, null)
        : quill.Attribute.getIndentLevel(targetIndent);

    controller.formatText(
      lineOffset,
      0,
      nextIndentAttr,
      // ignore: experimental_member_use
      shouldNotifyListeners: false,
    );
    if (enclosingListAttr != null &&
        listAttr?.value != enclosingListAttr.value) {
      controller.formatText(
        lineOffset,
        0,
        enclosingListAttr,
        // ignore: experimental_member_use
        shouldNotifyListeners: false,
      );
    }
    return true;
  }

  static List<quill.Line> _linesInRange(
    quill.Document doc,
    int start,
    int end,
  ) {
    final lines = <quill.Line>[];
    for (final node in doc.root.children) {
      if (node is quill.Line) {
        final lineStart = node.documentOffset;
        final lineEnd = lineStart + node.length;
        if (end >= lineStart && start < lineEnd) {
          lines.add(node);
        }
      } else if (node is quill.Block) {
        for (final child in node.children.whereType<quill.Line>()) {
          final lineStart = child.documentOffset;
          final lineEnd = lineStart + child.length;
          if (end >= lineStart && start < lineEnd) {
            lines.add(child);
          }
        }
      }
    }
    return lines;
  }

  static quill.Attribute<dynamic>? _findEnclosingListAttribute(
    quill.Document doc,
    int beforeOffset,
    int targetIndent,
  ) {
    final allLines = <quill.Line>[];
    for (final node in doc.root.children) {
      if (node is quill.Line) {
        allLines.add(node);
      } else if (node is quill.Block) {
        allLines.addAll(node.children.whereType<quill.Line>());
      }
    }

    final currentIdx =
        allLines.indexWhere((l) => l.documentOffset == beforeOffset);
    if (currentIdx <= 0) return null;

    for (var i = currentIdx - 1; i >= 0; i--) {
      final candidate = allLines[i];
      final parent = candidate.parent;
      final attrs = parent is quill.Block
          ? parent.style.attributes
          : candidate.style.attributes;
      final listAttr = attrs[quill.Attribute.list.key];
      if (listAttr == null) {
        // Reached a non-list paragraph; stop searching.
        break;
      }
      final indent =
          (attrs[quill.Attribute.indent.key]?.value as num?)?.toInt() ?? 0;
      if (indent == targetIndent) {
        return listAttr;
      }
      if (indent < targetIndent) {
        break;
      }
    }
    return null;
  }

  static final RegExp _lowercaseLetterRegExp =
      RegExp(r'^\p{Ll}$', unicode: true);
  static final RegExp _anyLetterRegExp = RegExp(r'^\p{L}$', unicode: true);
  static final RegExp _sentenceEndRegExp =
      RegExp(r'(?:[.!?])["\x27\)\]]*\s+$');
  static const Set<String> _abbreviations = {
    'mr',
    'mrs',
    'ms',
    'dr',
    'prof',
    'sr',
    'jr',
    'vs',
    'etc',
    'fig',
    'no',
    'vol',
    'st',
    'approx',
    'e.g',
    'i.e',
  };

  /// Returns the capitalized replacement character when a single lowercase
  /// character is inserted at the start of a new paragraph/line or sentence,
  /// or `null` when normal lowercase typing should proceed.
  ///
  /// Never modifies existing text, never capitalizes every word, and never
  /// blindly capitalizes after commas, semicolons, or colons.
  static String? maybeAutoCapitalize(
    quill.Document doc,
    int index,
    int len,
    Object? data,
  ) {
    if (len != 0 || data is! String || data.length != 1) return null;
    if (!_lowercaseLetterRegExp.hasMatch(data)) return null;

    final docLen = doc.length;
    if (index < 0 || index >= docLen) return null;

    // Do not capitalize inside code blocks, inline code, or links.
    final query = doc.queryChild(index);
    final node = query.node;
    if (node is quill.Line) {
      final lineAttrs = node.style.attributes;
      final blockAttrs = node.parent is quill.Block
          ? (node.parent as quill.Block).style.attributes
          : const <String, quill.Attribute>{};
      if (lineAttrs.containsKey(quill.Attribute.codeBlock.key) ||
          blockAttrs.containsKey(quill.Attribute.codeBlock.key)) {
        return null;
      }
    }
    final styleAt = doc.collectStyle(index, 0);
    final styleBefore =
        index > 0 ? doc.collectStyle(index - 1, 0) : const quill.Style();
    if (styleAt.containsKey(quill.Attribute.inlineCode.key) ||
        styleBefore.containsKey(quill.Attribute.inlineCode.key) ||
        styleAt.containsKey(quill.Attribute.link.key) ||
        styleBefore.containsKey(quill.Attribute.link.key)) {
      return null;
    }

    final plain = doc.toPlainText();
    final safeIndex = index.clamp(0, plain.length);

    // Do not unexpectedly alter/capitalize when inserting immediately before
    // an existing letter inside a word.
    if (safeIndex < plain.length && _anyLetterRegExp.hasMatch(plain[safeIndex])) {
      return null;
    }

    if (safeIndex == 0) {
      return data.toUpperCase();
    }

    final before = plain.substring(0, safeIndex);
    final lastNewline = before.lastIndexOf('\n');
    final lineBefore =
        lastNewline == -1 ? before : before.substring(lastNewline + 1);

    // Start of a new paragraph / line (empty or leading whitespace only).
    if (lineBefore.isEmpty || RegExp(r'^[ \t]+$').hasMatch(lineBefore)) {
      return data.toUpperCase();
    }

    // Beginning of a new sentence after '.', '!', or '?' + whitespace.
    if (_sentenceEndRegExp.hasMatch(lineBefore)) {
      final trimmed = lineBefore.trimRight();
      // Ignore ellipses ('...')
      if (trimmed.endsWith('..')) {
        return null;
      }
      if (trimmed.endsWith('.')) {
        final withoutDot = trimmed.substring(0, trimmed.length - 1);
        final lastWordMatch = RegExp(r'([A-Za-z.]+)$').firstMatch(withoutDot);
        if (lastWordMatch != null) {
          final token = lastWordMatch.group(1)!.toLowerCase();
          if (_abbreviations.contains(token)) {
            return null;
          }
        }
      }
      return data.toUpperCase();
    }

    return null;
  }

  /// Inserts a checklist item at the current cursor position, adds a new item
  /// below when already inside a checklist, or converts selected text/paragraphs
  /// into checklist items without erasing or rearranging surrounding content.
  static void insertOrConvertChecklist(
    quill.QuillController controller, {
    bool forceConvertSelection = false,
  }) {
    final selection = controller.selection;
    final docLength = controller.document.length;
    final start = selection.start.clamp(0, docLength > 0 ? docLength - 1 : 0);
    final end = selection.end.clamp(0, docLength > 0 ? docLength - 1 : 0);

    // Non-collapsed selection (or explicit convert request): convert selected
    // line(s) to checklist items, preserving all existing text & inline styles.
    if (!selection.isCollapsed || forceConvertSelection) {
      final length = end - start;
      final styles = controller.document.collectAllStyles(start, length);
      final allCheckedOrUnchecked = styles.isNotEmpty &&
          styles.every((s) {
            final listVal = s.attributes[quill.Attribute.list.key]?.value;
            return listVal == quill.Attribute.checked.value ||
                listVal == quill.Attribute.unchecked.value;
          });

      if (allCheckedOrUnchecked && !forceConvertSelection) {
        controller.formatText(
          start,
          length,
          quill.Attribute.clone(quill.Attribute.list, null),
        );
      } else {
        controller.formatText(start, length, quill.Attribute.unchecked);
      }
      return;
    }

    // Collapsed cursor: inspect current line without disturbing other lines.
    final query = controller.document.queryChild(start);
    final line = query.node;
    if (line is! quill.Line) {
      controller.formatSelection(quill.Attribute.unchecked);
      return;
    }

    final listVal = line.style.attributes[quill.Attribute.list.key]?.value;
    final isCurrentlyChecklist =
        listVal == quill.Attribute.checked.value ||
        listVal == quill.Attribute.unchecked.value;
    final isLineEmpty = line.length <= 1;

    // Empty line -> convert this exact empty line into an unchecked checklist
    // item at the cursor, leaving paragraphs above and below untouched.
    if (isLineEmpty && !isCurrentlyChecklist) {
      controller.formatText(start, 0, quill.Attribute.unchecked);
      return;
    }

    // Already inside a checklist item -> insert a new unchecked item right
    // below the current item (or at cursor) so users can add multiple items.
    if (isCurrentlyChecklist) {
      final lineEndOffset = line.documentOffset + line.length - 1;
      final insertPos =
          start == lineEndOffset ? lineEndOffset : start;
      controller.replaceText(
        insertPos,
        0,
        '\n',
        TextSelection.collapsed(offset: insertPos + 1),
      );
      final newCursor =
          controller.selection.baseOffset.clamp(0, controller.document.length - 1);
      controller.formatText(newCursor, 0, quill.Attribute.unchecked);
      controller.formatText(
        newCursor,
        0,
        EditorChecklistAttributes.progress(null),
      );
      controller.formatText(
        newCursor,
        0,
        EditorChecklistAttributes.comment(null),
      );
      return;
    }

    // Non-empty non-checklist line: insert a new checklist line at cursor
    // position without erasing or overwriting the surrounding paragraph text.
    controller.replaceText(
      start,
      0,
      '\n',
      TextSelection.collapsed(offset: start),
    );
    // If cursor was at the end of the line, place the checklist on the newly
    // created line below so the original line stays intact above.
    final lineEndOffset = line.documentOffset + line.length - 1;
    final targetOffset = (start >= lineEndOffset)
        ? (start + 1).clamp(0, controller.document.length - 1)
        : start.clamp(0, controller.document.length - 1);

    controller.updateSelection(
      TextSelection.collapsed(offset: targetOffset),
      quill.ChangeSource.local,
    );
    controller.formatText(targetOffset, 0, quill.Attribute.unchecked);
  }

  /// Converts the current line or selected lines into checklist items while
  /// preserving their text.
  static void convertSelectionToChecklist(quill.QuillController controller) {
    insertOrConvertChecklist(controller, forceConvertSelection: true);
  }

  /// Updates the progressive completion percentage (0..100) and optional
  /// comment on the checklist line at [lineOffset], preserving cursor position.
  static void updateChecklistLineProgress(
    quill.QuillController controller,
    int lineOffset,
    int percentage, {
    String? comment,
  }) {
    final clamped = percentage.clamp(0, 100);
    final savedSelection = controller.selection;
    final safeOffset =
        lineOffset.clamp(0, controller.document.length - 1);

    final listAttr =
        clamped >= 100 ? quill.Attribute.checked : quill.Attribute.unchecked;

    controller.formatText(
      safeOffset,
      0,
      listAttr,
      // ignore: experimental_member_use
      shouldNotifyListeners: false,
    );
    controller.formatText(
      safeOffset,
      0,
      EditorChecklistAttributes.progress(
        (clamped > 0 && clamped < 100) ? clamped : null,
      ),
      // ignore: experimental_member_use
      shouldNotifyListeners: false,
    );
    if (comment != null) {
      controller.formatText(
        safeOffset,
        0,
        EditorChecklistAttributes.comment(comment.isEmpty ? null : comment),
        // ignore: experimental_member_use
        shouldNotifyListeners: false,
      );
    }

    final maxOffset = controller.document.length - 1;
    controller.updateSelection(
      TextSelection(
        baseOffset: savedSelection.baseOffset.clamp(0, maxOffset),
        extentOffset: savedSelection.extentOffset.clamp(0, maxOffset),
      ),
      quill.ChangeSource.local,
    );
  }

  /// Applies [color] to selected text or queues it for subsequent typing.
  /// Pass `null` to clear custom color and restore theme default.
  static void applyTextColor(
    quill.QuillController controller,
    Color? color,
  ) {
    if (color == null) {
      controller.formatSelection(const quill.ColorAttribute(null));
    } else {
      controller.formatSelection(quill.ColorAttribute(colorToQuillHex(color)));
    }
  }

  /// Applies highlight [color] to selected text or queues it for typing.
  /// Pass `null` to clear background highlight.
  static void applyHighlightColor(
    quill.QuillController controller,
    Color? color,
  ) {
    if (color == null) {
      controller.formatSelection(const quill.BackgroundAttribute(null));
    } else {
      controller.formatSelection(
        quill.BackgroundAttribute(colorToQuillHex(color)),
      );
    }
  }

  /// Inserts a horizontal divider embed at the current cursor position while
  /// preserving surrounding content.
  static void insertHorizontalDivider(quill.QuillController controller) {
    final selection = controller.selection;
    final docLen = controller.document.length;
    var index = selection.start.clamp(0, docLen > 0 ? docLen - 1 : 0);
    final deleteLen = (selection.end - selection.start).clamp(0, docLen - index);

    if (deleteLen > 0) {
      controller.replaceText(
        index,
        deleteLen,
        '',
        TextSelection.collapsed(offset: index),
      );
    }

    final query = controller.document.queryChild(index);
    final line = query.node;
    final needsLeadingNewline =
        line is quill.Line && line.length > 1 && query.offset > 0;

    if (needsLeadingNewline) {
      controller.replaceText(
        index,
        0,
        '\n',
        TextSelection.collapsed(offset: index + 1),
      );
      index += 1;
    }

    const dividerEmbed = quill.BlockEmbed('divider', 'hr');
    controller.replaceText(
      index,
      0,
      dividerEmbed,
      TextSelection.collapsed(offset: index + 1),
    );

    final afterEmbed = index + 1;
    final plain = controller.document.toPlainText();
    final nextIsNewline =
        afterEmbed < plain.length && plain[afterEmbed] == '\n';
    final isAtDocumentEnd = afterEmbed >= controller.document.length - 1;

    if (!nextIsNewline || isAtDocumentEnd) {
      controller.replaceText(
        afterEmbed,
        0,
        '\n',
        TextSelection.collapsed(offset: afterEmbed + 1),
      );
    } else {
      controller.updateSelection(
        TextSelection.collapsed(offset: afterEmbed + 1),
        quill.ChangeSource.local,
      );
    }
  }

  /// Toggles blockquote formatting on the current line or selection.
  static void toggleBlockquote(quill.QuillController controller) {
    final isQuote = controller
        .getSelectionStyle()
        .attributes
        .containsKey(quill.Attribute.blockQuote.key);
    controller.formatSelection(
      isQuote
          ? quill.Attribute.clone(quill.Attribute.blockQuote, null)
          : quill.Attribute.blockQuote,
    );
  }

  /// Sets or clears text alignment.
  static void setAlignment(
    quill.QuillController controller,
    quill.Attribute<String?> alignment,
  ) {
    final current =
        controller.getSelectionStyle().attributes[quill.Attribute.align.key];
    if (current == alignment) {
      controller.formatSelection(
        quill.Attribute.clone(quill.Attribute.align, null),
      );
    } else {
      controller.formatSelection(alignment);
    }
  }

  /// Applies inline font size in points (`'14'`, `'16'`, etc.) or resets when null.
  static void setFontSize(
    quill.QuillController controller,
    String? sizeStr,
  ) {
    controller.formatSelection(quill.SizeAttribute(sizeStr));
  }

  /// Applies block line spacing (`1.0`, `1.15`, `1.5`, `2.0`) or resets when null.
  static void setLineSpacing(
    quill.QuillController controller,
    quill.Attribute<double?>? lineHeightAttr,
  ) {
    controller.formatSelection(
      lineHeightAttr ?? quill.Attribute.clone(quill.Attribute.lineHeight, null),
    );
  }

  /// Clears all inline & exclusive block formatting on the current selection.
  static void clearFormatting(quill.QuillController controller) {
    final attrs = <quill.Attribute>{};
    for (final style in controller.getAllSelectionStyles()) {
      for (final attr in style.values) {
        if (attr.key != quill.Attribute.link.key) {
          attrs.add(attr);
        }
      }
    }
    for (final attr in attrs) {
      controller.formatSelection(quill.Attribute.clone(attr, null));
    }
    controller.forceToggledStyle(const quill.Style());
  }

  /// Inserts an image embed [imageSource] at the current selection without
  /// losing surrounding content, clamping invalid or reversed selections safely.
  static void insertImageEmbed(
    quill.QuillController controller,
    String imageSource,
  ) {
    final trimmed = imageSource.trim();
    if (trimmed.isEmpty) return;

    final docLen = controller.document.length;
    final maxInsertIndex = math.max(0, docLen - 1);
    final selection = controller.selection;
    final start = selection.start.clamp(0, maxInsertIndex);
    final end = selection.end.clamp(0, maxInsertIndex);
    final replaceLen = math.max(0, end - start);

    controller.replaceText(
      start,
      replaceLen,
      quill.BlockEmbed.image(trimmed),
      TextSelection.collapsed(offset: start + 1),
    );
  }

  /// Inserts a `[[title]]` wiki-link at the current cursor/selection.
  ///
  /// When [targetNoteId] is provided, attaches a `kinetic-note://<id>` link
  /// attribute and clears toggled link style afterwards so subsequent typing
  /// does not stay inside the link span.
  static void insertWikiLink(
    quill.QuillController controller, {
    required String title,
    String? targetNoteId,
  }) {
    final cleanTitle = title.trim();
    if (cleanTitle.isEmpty) return;

    final linkText = '[[$cleanTitle]]';
    final docLen = controller.document.length;
    final maxOffset = math.max(0, docLen - 1);
    final selection = controller.selection;
    final start = selection.start.clamp(0, maxOffset);
    final end = selection.end.clamp(0, maxOffset);
    final replaceLen = math.max(0, end - start);

    controller.replaceText(
      start,
      replaceLen,
      linkText,
      TextSelection.collapsed(offset: start + linkText.length),
    );

    if (targetNoteId != null && targetNoteId.isNotEmpty) {
      controller.formatText(
        start,
        linkText.length,
        quill.LinkAttribute('$kWikiLinkUriPrefix$targetNoteId'),
      );
      controller.updateSelection(
        TextSelection.collapsed(offset: start + linkText.length),
        quill.ChangeSource.local,
      );
      controller.forceToggledStyle(
        controller.toggledStyle.removeAll({quill.Attribute.link}),
      );
    }
  }

  /// Detects a wiki-link (`kinetic-note://<id>` attribute or `[[Title]]` span)
  /// at [offset] in [doc], or returns `null` if [offset] is outside a link.
  static WikiLinkHit? findWikiLinkAtOffset(quill.Document doc, int offset) {
    final docLen = doc.length;
    if (docLen == 0 || offset < 0 || offset >= docLen) return null;

    final query = doc.queryChild(offset);
    final node = query.node;
    if (node is! quill.Line) return null;

    // 1. Check for explicit kinetic-note://<id> link attribute on the tapped leaf.
    var cursor = 0;
    for (final child in node.children) {
      final childLen = child.length;
      final inChild =
          query.offset >= cursor && query.offset < cursor + childLen;
      if (inChild && child is quill.QuillText) {
        final linkVal =
            child.style.attributes[quill.Attribute.link.key]?.value?.toString();
        if (linkVal != null && linkVal.startsWith(kWikiLinkUriPrefix)) {
          return WikiLinkHit(uri: linkVal, title: child.value.trim());
        }
        break;
      }
      cursor += childLen;
    }

    // 2. Fallback to plain-text [[Title]] pattern on the tapped line.
    final lineText = node.toPlainText();
    final matches = RegExp(r'\[\[(.+?)\]\]').allMatches(lineText);
    for (final match in matches) {
      if (query.offset >= match.start && query.offset < match.end) {
        final title = match.group(1)?.trim() ?? '';
        if (title.isNotEmpty) {
          return WikiLinkHit(title: title);
        }
      }
    }

    return null;
  }

  /// Returns the current indentation level (`0` when not indented) at the
  /// active selection.
  static int currentIndentLevel(quill.QuillController controller) {
    final indentAttr =
        controller.getSelectionStyle().attributes[quill.Attribute.indent.key];
    final val = indentAttr?.value;
    if (val is num) return val.toInt();
    return 0;
  }
}
