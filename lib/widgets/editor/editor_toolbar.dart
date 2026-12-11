import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_quill/flutter_quill.dart' as quill;

import 'package:kinetic_notes/services/editor_formatting_helper.dart';
import 'package:kinetic_notes/widgets/editor/editor_color_picker.dart';
import 'package:kinetic_notes/widgets/editor/editor_list_styles.dart';

BoxConstraints _responsiveMenuConstraints(BuildContext context) {
  final size = MediaQuery.sizeOf(context);
  return BoxConstraints(
    minWidth: math.min(180.0, math.max(112.0, size.width - 32)),
    maxWidth: math.min(280.0, math.max(160.0, size.width - 24)),
    maxHeight: math.max(200.0, size.height * 0.6),
  );
}

/// Compact, grouped, mobile-responsive rich-text formatting toolbar for
/// Kinetic Notes.
class KineticEditorToolbar extends StatefulWidget {
  const KineticEditorToolbar({
    super.key,
    required this.controller,
    required this.editorFocusNode,
    required this.onAddChecklist,
    this.onShowAllChecklists,
    this.onHideAllChecklists,
    required this.onPickGalleryImage,
    required this.onTakePhoto,
    required this.onDrawSketch,
    required this.onRunOcr,
    required this.onInsertWikiLink,
    required this.onShowCodeInsertDialog,
    required this.onToggleCodeBlock,
    this.onToggleFocusMode,
  });

  final quill.QuillController controller;
  final FocusNode editorFocusNode;
  final VoidCallback onAddChecklist;
  final VoidCallback? onShowAllChecklists;
  final VoidCallback? onHideAllChecklists;
  final VoidCallback onPickGalleryImage;
  final VoidCallback onTakePhoto;
  final VoidCallback onDrawSketch;
  final VoidCallback onRunOcr;
  final VoidCallback onInsertWikiLink;
  final VoidCallback onShowCodeInsertDialog;
  final VoidCallback onToggleCodeBlock;
  final VoidCallback? onToggleFocusMode;

  @override
  State<KineticEditorToolbar> createState() => _KineticEditorToolbarState();
}

class _KineticEditorToolbarState extends State<KineticEditorToolbar> {
  EditorListStyle _lastListStyle = EditorListStyle.solidDisc;

  void _refocusEditor() {
    if (!widget.editorFocusNode.hasFocus) {
      widget.editorFocusNode.requestFocus();
    }
  }

