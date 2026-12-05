import 'package:flutter/material.dart';
import 'package:flutter_quill/flutter_quill.dart' as quill;

import 'package:kinetic_notes/models/checklist_item.dart';
import 'package:kinetic_notes/providers/checklist_provider.dart';
import 'package:kinetic_notes/widgets/checklist_widget.dart';
import 'package:kinetic_notes/widgets/editor/platform_image_web.dart'
    if (dart.library.io) 'package:kinetic_notes/widgets/editor/platform_image_io.dart';

/// Embed key for document-positioned Progressive Checklist containers.
const String kProgressiveChecklistEmbedType = 'progressive-checklist';

/// Finds the document offset of the progressive checklist embed matching [groupId].
int? findChecklistEmbedOffset(quill.Document doc, String groupId) {
  var offset = 0;
  for (final op in doc.toDelta().toList()) {
    if (op.data is Map) {
      final map = op.data as Map;
      if (map.containsKey(kProgressiveChecklistEmbedType)) {
        final raw = map[kProgressiveChecklistEmbedType]?.toString() ?? '';
        final group = ChecklistGroup.fromJsonString(raw);
        if (group.id == groupId) {
          return offset;
        }
      }
      offset += 1;
    } else {
      offset += op.length ?? 0;
    }
  }
  return null;
}

/// Embed builder for the original bordered Progressive Checklist container.
class ProgressiveChecklistEmbedBuilder extends quill.EmbedBuilder {
  ProgressiveChecklistEmbedBuilder({
    required this.controllers,
    required this.containerKeys,
    this.onDocumentChanged,
  });

  final Map<String, EmbeddedChecklistController> controllers;
  final Map<String, GlobalKey> containerKeys;
  final VoidCallback? onDocumentChanged;

  @override
  String get key => kProgressiveChecklistEmbedType;

  @override
  bool get expanded => true;

  @override
  String toPlainText(quill.Embed node) {
    final raw = node.value.data?.toString() ?? '';
    final group = ChecklistGroup.fromJsonString(raw);
    if (group.items.isEmpty) return '\n';
    final buffer = StringBuffer();
    for (final item in group.items) {
      buffer.write('${item.text} ');
      if (item.comment.isNotEmpty) {
        buffer.write('${item.comment} ');
      }
    }
    return '\n${buffer.toString().trim()}\n';
  }

  EmbeddedChecklistController _controllerFor(
    ChecklistGroup group,
    quill.QuillController quillController,
  ) {
    final existing = controllers[group.id];
    if (existing != null) {
      existing.onGroupChanged = (updated) =>
          _syncGroupToDocument(quillController, updated);
      return existing;
    }
    final created = EmbeddedChecklistController(
      initialGroup: group,
      onGroupChanged: (updated) =>
          _syncGroupToDocument(quillController, updated),
    );
    controllers[group.id] = created;
    return created;
  }

  void _syncGroupToDocument(
    quill.QuillController quillController,
    ChecklistGroup updatedGroup,
  ) {
    final embedOffset =
        findChecklistEmbedOffset(quillController.document, updatedGroup.id);
    if (embedOffset == null) return;

    final newEmbed = quill.BlockEmbed(
      kProgressiveChecklistEmbedType,
      updatedGroup.toJsonString(),
    );
    quillController.replaceText(
      embedOffset,
      1,
      newEmbed,
      null,
      ignoreFocus: true,
    );
    onDocumentChanged?.call();
  }

  void _removeGroupFromDocument(
    quill.QuillController quillController,
    String groupId,
  ) {
    final embedOffset =
        findChecklistEmbedOffset(quillController.document, groupId);
    if (embedOffset == null) return;

    final plain = quillController.document.toPlainText();
    final hasTrailingNewline =
        embedOffset + 1 < plain.length - 1 && plain[embedOffset + 1] == '\n';
    final deleteLen = hasTrailingNewline ? 2 : 1;

    quillController.replaceText(
      embedOffset,
      deleteLen,
      '',
      TextSelection.collapsed(offset: embedOffset),
    );
    controllers.remove(groupId)?.dispose();
    containerKeys.remove(groupId);
    onDocumentChanged?.call();
  }

  @override
  Widget build(BuildContext context, quill.EmbedContext embedContext) {
    final raw = embedContext.node.value.data?.toString() ?? '';
    final group = ChecklistGroup.fromJsonString(raw);
    final controller = _controllerFor(group, embedContext.controller);

    return _EmbeddedChecklistHost(
      key: ValueKey('checklist_embed_${group.id}'),
      group: group,
      controller: controller,
      containerKeys: containerKeys,
      readOnly: embedContext.readOnly,
      onChanged: onDocumentChanged,
      onRemoveGroup: embedContext.readOnly
          ? null
          : () => _removeGroupFromDocument(embedContext.controller, group.id),
    );
  }
}

