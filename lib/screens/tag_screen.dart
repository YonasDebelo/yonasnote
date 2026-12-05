import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:kinetic_notes/models/note.dart';
import 'package:kinetic_notes/models/tag.dart';
import 'package:kinetic_notes/providers/tag_provider.dart';
import 'package:kinetic_notes/screens/note_editor_screen.dart';

/// Screen for browsing tags hierarchically and viewing notes tagged with them.
class TagScreen extends StatefulWidget {
  const TagScreen({super.key});

  @override
  State<TagScreen> createState() => _TagScreenState();
}

class _TagScreenState extends State<TagScreen> {
  Tag? _selectedTag;
  List<Note> _taggedNotes = [];
  bool _isLoadingNotes = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<TagProvider>().loadTags();
    });
  }

  Future<void> _selectTag(Tag tag) async {
    setState(() {
      _selectedTag = tag;
      _isLoadingNotes = true;
    });

    final notes = await context.read<TagProvider>().getNotesForTag(tag.id);
    if (!mounted) return;
    setState(() {
      _taggedNotes = notes;
      _isLoadingNotes = false;
    });
  }

  void _openNote(Note note) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (ctx) => NoteEditorScreen(note: note),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final tagProvider = context.watch<TagProvider>();
    final tagsByGroup = tagProvider.tagsByGroup;
    final noteCounts = tagProvider.tagNoteCounts;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Tags & Namespaces'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: () => tagProvider.loadTags(),
          ),
        ],
      ),
      body: tagProvider.isLoading
          ? const Center(child: CircularProgressIndicator())
          : tagsByGroup.isEmpty
              ? Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.label_off_outlined, size: 64, color: Colors.grey.shade400),
                      const SizedBox(height: 16),
                      Text(
                        'No tags found.',
                        style: theme.textTheme.titleMedium?.copyWith(color: Colors.grey.shade600),
                      ),
                      const SizedBox(height: 8),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 32),
                        child: Text(
                          'Type inline hashtags like #project or hierarchical namespaces like #project/phase1 inside notes to automatically catalog them here.',
                          textAlign: TextAlign.center,
                          style: theme.textTheme.bodySmall?.copyWith(color: Colors.grey.shade500),
                        ),
                      ),
                    ],
                  ),
                )
              : Row(
                  children: [
                    // Left: Tag Groups & Namespaces
                    Expanded(
                      flex: 2,
                      child: ListView(
                        padding: const EdgeInsets.all(12),
                        children: tagsByGroup.entries.map((entry) {
                          final groupName = entry.key;
                          final groupTags = entry.value;

                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                                child: Text(
                                  groupName.toUpperCase(),
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    fontWeight: FontWeight.bold,
                                    color: colorScheme.primary,
                                  ),
                                ),
                              ),
                              Wrap(
                                spacing: 8,
                                runSpacing: 8,
                                children: groupTags.map((t) {
                                  final count = noteCounts[t.id] ?? 0;
                                  final isSelected = _selectedTag?.id == t.id;

                                  return ActionChip(
                                    label: Text('#${t.name} ($count)'),
                                    backgroundColor: isSelected
                                        ? colorScheme.primaryContainer
                                        : colorScheme.surfaceContainerHighest,
                                    labelStyle: TextStyle(
                                      fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                                      color: isSelected ? colorScheme.onPrimaryContainer : colorScheme.onSurface,
                                    ),
                                    onPressed: () => _selectTag(t),
                                  );
                                }).toList(),
                              ),
                              const Divider(height: 24),
                            ],
                          );
                        }).toList(),
                      ),
                    ),

                    const VerticalDivider(width: 1),

                    // Right: Tagged Notes View
                    Expanded(
                      flex: 3,
                      child: _selectedTag == null
                          ? Center(
                              child: Text(
                                'Select a tag to view notes',
                                style: theme.textTheme.bodyMedium?.copyWith(color: Colors.grey),
                              ),
                            )
                          : _isLoadingNotes
                              ? const Center(child: CircularProgressIndicator())
                              : _taggedNotes.isEmpty
                                  ? Center(
                                      child: Text(
                                        'No notes found with #${_selectedTag!.name}',
                                        style: theme.textTheme.bodyMedium?.copyWith(color: Colors.grey),
                                      ),
                                    )
                                  : ListView.builder(
                                      padding: const EdgeInsets.all(12),
                                      itemCount: _taggedNotes.length,
                                      itemBuilder: (context, index) {
                                        final note = _taggedNotes[index];
                                        return Card(
                                          elevation: 1,
                                          margin: const EdgeInsets.symmetric(vertical: 4),
                                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                                          child: ListTile(
                                            leading: Icon(Icons.description_outlined, color: colorScheme.primary),
                                            title: Text(
                                              note.title.isEmpty ? 'Untitled Note' : note.title,
                                              style: const TextStyle(fontWeight: FontWeight.bold),
                                            ),
                                            subtitle: Text(
                                              'Updated: ${note.updatedAt.toString().substring(0, 16)}',
                                              style: const TextStyle(fontSize: 12),
                                            ),
                                            onTap: () => _openNote(note),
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