  void _toggleInlineAttribute(quill.Attribute<dynamic> attr, bool isActive) {
    widget.controller.formatSelection(
      isActive ? quill.Attribute.clone(attr, null) : attr,
    );
    _refocusEditor();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;

    return TextFieldTapRegion(
      child: Container(
        decoration: BoxDecoration(
          color: colorScheme.surface,
          border: Border(
            top: BorderSide(color: colorScheme.outlineVariant),
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: isDark ? 0.25 : 0.05),
              blurRadius: 6,
              offset: const Offset(0, -2),
            ),
          ],
        ),
        child: SafeArea(
          top: false,
          child: ListenableBuilder(
            listenable: widget.controller,
            builder: (context, _) {
              final style = widget.controller.getSelectionStyle();
              final attrs = style.attributes;

              final isBold = attrs.containsKey(quill.Attribute.bold.key);
              final isItalic = attrs.containsKey(quill.Attribute.italic.key);
              final isUnderline =
                  attrs.containsKey(quill.Attribute.underline.key);
              final isStrike =
                  attrs.containsKey(quill.Attribute.strikeThrough.key);
              final isInlineCode =
                  attrs.containsKey(quill.Attribute.inlineCode.key);
              final isQuote =
                  attrs.containsKey(quill.Attribute.blockQuote.key);
              final isCodeBlock =
                  attrs.containsKey(quill.Attribute.codeBlock.key);

              final activeColor =
                  parseQuillColor(attrs[quill.Attribute.color.key]?.value);
              final activeHighlight =
                  parseQuillColor(attrs[quill.Attribute.background.key]?.value);

              final headerLevel =
                  attrs[quill.Attribute.header.key]?.value as int?;
              final activeSizeVal =
                  attrs[quill.Attribute.size.key]?.value?.toString();
              final activeLineHeight =
                  attrs[quill.Attribute.lineHeight.key]?.value;
              final activeAlignVal =
                  attrs[quill.Attribute.align.key]?.value?.toString();

              final listAttrVal =
                  attrs[quill.Attribute.list.key]?.value?.toString();
              final activeListStyle = EditorListStyle.fromDeltaValue(listAttrVal);
              if (activeListStyle != null) {
                _lastListStyle = activeListStyle;
              }
              final currentIndent =
                  EditorFormattingHelper.currentIndentLevel(widget.controller);

              return Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (activeListStyle != null)
                    _ContextualListBar(
                      activeStyle: activeListStyle,
                      indentLevel: currentIndent,
                      onOutdent: () {
                        EditorFormattingHelper.indentSelection(
                          widget.controller,
                          false,
                        );
                        _refocusEditor();
                      },
                      onIndent: () {
                        EditorFormattingHelper.indentSelection(
                          widget.controller,
                          true,
                        );
                        _refocusEditor();
                      },
                      onSwitchToBullet: () {
                        setState(() {
                          _lastListStyle = EditorListStyle.solidDisc;
                        });
                        EditorFormattingHelper.applyListStyle(
                          widget.controller,
                          EditorListStyle.solidDisc,
                        );
                        _refocusEditor();
                      },
                      onSwitchToNumbered: () {
                        setState(() {
                          _lastListStyle = EditorListStyle.numbered;
                        });
                        EditorFormattingHelper.applyListStyle(
                          widget.controller,
                          EditorListStyle.numbered,
                        );
                        _refocusEditor();
                      },
                    ),
                  Padding(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      physics: const BouncingScrollPhysics(),
                      child: Row(
                        children: [
                      // 1. History (Undo / Redo)
                      _ToolbarGroup(
                        children: [
                          _ToolbarIconButton(
                            icon: Icons.undo_rounded,
                            tooltip: 'Undo',
                            enabled: widget.controller.hasUndo,
                            onPressed: () {
                              widget.controller.undo();
                              _refocusEditor();
                            },
                          ),
                          _ToolbarIconButton(
                            icon: Icons.redo_rounded,
                            tooltip: 'Redo',
                            enabled: widget.controller.hasRedo,
                            onPressed: () {
                              widget.controller.redo();
                              _refocusEditor();
                            },
                          ),
                        ],
                      ),

                      // 2. Core Text & Colors (most frequently used)
                      _ToolbarGroup(
                        children: [
                          _ToolbarIconButton(
                            icon: Icons.format_bold_rounded,
                            tooltip: 'Bold',
                            isActive: isBold,
                            onPressed: () => _toggleInlineAttribute(
                              quill.Attribute.bold,
                              isBold,
                            ),
                          ),
                          _ToolbarIconButton(
                            icon: Icons.format_italic_rounded,
                            tooltip: 'Italic',
                            isActive: isItalic,
                            onPressed: () => _toggleInlineAttribute(
                              quill.Attribute.italic,
                              isItalic,
                            ),
                          ),
                          _ColorIndicatorButton(
                            icon: Icons.format_color_text_rounded,
                            tooltip: 'Text Color',
                            indicatorColor: activeColor ?? colorScheme.onSurface,
                            hasCustomColor: activeColor != null,
                            onPressed: () async {
                              final savedSelection = widget.controller.selection;
                              await showEditorColorPickerSheet(
                                context: context,
                                isHighlight: false,
                                currentColor: activeColor,
                                onColorSelected: (c) {
                                  widget.controller.updateSelection(
                                    savedSelection,
                                    quill.ChangeSource.local,
                                  );
                                  EditorFormattingHelper.applyTextColor(
                                    widget.controller,
                                    c,
                                  );
                                  _refocusEditor();
                                },
                              );
                            },
                          ),
                          _ColorIndicatorButton(
                            icon: Icons.border_color_rounded,
                            tooltip: 'Highlight Color',
                            indicatorColor:
                                activeHighlight ?? const Color(0x88FDE047),
                            hasCustomColor: activeHighlight != null,
                            onPressed: () async {
                              final savedSelection = widget.controller.selection;
                              await showEditorColorPickerSheet(
                                context: context,
                                isHighlight: true,
                                currentColor: activeHighlight,
                                onColorSelected: (c) {
                                  widget.controller.updateSelection(
                                    savedSelection,
                                    quill.ChangeSource.local,
                                  );
                                  EditorFormattingHelper.applyHighlightColor(
                                    widget.controller,
                                    c,
                                  );
                                  _refocusEditor();
                                },
                              );
                            },
                          ),
                        ],
                      ),

                      // 3. Headings, Lists & Progressive Checklist (immediately accessible)
                      _ToolbarGroup(
                        children: [
                          _HeadingMenuButton(
                            currentLevel: headerLevel,
                            onSelected: (level) {
                              if (level == null || level == headerLevel) {
                                widget.controller.formatSelection(
                                  quill.Attribute.header,
                                );
                              } else {
                                widget.controller.formatSelection(
                                  quill.HeaderAttribute(level: level),
                                );
                              }
                              _refocusEditor();
                            },
                          ),
                          _ListStyleSplitButton(
                            activeStyle: activeListStyle,
                            lastSelectedStyle: _lastListStyle,
                            canOutdent: currentIndent > 0,
                            onQuickToggle: () {
                              EditorFormattingHelper.applyListStyle(
                                widget.controller,
                                activeListStyle ?? _lastListStyle,
                              );
                              _refocusEditor();
                            },
                            onStyleSelected: (selected) {
                              setState(() => _lastListStyle = selected);
                              EditorFormattingHelper.applyListStyle(
                                widget.controller,
                                selected,
                              );
                              _refocusEditor();
                            },
                            onIndent: () {
                              EditorFormattingHelper.indentSelection(
                                widget.controller,
                                true,
                              );
                              _refocusEditor();
                            },
                            onOutdent: () {
                              EditorFormattingHelper.indentSelection(
                                widget.controller,
                                false,
                              );
                              _refocusEditor();
                            },
                          ),
                          _ChecklistSplitButton(
                            onAddChecklist: widget.onAddChecklist,
                            onShowAllChecklists: widget.onShowAllChecklists,
                            onHideAllChecklists: widget.onHideAllChecklists,
                          ),
                        ],
                      ),

                      // 4. Extended Inline & Typography (Underline, Strike, Size, Line Spacing)
                      _ToolbarGroup(
                        children: [
                          _ToolbarIconButton(
                            icon: Icons.format_underline_rounded,
                            tooltip: 'Underline',
                            isActive: isUnderline,
                            onPressed: () => _toggleInlineAttribute(
                              quill.Attribute.underline,
                              isUnderline,
                            ),
                          ),
                          _ToolbarIconButton(
                            icon: Icons.format_strikethrough_rounded,
                            tooltip: 'Strikethrough',
                            isActive: isStrike,
                            onPressed: () => _toggleInlineAttribute(
                              quill.Attribute.strikeThrough,
                              isStrike,
                            ),
                          ),
                          _FontSizeMenuButton(
                            currentSize: activeSizeVal,
                            onSelected: (sizeStr) {
                              EditorFormattingHelper.setFontSize(
                                widget.controller,
                                sizeStr,
                              );
                              _refocusEditor();
                            },
                          ),
                          _LineSpacingMenuButton(
                            currentLineHeight: activeLineHeight is num
                                ? activeLineHeight.toDouble()
                                : null,
                            onSelected: (attr) {
                              EditorFormattingHelper.setLineSpacing(
                                widget.controller,
                                attr,
                              );
                              _refocusEditor();
                            },
                          ),
                        ],
                      ),

                      // 5. Paragraph & Blocks (Align, Indent, Quote, Divider, Code)
                      _ToolbarGroup(
                        children: [
                          _AlignmentMenuButton(
                            currentAlign: activeAlignVal,
                            onSelected: (attr) {
                              EditorFormattingHelper.setAlignment(
                                widget.controller,
                                attr,
                              );
                              _refocusEditor();
                            },
                          ),
                          _ToolbarIconButton(
                            icon: Icons.format_indent_decrease_rounded,
                            tooltip: 'Decrease Indent',
                            onPressed: () {
                              EditorFormattingHelper.indentSelection(
                                widget.controller,
                                false,
                              );
                              _refocusEditor();
                            },
                          ),
                          _ToolbarIconButton(
                            icon: Icons.format_indent_increase_rounded,
                            tooltip: 'Increase Indent',
                            onPressed: () {
                              EditorFormattingHelper.indentSelection(
                                widget.controller,
                                true,
                              );
                              _refocusEditor();
                            },
                          ),
                          _ToolbarIconButton(
                            icon: Icons.format_quote_rounded,
                            tooltip: 'Blockquote',
                            isActive: isQuote,
                            onPressed: () {
                              EditorFormattingHelper.toggleBlockquote(
                                widget.controller,
                              );
                              _refocusEditor();
                            },
                          ),
                          _ToolbarIconButton(
                            icon: Icons.horizontal_rule_rounded,
                            tooltip: 'Insert Horizontal Divider',
                            onPressed: () {
                              EditorFormattingHelper.insertHorizontalDivider(
                                widget.controller,
                              );
                              _refocusEditor();
                            },
                          ),
                          _CodeMenuButton(
                            isInlineCode: isInlineCode,
                            isCodeBlock: isCodeBlock,
                            onToggleInlineCode: () => _toggleInlineAttribute(
                              quill.Attribute.inlineCode,
                              isInlineCode,
                            ),
                            onToggleCodeBlock: () {
                              widget.onToggleCodeBlock();
                              _refocusEditor();
                            },
                            onInsertCodeSnippet: widget.onShowCodeInsertDialog,
                          ),
                          _ToolbarIconButton(
                            icon: Icons.format_clear_rounded,
                            tooltip: 'Clear Formatting',
                            onPressed: () {
                              EditorFormattingHelper.clearFormatting(
                                widget.controller,
                              );
                              _refocusEditor();
                            },
                          ),
                        ],
                      ),

                      // 6. Media, OCR, Wiki-Links & Focus Mode
                      _ToolbarGroup(
                        isLast: true,
                        children: [
                          _MediaMenuButton(
                            onGallery: widget.onPickGalleryImage,
                            onCamera: widget.onTakePhoto,
                            onSketch: widget.onDrawSketch,
                            onOcr: widget.onRunOcr,
                          ),
                          _ToolbarIconButton(
                            icon: Icons.link_rounded,
                            tooltip: 'Insert [[Wiki-Link]]',
                            onPressed: widget.onInsertWikiLink,
                          ),
                          if (widget.onToggleFocusMode != null)
                            _ToolbarIconButton(
                              icon: Icons.center_focus_strong_outlined,
                              tooltip: 'Focus Mode',
                              onPressed: widget.onToggleFocusMode!,
                            ),
                        ],
                      ),
                        ],
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

class _ToolbarGroup extends StatelessWidget {
  const _ToolbarGroup({required this.children, this.isLast = false});

  final List<Widget> children;
  final bool isLast;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 2),
          decoration: BoxDecoration(
            color: colorScheme.surfaceContainerLow,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: colorScheme.outlineVariant.withValues(alpha: 0.45),
            ),
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: children),
        ),
        if (!isLast) const SizedBox(width: 6),
      ],
    );
  }
}

class _ToolbarIconButton extends StatelessWidget {
  const _ToolbarIconButton({
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    this.isActive = false,
    this.enabled = true,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onPressed;
  final bool isActive;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final fgColor = !enabled
        ? colorScheme.onSurface.withValues(alpha: 0.3)
        : (isActive ? colorScheme.primary : colorScheme.onSurface);

    return Tooltip(
      message: tooltip,
      child: Material(
        color: isActive ? colorScheme.primaryContainer : Colors.transparent,
        borderRadius: BorderRadius.circular(8),
        child: InkWell(
          onTap: enabled ? onPressed : null,
          borderRadius: BorderRadius.circular(8),
          child: SizedBox(
            width: 34,
            height: 34,
            child: Icon(icon, size: 19, color: fgColor),
          ),
        ),
      ),
    );
  }
}

class _ColorIndicatorButton extends StatelessWidget {
  const _ColorIndicatorButton({
    required this.icon,
    required this.tooltip,
    required this.indicatorColor,
    required this.hasCustomColor,
    required this.onPressed,
  });

