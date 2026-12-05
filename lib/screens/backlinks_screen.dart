import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:kinetic_notes/models/note.dart';
import 'package:kinetic_notes/providers/link_provider.dart';
import 'package:kinetic_notes/screens/note_editor_screen.dart';

/// Screen / Bottom sheet displaying incoming Backlinks and outgoing links for a note.
class BacklinksScreen extends StatefulWidget {
  final Note note;

  const BacklinksScreen({super.key, required this.note});

  static Future<void> show(BuildContext context, Note note) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => BacklinksScreen(note: note),
    );
  }

  @override
  State<BacklinksScreen> createState() => _BacklinksScreenState();
}

class _BacklinksScreenState extends State<BacklinksScreen> {
  List<Note> _backlinks = [];
  List<Note> _outgoingLinks = [];
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadLinks();
  }

  Future<void> _loadLinks() async {
    final linkProvider = context.read<LinkProvider>();
    final backlinks = await linkProvider.getBacklinkNotes(widget.note.id);
    final outgoing = await linkProvider.getOutgoingNotes(widget.note.id);
    if (!mounted) return;
    setState(() {
      _backlinks = backlinks;
      _outgoingLinks = outgoing;
      _isLoading = false;
    });
  }

  void _openNote(Note target) {
    Navigator.of(context).pop();
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (ctx) => NoteEditorScreen(note: target),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Container(
      height: MediaQuery.of(context).size.height * 0.75,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: colorScheme.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(Icons.hub_outlined, color: colorScheme.primary),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Knowledge Graph & Links',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              IconButton(
                icon: const Icon(Icons.close),
                onPressed: () => Navigator.of(context).pop(),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            'Connections for "${widget.note.title.isEmpty ? 'Untitled' : widget.note.title}"',
            style: theme.textTheme.bodySmall?.copyWith(
              color: colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 16),

          if (_isLoading)
            const Expanded(
              child: Center(child: CircularProgressIndicator()),
            )
          else
            Expanded(
              child: DefaultTabController(
                length: 2,
                child: Column(
                  children: [
                    TabBar(
                      tabs: [
                        Tab(text: 'Backlinks (${_backlinks.length})'),
                        Tab(text: 'Outgoing (${_outgoingLinks.length})'),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Expanded(
                      child: TabBarView(
                        children: [
                          _buildNoteList(_backlinks, 'No incoming backlinks found.\nLink this note from others using [[${widget.note.title.isEmpty ? 'Note Name' : widget.note.title}]]'),
                          _buildNoteList(_outgoingLinks, 'No outgoing links from this note.\nType [[Note Title]] in the editor to link notes.'),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildNoteList(List<Note> notes, String emptyMessage) {
    if (notes.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            emptyMessage,
            textAlign: TextAlign.center,
            style: TextStyle(color: Colors.grey.shade600, fontSize: 13),
          ),
        ),
      );
    }

    return ListView.builder(
      itemCount: notes.length,
      itemBuilder: (context, index) {
        final note = notes[index];
        return Card(
          elevation: 0.5,
          margin: const EdgeInsets.symmetric(vertical: 4),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          child: ListTile(
            leading: Icon(Icons.description_outlined, color: Theme.of(context).colorScheme.primary),
            title: Text(
              note.title.isEmpty ? 'Untitled Note' : note.title,
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
            subtitle: Text(
              'Updated: ${note.updatedAt.toString().substring(0, 16)}',
              style: const TextStyle(fontSize: 12),
            ),
            trailing: const Icon(Icons.arrow_forward_ios, size: 14),
            onTap: () => _openNote(note),
          ),
        );
      },
    );
  }
}
