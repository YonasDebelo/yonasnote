import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:kinetic_notes/providers/note_provider.dart';

/// Selected target returned by [WikiLinkPickerModal].
class WikiLinkSelection {
  const WikiLinkSelection({
    this.noteId,
    required this.title,
  });

  /// Stable ID of the target note, or `null` when creating a new note from
  /// the search query.
  final String? noteId;

  /// Display title placed inside `[[...]]`.
  final String title;
}

/// Bottom sheet dialog for picking a target note to create a [[Wiki-Link]].
class WikiLinkPickerModal extends StatefulWidget {
  final ValueChanged<WikiLinkSelection> onNoteSelected;
  final String? excludeNoteId;

  const WikiLinkPickerModal({
    super.key,
    required this.onNoteSelected,
    this.excludeNoteId,
  });

  static Future<WikiLinkSelection?> show(
    BuildContext context, {
    String? excludeNoteId,
  }) {
    return showModalBottomSheet<WikiLinkSelection>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => WikiLinkPickerModal(
        excludeNoteId: excludeNoteId,
        onNoteSelected: (selection) => Navigator.of(ctx).pop(selection),
      ),
    );
  }

  @override
  State<WikiLinkPickerModal> createState() => _WikiLinkPickerModalState();
}

class _WikiLinkPickerModalState extends State<WikiLinkPickerModal> {
  final TextEditingController _searchController = TextEditingController();
  String _filter = '';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final allNotes = context.watch<NoteProvider>().allNotes;

    final filtered = allNotes.where((n) {
      if (widget.excludeNoteId != null && n.id == widget.excludeNoteId) {
        return false;
      }
      if (_filter.isEmpty) return true;
      return n.title.toLowerCase().contains(_filter.toLowerCase());
    }).toList();

    return Container(
      height: MediaQuery.of(context).size.height * 0.65,
      padding: EdgeInsets.only(
        top: 16,
        left: 16,
        right: 16,
        bottom: MediaQuery.of(context).viewInsets.bottom + 16,
      ),
      decoration: BoxDecoration(
        color: colorScheme.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(Icons.link, color: colorScheme.primary),
              const SizedBox(width: 8),
              Text(
                'Insert Wiki-Link [[...]]',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
              const Spacer(),
              IconButton(
                icon: const Icon(Icons.close),
                onPressed: () => Navigator.of(context).pop(),
              ),
            ],
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _searchController,
            autofocus: true,
            style: TextStyle(color: theme.colorScheme.onSurface),
            decoration: InputDecoration(
              hintText: 'Search note title...',
              hintStyle: TextStyle(color: theme.colorScheme.onSurfaceVariant),
              prefixIcon: const Icon(Icons.search),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
              ),
              contentPadding: const EdgeInsets.symmetric(horizontal: 16),
            ),
            onChanged: (val) => setState(() => _filter = val),
          ),
          const SizedBox(height: 12),
          Expanded(
            child: filtered.isEmpty
                ? Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.note_add_outlined,
                            size: 40, color: Colors.grey),
                        const SizedBox(height: 8),
                        Text(
                          _filter.isNotEmpty
                              ? 'No matching notes found.\nTap below to link to "$_filter" (creates new note)'
                              : 'No notes available',
                          textAlign: TextAlign.center,
                          style: theme.textTheme.bodySmall,
                        ),
                        if (_filter.isNotEmpty) ...[
                          const SizedBox(height: 12),
                          ElevatedButton.icon(
                            onPressed: () => widget.onNoteSelected(
                              WikiLinkSelection(title: _filter.trim()),
                            ),
                            icon: const Icon(Icons.add),
                            label: Text('Link to "[[${_filter.trim()}]]"'),
                          ),
                        ]
                      ],
                    ),
                  )
                : ListView.builder(
                    itemCount: filtered.length,
                    itemBuilder: (context, index) {
                      final note = filtered[index];
                      final displayTitle =
                          note.title.isEmpty ? 'Untitled Note' : note.title;
                      return ListTile(
                        leading: const Icon(Icons.description_outlined),
                        title: Text(
                          displayTitle,
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        subtitle: Text(
                          'Last updated: ${note.updatedAt.toString().substring(0, 16)}',
                          style: theme.textTheme.labelSmall,
                        ),
                        trailing: const Icon(Icons.add_link),
                        onTap: () => widget.onNoteSelected(
                          WikiLinkSelection(
                            noteId: note.id,
                            title: displayTitle,
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}