  final IconData icon;
  final String tooltip;
  final Color indicatorColor;
  final bool hasCustomColor;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Tooltip(
      message: tooltip,
      child: Material(
        color: hasCustomColor
            ? colorScheme.primaryContainer.withValues(alpha: 0.5)
            : Colors.transparent,
        borderRadius: BorderRadius.circular(8),
        child: InkWell(
          onTap: onPressed,
          borderRadius: BorderRadius.circular(8),
          child: SizedBox(
            width: 36,
            height: 34,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(icon, size: 17, color: colorScheme.onSurface),
                const SizedBox(height: 1),
                Container(
                  width: 18,
                  height: 3.5,
                  decoration: BoxDecoration(
                    color: indicatorColor,
                    borderRadius: BorderRadius.circular(2),
                    border: Border.all(
                      color: colorScheme.outline.withValues(alpha: 0.4),
                      width: 0.5,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _HeadingMenuButton extends StatelessWidget {
  const _HeadingMenuButton({
    required this.currentLevel,
    required this.onSelected,
  });

  final int? currentLevel;
  final ValueChanged<int?> onSelected;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final label = currentLevel != null ? 'H$currentLevel' : 'Aa';
    final isActive = currentLevel != null;

    return Tooltip(
      message: 'Heading Style',
      child: PopupMenuButton<int>(
        tooltip: '',
        constraints: _responsiveMenuConstraints(context),
        onSelected: (val) => onSelected(val == 0 ? null : val),
        itemBuilder: (ctx) => [
          _headingItem(0, 'Body', 'Normal Text', currentLevel == null, colorScheme),
          _headingItem(1, 'H1', 'Heading 1', currentLevel == 1, colorScheme),
          _headingItem(2, 'H2', 'Heading 2', currentLevel == 2, colorScheme),
          _headingItem(3, 'H3', 'Heading 3', currentLevel == 3, colorScheme),
          _headingItem(4, 'H4', 'Heading 4', currentLevel == 4, colorScheme),
        ],
        child: Container(
          height: 34,
          padding: const EdgeInsets.symmetric(horizontal: 8),
          decoration: BoxDecoration(
            color: isActive ? colorScheme.primaryContainer : Colors.transparent,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                label,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.bold,
                  color: isActive ? colorScheme.primary : colorScheme.onSurface,
                ),
              ),
              Icon(
                Icons.arrow_drop_down,
                size: 16,
                color: isActive ? colorScheme.primary : colorScheme.onSurface,
              ),
            ],
          ),
        ),
      ),
    );
  }

  PopupMenuItem<int> _headingItem(
    int val,
    String badge,
    String title,
    bool selected,
    ColorScheme colorScheme,
  ) {
    return PopupMenuItem<int>(
      value: val,
      child: Row(
        children: [
          SizedBox(
            width: 38,
            child: Text(
              badge,
              style: TextStyle(
                fontWeight: FontWeight.bold,
                color: selected ? colorScheme.primary : colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          Expanded(
            child: Text(
              title,
              style: TextStyle(
                fontWeight: selected ? FontWeight.bold : FontWeight.normal,
                color: selected ? colorScheme.primary : colorScheme.onSurface,
              ),
            ),
          ),
          if (selected) Icon(Icons.check, size: 18, color: colorScheme.primary),
        ],
      ),
    );
  }
}

class _FontSizeMenuButton extends StatelessWidget {
  const _FontSizeMenuButton({
    required this.currentSize,
    required this.onSelected,
  });

  final String? currentSize;
  final ValueChanged<String?> onSelected;

  static const List<String> _sizes = [
    '12',
    '14',
    '16',
    '18',
    '20',
    '24',
    '28',
    '32',
  ];

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final display = currentSize ?? '16';
    final isCustom = currentSize != null;

    return Tooltip(
      message: 'Font Size',
      child: PopupMenuButton<String>(
        tooltip: '',
        constraints: _responsiveMenuConstraints(context),
        onSelected: (val) => onSelected(val == 'default' ? null : val),
        itemBuilder: (ctx) => [
          PopupMenuItem<String>(
            value: 'default',
            child: Row(
              children: [
                const Expanded(
                  child: Text(
                    'Default (16 pt)',
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                if (currentSize == null)
                  Icon(Icons.check, size: 18, color: colorScheme.primary),
              ],
            ),
          ),
          const PopupMenuDivider(),
          ..._sizes.map((s) {
            final selected = currentSize == s;
            return PopupMenuItem<String>(
              value: s,
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      '$s pt',
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontWeight:
                            selected ? FontWeight.bold : FontWeight.normal,
                        color: selected ? colorScheme.primary : null,
                      ),
                    ),
                  ),
                  if (selected)
                    Icon(Icons.check, size: 18, color: colorScheme.primary),
                ],
              ),
            );
          }),
        ],
        child: Container(
          height: 34,
          padding: const EdgeInsets.symmetric(horizontal: 6),
          decoration: BoxDecoration(
            color: isCustom ? colorScheme.primaryContainer : Colors.transparent,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.format_size_rounded,
                size: 16,
                color: isCustom ? colorScheme.primary : colorScheme.onSurface,
              ),
              const SizedBox(width: 2),
              Text(
                display,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: isCustom ? colorScheme.primary : colorScheme.onSurface,
                ),
              ),
              Icon(
                Icons.arrow_drop_down,
                size: 15,
                color: isCustom ? colorScheme.primary : colorScheme.onSurface,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _LineSpacingMenuButton extends StatelessWidget {
  const _LineSpacingMenuButton({
    required this.currentLineHeight,
    required this.onSelected,
  });

  final double? currentLineHeight;
  final ValueChanged<quill.Attribute<double?>?> onSelected;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final isCustom = currentLineHeight != null;

    final options = <({String label, quill.Attribute<double?> attr, double val})>[
      (
        label: '1.0 Compact',
        attr: quill.LineHeightAttribute.lineHeightNormal,
        val: 1.0,
      ),
      (
        label: '1.15 Standard',
        attr: quill.LineHeightAttribute.lineHeightTight,
        val: 1.15,
      ),
      (
        label: '1.5 Relaxed',
        attr: quill.LineHeightAttribute.lineHeightOneAndHalf,
        val: 1.5,
      ),
      (
        label: '2.0 Double',
        attr: quill.LineHeightAttribute.lineHeightDouble,
        val: 2.0,
      ),
    ];

    return Tooltip(
      message: 'Line Spacing',
      child: PopupMenuButton<String>(
        tooltip: '',
        constraints: _responsiveMenuConstraints(context),
        onSelected: (val) {
          if (val == 'reset') {
            onSelected(null);
            return;
          }
          final match = options.firstWhere((o) => o.val.toString() == val);
          onSelected(match.attr);
        },
        itemBuilder: (ctx) => [
          PopupMenuItem<String>(
            value: 'reset',
            child: Row(
              children: [
                const Expanded(
                  child: Text(
                    'Default Spacing',
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                if (currentLineHeight == null)
                  Icon(Icons.check, size: 18, color: colorScheme.primary),
              ],
            ),
          ),
          const PopupMenuDivider(),
          ...options.map((opt) {
            final selected = currentLineHeight != null &&
                (currentLineHeight! - opt.val).abs() < 0.01;
            return PopupMenuItem<String>(
              value: opt.val.toString(),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      opt.label,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontWeight:
                            selected ? FontWeight.bold : FontWeight.normal,
                        color: selected ? colorScheme.primary : null,
                      ),
                    ),
                  ),
                  if (selected)
                    Icon(Icons.check, size: 18, color: colorScheme.primary),
                ],
              ),
            );
          }),
        ],
        child: Container(
          height: 34,
          padding: const EdgeInsets.symmetric(horizontal: 6),
          decoration: BoxDecoration(
            color: isCustom ? colorScheme.primaryContainer : Colors.transparent,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.format_line_spacing_rounded,
                size: 18,
                color: isCustom ? colorScheme.primary : colorScheme.onSurface,
              ),
              Icon(
                Icons.arrow_drop_down,
                size: 15,
                color: isCustom ? colorScheme.primary : colorScheme.onSurface,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ContextualListBar extends StatelessWidget {
  const _ContextualListBar({
    required this.activeStyle,
    required this.indentLevel,
    required this.onOutdent,
    required this.onIndent,
    required this.onSwitchToBullet,
    required this.onSwitchToNumbered,
  });

  final EditorListStyle activeStyle;
  final int indentLevel;
  final VoidCallback onOutdent;
  final VoidCallback onIndent;
  final VoidCallback onSwitchToBullet;
  final VoidCallback onSwitchToNumbered;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final canOutdent = indentLevel > 0;
    final canIndent = indentLevel < 5;

    return Container(
      padding: const EdgeInsets.fromLTRB(8, 5, 8, 4),
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerLow,
        border: Border(
          bottom: BorderSide(
            color: colorScheme.outlineVariant.withValues(alpha: 0.45),
          ),
        ),
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
              decoration: BoxDecoration(
                color: colorScheme.primaryContainer,
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(
                'Level ${indentLevel + 1}',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: colorScheme.primary,
                ),
              ),
            ),
            const SizedBox(width: 6),
            _ContextualActionChip(
              icon: Icons.format_indent_decrease_rounded,
              label: 'Outdent',
              tooltip: 'Outdent List Item',
              enabled: canOutdent,
              onPressed: onOutdent,
            ),
            const SizedBox(width: 6),
            _ContextualActionChip(
              icon: Icons.format_indent_increase_rounded,
              label: 'Indent',
              tooltip: 'Indent List Item',
              enabled: canIndent,
              onPressed: onIndent,
            ),
            const SizedBox(width: 8),
            _ContextualActionChip(
              icon: Icons.format_list_bulleted_rounded,
              label: 'Bullet',
              tooltip: 'Switch to Bullet List',
              isActive: activeStyle.isBullet,
              onPressed: activeStyle.isBullet ? null : onSwitchToBullet,
            ),
            const SizedBox(width: 6),
            _ContextualActionChip(
              icon: Icons.format_list_numbered_rounded,
              label: 'Numbered',
              tooltip: 'Switch to Numbered List',
              isActive: activeStyle.isOrdered,
              onPressed: activeStyle.isOrdered ? null : onSwitchToNumbered,
            ),
          ],
        ),
      ),
    );
  }
}

class _ContextualActionChip extends StatelessWidget {
  const _ContextualActionChip({
    required this.icon,
    required this.label,
    required this.tooltip,
    this.enabled = true,
    this.isActive = false,
    required this.onPressed,
  });

  final IconData icon;
  final String label;
  final String tooltip;
  final bool enabled;
  final bool isActive;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final fg = !enabled
        ? colorScheme.onSurface.withValues(alpha: 0.35)
        : (isActive ? colorScheme.primary : colorScheme.onSurface);
    final bg = isActive
        ? colorScheme.primaryContainer
        : colorScheme.surfaceContainerHighest.withValues(alpha: 0.7);

    return Tooltip(
      message: tooltip,
      child: Material(
        color: bg,
        borderRadius: BorderRadius.circular(8),
        child: InkWell(
          borderRadius: BorderRadius.circular(8),
          onTap: enabled ? onPressed : null,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 16, color: fg),
                const SizedBox(width: 4),
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: fg,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ListStyleSplitButton extends StatelessWidget {
  const _ListStyleSplitButton({
    required this.activeStyle,
    required this.lastSelectedStyle,
    required this.canOutdent,
    required this.onQuickToggle,
    required this.onStyleSelected,
    required this.onIndent,
    required this.onOutdent,
  });

  final EditorListStyle? activeStyle;
  final EditorListStyle lastSelectedStyle;
  final bool canOutdent;
  final VoidCallback onQuickToggle;
  final ValueChanged<EditorListStyle> onStyleSelected;
  final VoidCallback onIndent;
  final VoidCallback onOutdent;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final displayStyle = activeStyle ?? lastSelectedStyle;
    final isActive = activeStyle != null;

    return Container(
      height: 34,
      decoration: BoxDecoration(
        color: isActive ? colorScheme.primaryContainer : Colors.transparent,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Tooltip(
            message: 'Toggle ${displayStyle.label}',
            child: InkWell(
              onTap: onQuickToggle,
              borderRadius:
                  const BorderRadius.horizontal(left: Radius.circular(8)),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 7),
                height: 34,
                alignment: Alignment.center,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      displayStyle.isOrdered
                          ? Icons.format_list_numbered_rounded
                          : Icons.format_list_bulleted_rounded,
                      size: 18,
                      color:
                          isActive ? colorScheme.primary : colorScheme.onSurface,
                    ),
                    const SizedBox(width: 2),
                    Text(
                      displayStyle.previewMarker,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                        color: isActive
                            ? colorScheme.primary
                            : colorScheme.onSurface,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          Tooltip(
            message: 'Choose List Style',
            child: PopupMenuButton<String>(
              tooltip: '',
              constraints: _responsiveMenuConstraints(context),
              onSelected: (value) {
                if (value == 'indent') {
                  onIndent();
                  return;
                }
                if (value == 'outdent') {
                  onOutdent();
                  return;
                }
                final style = EditorListStyle.fromDeltaValue(value);
                if (style != null) {
                  onStyleSelected(style);
                }
              },
              itemBuilder: (ctx) => [
                ...EditorListStyle.values.map((style) {
                  final selected = activeStyle == style;
                  return PopupMenuItem<String>(
                    value: style.deltaValue,
                    child: Row(
                      children: [
                        SizedBox(
                          width: 28,
                          child: Text(
                            style.previewMarker,
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.bold,
                              color: selected
                                  ? colorScheme.primary
                                  : colorScheme.onSurface,
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            style.label,
                            style: TextStyle(
                              fontWeight: selected
                                  ? FontWeight.bold
                                  : FontWeight.normal,
                              color: selected ? colorScheme.primary : null,
                            ),
                          ),
                        ),
                        if (selected)
                          Icon(Icons.check, size: 18, color: colorScheme.primary),
                      ],
                    ),
                  );
                }),
                const PopupMenuDivider(),
                const PopupMenuItem<String>(
                  value: 'indent',
                  child: Row(
                    children: [
                      Icon(Icons.format_indent_increase_rounded, size: 19),
                      SizedBox(width: 10),
                      Expanded(child: Text('Indent Item (Sub-level)')),
                    ],
                  ),
                ),
                PopupMenuItem<String>(
                  value: 'outdent',
                  enabled: canOutdent,
                  child: const Row(
                    children: [
                      Icon(Icons.format_indent_decrease_rounded, size: 19),
                      SizedBox(width: 10),
                      Expanded(child: Text('Outdent Item')),
                    ],
                  ),
                ),
              ],
              child: SizedBox(
                width: 20,
                height: 34,
                child: Icon(
                  Icons.arrow_drop_down,
                  size: 16,
                  color:
                      isActive ? colorScheme.primary : colorScheme.onSurface,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ChecklistSplitButton extends StatelessWidget {
  const _ChecklistSplitButton({
    required this.onAddChecklist,
    this.onShowAllChecklists,
    this.onHideAllChecklists,
  });

  final VoidCallback onAddChecklist;
  final VoidCallback? onShowAllChecklists;
  final VoidCallback? onHideAllChecklists;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return Container(
      height: 34,
      decoration: BoxDecoration(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Tooltip(
            message: 'Add Checklist',
            child: InkWell(
              onTap: onAddChecklist,
              borderRadius:
                  const BorderRadius.horizontal(left: Radius.circular(8)),
              child: SizedBox(
                width: 32,
                height: 34,
                child: Icon(
                  Icons.checklist_rtl,
                  size: 19,
                  color: colorScheme.onSurface,
                ),
              ),
            ),
          ),
          Tooltip(
            message: 'Checklist Options',
            child: PopupMenuButton<String>(
              tooltip: '',
              constraints: _responsiveMenuConstraints(context),
              onSelected: (val) {
                switch (val) {
                  case 'add':
                    onAddChecklist();
                  case 'show_all':
                    onShowAllChecklists?.call();
                  case 'hide_all':
                    onHideAllChecklists?.call();
                }
              },
              itemBuilder: (ctx) => [
                const PopupMenuItem<String>(
                  value: 'add',
                  child: Row(
                    children: [
                      Icon(Icons.add_task_rounded, size: 19),
                      SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'Add Progressive Checklist at Cursor',
                          softWrap: true,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ),
                if (onShowAllChecklists != null)
                  const PopupMenuItem<String>(
                    value: 'show_all',
                    child: Row(
                      children: [
                        Icon(Icons.visibility_outlined, size: 19),
                        SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            'Show All Checklists',
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  ),
                if (onHideAllChecklists != null)
                  const PopupMenuItem<String>(
                    value: 'hide_all',
                    child: Row(
                      children: [
                        Icon(Icons.visibility_off_outlined, size: 19),
                        SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            'Hide All Checklists',
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
              child: SizedBox(
                width: 20,
                height: 34,
                child: Icon(
                  Icons.arrow_drop_down,
                  size: 16,
                  color: colorScheme.onSurface,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _AlignmentMenuButton extends StatelessWidget {
  const _AlignmentMenuButton({
    required this.currentAlign,
    required this.onSelected,
  });

  final String? currentAlign;
  final ValueChanged<quill.Attribute<String?>> onSelected;

  IconData _iconFor(String? align) {
    switch (align) {
      case 'center':
        return Icons.format_align_center_rounded;
      case 'right':
        return Icons.format_align_right_rounded;
      case 'justify':
        return Icons.format_align_justify_rounded;
      default:
        return Icons.format_align_left_rounded;
    }
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final isActive = currentAlign != null;

    return Tooltip(
      message: 'Text Alignment',
      child: PopupMenuButton<quill.Attribute<String?>>(
        tooltip: '',
        constraints: _responsiveMenuConstraints(context),
        onSelected: onSelected,
        itemBuilder: (ctx) => [
          _alignItem(
            quill.Attribute.leftAlignment,
            Icons.format_align_left_rounded,
            'Align Left',
            currentAlign == null || currentAlign == 'left',
            colorScheme,
          ),
          _alignItem(
            quill.Attribute.centerAlignment,
            Icons.format_align_center_rounded,
            'Align Center',
            currentAlign == 'center',
            colorScheme,
          ),
          _alignItem(
            quill.Attribute.rightAlignment,
            Icons.format_align_right_rounded,
            'Align Right',
            currentAlign == 'right',
            colorScheme,
          ),
          _alignItem(
            quill.Attribute.justifyAlignment,
            Icons.format_align_justify_rounded,
            'Justify',
            currentAlign == 'justify',
            colorScheme,
          ),
        ],
        child: Container(
          height: 34,
          padding: const EdgeInsets.symmetric(horizontal: 5),
          decoration: BoxDecoration(
            color: isActive ? colorScheme.primaryContainer : Colors.transparent,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                _iconFor(currentAlign),
                size: 18,
                color: isActive ? colorScheme.primary : colorScheme.onSurface,
              ),
              Icon(
                Icons.arrow_drop_down,
                size: 15,
                color: isActive ? colorScheme.primary : colorScheme.onSurface,
              ),
            ],
          ),
        ),
      ),
    );
  }

  PopupMenuItem<quill.Attribute<String?>> _alignItem(
    quill.Attribute<String?> attr,
    IconData icon,
    String label,
    bool selected,
    ColorScheme colorScheme,
  ) {
    return PopupMenuItem(
      value: attr,
      child: Row(
        children: [
          Icon(
            icon,
            size: 19,
            color: selected ? colorScheme.primary : colorScheme.onSurface,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              label,
              style: TextStyle(
                fontWeight: selected ? FontWeight.bold : FontWeight.normal,
                color: selected ? colorScheme.primary : null,
              ),
            ),
          ),
          if (selected) Icon(Icons.check, size: 18, color: colorScheme.primary),
        ],
      ),
    );
  }
}

class _CodeMenuButton extends StatelessWidget {
  const _CodeMenuButton({
    required this.isInlineCode,
    required this.isCodeBlock,
    required this.onToggleInlineCode,
    required this.onToggleCodeBlock,
    required this.onInsertCodeSnippet,
  });

  final bool isInlineCode;
  final bool isCodeBlock;
  final VoidCallback onToggleInlineCode;
  final VoidCallback onToggleCodeBlock;
  final VoidCallback onInsertCodeSnippet;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final isActive = isInlineCode || isCodeBlock;

    return Tooltip(
      message: 'Code Formatting',
      child: PopupMenuButton<String>(
        tooltip: '',
        constraints: _responsiveMenuConstraints(context),
        onSelected: (val) {
          switch (val) {
            case 'inline':
              onToggleInlineCode();
            case 'block':
              onToggleCodeBlock();
            case 'snippet':
              onInsertCodeSnippet();
          }
        },
        itemBuilder: (ctx) => [
          PopupMenuItem(
            value: 'inline',
            child: Row(
              children: [
                Icon(
                  Icons.data_object_rounded,
                  size: 19,
                  color: isInlineCode ? colorScheme.primary : null,
                ),
                const SizedBox(width: 10),
                const Expanded(child: Text('Inline Code')),
                if (isInlineCode)
                  Icon(Icons.check, size: 18, color: colorScheme.primary),
              ],
            ),
          ),
          PopupMenuItem(
            value: 'block',
            child: Row(
              children: [
                Icon(
                  Icons.code_rounded,
                  size: 19,
                  color: isCodeBlock ? colorScheme.primary : null,
                ),
                const SizedBox(width: 10),
                const Expanded(child: Text('Monospaced Code Block')),
                if (isCodeBlock)
                  Icon(Icons.check, size: 18, color: colorScheme.primary),
              ],
            ),
          ),
          const PopupMenuItem(
            value: 'snippet',
            child: Row(
              children: [
                Icon(Icons.terminal_rounded, size: 19),
                SizedBox(width: 10),
                Expanded(child: Text('Insert Code Snippet...')),
              ],
            ),
          ),
        ],
        child: Container(
          height: 34,
          padding: const EdgeInsets.symmetric(horizontal: 5),
          decoration: BoxDecoration(
            color: isActive ? colorScheme.primaryContainer : Colors.transparent,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.code_rounded,
                size: 18,
                color: isActive ? colorScheme.primary : colorScheme.onSurface,
              ),
              Icon(
                Icons.arrow_drop_down,
                size: 15,
                color: isActive ? colorScheme.primary : colorScheme.onSurface,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MediaMenuButton extends StatelessWidget {
  const _MediaMenuButton({
    required this.onGallery,
    required this.onCamera,
    required this.onSketch,
    required this.onOcr,
  });

  final VoidCallback onGallery;
  final VoidCallback onCamera;
  final VoidCallback onSketch;
  final VoidCallback onOcr;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Tooltip(
      message: 'Insert Media, Sketch & OCR',
      child: PopupMenuButton<String>(
        tooltip: '',
        constraints: _responsiveMenuConstraints(context),
        onSelected: (val) {
          switch (val) {
            case 'gallery':
              onGallery();
            case 'camera':
              onCamera();
            case 'sketch':
              onSketch();
            case 'ocr':
              onOcr();
          }
        },
        itemBuilder: (ctx) => const [
          PopupMenuItem(
            value: 'gallery',
            child: Row(
              children: [
                Icon(Icons.add_photo_alternate_outlined, size: 19),
                SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Insert Image from Gallery',
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ),
          PopupMenuItem(
            value: 'camera',
            child: Row(
              children: [
                Icon(Icons.camera_alt_outlined, size: 19),
                SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Take Photo',
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ),
          PopupMenuItem(
            value: 'sketch',
            child: Row(
              children: [
                Icon(Icons.brush_outlined, size: 19),
                SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Draw Sketch',
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ),
          PopupMenuItem(
            value: 'ocr',
            child: Row(
              children: [
                Icon(Icons.document_scanner_outlined, size: 19),
                SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Extract Text (OCR)',
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ),
        ],
        child: Container(
          height: 34,
          padding: const EdgeInsets.symmetric(horizontal: 6),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.add_circle_outline_rounded,
                size: 19,
                color: colorScheme.primary,
              ),
              Icon(
                Icons.arrow_drop_down,
                size: 15,
                color: colorScheme.primary,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