class _EmbeddedChecklistHost extends StatefulWidget {
  const _EmbeddedChecklistHost({
    super.key,
    required this.group,
    required this.controller,
    required this.containerKeys,
    required this.readOnly,
    this.onChanged,
    this.onRemoveGroup,
  });

  final ChecklistGroup group;
  final EmbeddedChecklistController controller;
  final Map<String, GlobalKey> containerKeys;
  final bool readOnly;
  final VoidCallback? onChanged;
  final VoidCallback? onRemoveGroup;

  @override
  State<_EmbeddedChecklistHost> createState() => _EmbeddedChecklistHostState();
}

class _EmbeddedChecklistHostState extends State<_EmbeddedChecklistHost> {
  final GlobalKey _containerKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    widget.containerKeys[widget.group.id] = _containerKey;
  }

  @override
  void didUpdateWidget(covariant _EmbeddedChecklistHost oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.group.id != widget.group.id) {
      if (widget.containerKeys[oldWidget.group.id] == _containerKey) {
        widget.containerKeys.remove(oldWidget.group.id);
      }
      widget.containerKeys[widget.group.id] = _containerKey;
    }
    widget.controller.syncFromGroup(widget.group);
  }

  @override
  void dispose() {
    if (widget.containerKeys[widget.group.id] == _containerKey) {
      widget.containerKeys.remove(widget.group.id);
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        return KeyedSubtree(
          key: _containerKey,
          child: ProgressiveChecklistContainer(
            controller: widget.controller,
            title: widget.controller.title,
            isVisible: widget.controller.isVisible,
            onToggleVisibility: widget.controller.toggleVisibility,
            onChanged: widget.onChanged,
            onRemoveGroup: widget.onRemoveGroup,
          ),
        );
      },
    );
  }
}

/// Embed builder for horizontal dividers (`{"insert": {"divider": "hr"}}`).
class HorizontalRuleEmbedBuilder extends quill.EmbedBuilder {
  const HorizontalRuleEmbedBuilder();

  @override
  String get key => 'divider';

  @override
  bool get expanded => true;

  @override
  String toPlainText(quill.Embed node) => '\n---\n';

  @override
  Widget build(BuildContext context, quill.EmbedContext embedContext) {
    final colorScheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Row(
        children: [
          Expanded(
            child: Divider(
              thickness: 1.5,
              height: 1.5,
              color: colorScheme.outlineVariant,
            ),
          ),
        ],
      ),
    );
  }
}

/// Cross-platform embed builder for images and freehand sketches.
class NoteImageEmbedBuilder extends quill.EmbedBuilder {
  const NoteImageEmbedBuilder();

  @override
  String get key => quill.BlockEmbed.imageType;

  @override
  bool get expanded => true;

  @override
  String toPlainText(quill.Embed node) => ' [Image] ';

  @override
  Widget build(BuildContext context, quill.EmbedContext embedContext) {
    final source = embedContext.node.value.data?.toString() ?? '';
    final colorScheme = Theme.of(context).colorScheme;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: GestureDetector(
        onTap: () => _showImagePreview(context, source),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: Container(
            constraints: const BoxConstraints(maxHeight: 340),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: colorScheme.outlineVariant.withValues(alpha: 0.6),
              ),
            ),
            child: buildPlatformImage(source, fit: BoxFit.contain),
          ),
        ),
      ),
    );
  }

  void _showImagePreview(BuildContext context, String source) {
    showDialog<void>(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.black,
        insetPadding: const EdgeInsets.all(16),
        child: Stack(
          children: [
            InteractiveViewer(
              child: Center(
                child: buildPlatformImage(source, fit: BoxFit.contain),
              ),
            ),
            Positioned(
              top: 8,
              right: 8,
              child: IconButton.filledTonal(
                icon: const Icon(Icons.close),
                onPressed: () => Navigator.of(ctx).pop(),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Graceful fallback for any unrecognized embed types in legacy or imported notes.
class FallbackEmbedBuilder extends quill.EmbedBuilder {
  const FallbackEmbedBuilder();

  @override
  String get key => 'unknown';

  @override
  bool get expanded => false;

  @override
  Widget build(BuildContext context, quill.EmbedContext embedContext) {
    final colorScheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        '[${embedContext.node.value.type}]',
        style: TextStyle(
          fontSize: 12,
          color: colorScheme.onSurfaceVariant,
        ),
      ),
    );
  }
}
