import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_quill/flutter_quill.dart' as quill;
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import 'package:kinetic_notes/models/enums.dart';
import 'package:kinetic_notes/models/note.dart';
import 'package:kinetic_notes/providers/checklist_provider.dart';
import 'package:kinetic_notes/providers/folder_provider.dart';
import 'package:kinetic_notes/providers/link_provider.dart';
import 'package:kinetic_notes/providers/note_provider.dart';
import 'package:kinetic_notes/providers/tag_provider.dart';
import 'package:kinetic_notes/providers/theme_provider.dart';
import 'package:kinetic_notes/screens/backlinks_screen.dart';
import 'package:kinetic_notes/screens/version_history_screen.dart';
import 'package:kinetic_notes/services/auth_service.dart';
import 'package:kinetic_notes/services/editor_formatting_helper.dart';
import 'package:kinetic_notes/services/image_service.dart';
import 'package:kinetic_notes/widgets/checklist_widget.dart';
import 'package:kinetic_notes/widgets/color_picker_widget.dart';
import 'package:kinetic_notes/widgets/drawing_canvas.dart';
import 'package:kinetic_notes/widgets/editor/editor_embeds.dart';
import 'package:kinetic_notes/widgets/editor/editor_list_styles.dart';
import 'package:kinetic_notes/widgets/editor/editor_toolbar.dart';
import 'package:kinetic_notes/widgets/image_ocr_widget.dart';
import 'package:kinetic_notes/widgets/lock_screen_widget.dart';
import 'package:kinetic_notes/widgets/tag_chip_widget.dart';
import 'package:kinetic_notes/widgets/wiki_link_widget.dart';

/// Full-featured note editor with rich text, inline media, OCR,
/// drawing injection, Progressive Checklists, wiki-links, and version history.
class NoteEditorScreen extends StatefulWidget {
  final Note note;
  final ImageService? imageService;

  const NoteEditorScreen({
    super.key,
    required this.note,
    this.imageService,
  });

  @override
  State<NoteEditorScreen> createState() => _NoteEditorScreenState();
}

class _NoteEditorScreenState extends State<NoteEditorScreen> {
  late Note _currentNote;
  late TextEditingController _titleController;
  late quill.QuillController _quillController;
  final FocusNode _editorFocusNode = FocusNode();
  final ScrollController _pageScrollController = ScrollController();
  final ScrollController _editorScrollController = ScrollController();

  Timer? _debounceTimer;
  StreamSubscription<quill.DocChange>? _docChangesSub;
  bool _isNormalizingChecklistNewline = false;
  bool _isHandlingReplaceText = false;
  bool _isPickingImage = false;
  bool _isNavigatingWikiLink = false;

  bool _isFocusMode = false;
  bool _showLegacyChecklist = false;
  bool _isLegacyChecklistVisible = true;
  late ChecklistProvider _checklistProvider;
  final Map<String, EmbeddedChecklistController> _embeddedChecklistControllers =
      {};
  final Map<String, GlobalKey> _checklistEmbedKeys = {};
  late final ProgressiveChecklistEmbedBuilder _checklistEmbedBuilder;

  NoteProvider? _noteProvider;
  LinkProvider? _linkProvider;
  TagProvider? _tagProvider;

  static const double _baseFontSize = 16.0;
  static const double _baseLineHeight = 1.5;

  @override
  void initState() {
    super.initState();
    _currentNote = widget.note;
    final initialTitle =
        _currentNote.title == 'Untitled Note' ? '' : _currentNote.title;
    _titleController = TextEditingController(text: initialTitle);
    _checklistProvider = ChecklistProvider();
    _checklistEmbedBuilder = ProgressiveChecklistEmbedBuilder(
      controllers: _embeddedChecklistControllers,
      containerKeys: _checklistEmbedKeys,
      onDocumentChanged: _onContentChanged,
    );
    _checklistProvider.loadItems(_currentNote.id).then((_) {
      if (mounted && _checklistProvider.totalCount > 0) {
        setState(() => _showLegacyChecklist = true);
      }
    });

    // Initialize Quill Controller
    _initQuillController();

    // Check if security verification is required
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _verifyNoteAccess();
      _loadTags();
      _recoverLostImageIfAny();
    });
  }

  ImageService get _imageService => widget.imageService ?? ImageService.instance;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _noteProvider = context.read<NoteProvider>();
    _linkProvider = context.read<LinkProvider>();
    _tagProvider = context.read<TagProvider>();
  }

  void _initQuillController() {
    try {
      if (_currentNote.content.isNotEmpty) {
        final doc = quill.Document.fromJson(jsonDecode(_currentNote.content));
        _quillController = quill.QuillController(
          document: doc,
          selection: const TextSelection.collapsed(offset: 0),
        );
      } else {
        _quillController = quill.QuillController.basic();
      }
    } catch (_) {
      // Fallback: load plain text document
      final doc = quill.Document()..insert(0, _currentNote.content);
      _quillController = quill.QuillController(
        document: doc,
        selection: const TextSelection.collapsed(offset: 0),
      );
    }

    _quillController.onReplaceText = _handleControllerReplaceText;
    _quillController.addListener(_onContentChanged);
    _titleController.addListener(_onContentChanged);
    _docChangesSub = _quillController.document.changes.listen(_handleDocChange);
  }

  bool _handleControllerReplaceText(int index, int len, Object? data) {
    if (_isHandlingReplaceText) return true;

    // 1. Pressing Enter on an empty nested list item steps out one level
    // and restores the parent ordered/bullet list style instead of exiting.
    if (len == 0 && data == '\n') {
      _isHandlingReplaceText = true;
      try {
        if (EditorFormattingHelper.stepOutNestedListOnEnter(
          _quillController,
          index,
        )) {
          return false;
        }
      } finally {
        _isHandlingReplaceText = false;
      }
      return true;
    }

    // 2. Pressing Backspace at offset 0 of an empty nested list item steps out
    // one indentation level and restores the enclosing parent list style.
    if (len == 1 && data == '') {
      _isHandlingReplaceText = true;
      try {
        if (EditorFormattingHelper.stepOutNestedListOnBackspace(
          _quillController,
          index,
          len,
          data,
        )) {
          return false;
        }
      } finally {
        _isHandlingReplaceText = false;
      }
      return true;
    }

    // 3. Sensible autocapitalization on single lowercase letter insertion.
    final capitalized = EditorFormattingHelper.maybeAutoCapitalize(
      _quillController.document,
      index,
      len,
      data,
    );
    if (capitalized != null) {
      _isHandlingReplaceText = true;
      try {
        _quillController.replaceText(
          index,
          len,
          capitalized,
          TextSelection.collapsed(offset: index + 1),
        );
      } finally {
        _isHandlingReplaceText = false;
      }
      return false;
    }

    return true;
  }

  bool _isPointInsideChecklistEmbed(Offset globalPosition) {
    for (final key in _checklistEmbedKeys.values) {
      final renderBox = key.currentContext?.findRenderObject() as RenderBox?;
      if (renderBox != null && renderBox.attached && renderBox.hasSize) {
        final local = renderBox.globalToLocal(globalPosition);
        if (renderBox.paintBounds.contains(local)) {
          return true;
        }
      }
    }
    return false;
  }

  void _addChecklistAtCursor() {
    EditorFormattingHelper.insertProgressiveChecklist(
      _quillController,
      noteId: _currentNote.id,
    );
    _onContentChanged();
  }

  void _setAllChecklistsVisibility(bool visible) {
    if (_showLegacyChecklist) {
      setState(() => _isLegacyChecklistVisible = visible);
    }
    for (final ctrl in _embeddedChecklistControllers.values) {
      ctrl.setVisibility(visible);
    }
  }

  /// Ensures pressing Enter on a partially-completed or checked checklist item
  /// creates a fresh 0% unchecked item below without copying progress/comments.
  void _handleDocChange(quill.DocChange change) {
    if (_isNormalizingChecklistNewline ||
        change.source != quill.ChangeSource.local) {
      return;
    }

    final ops = change.change.toList();
    var cursor = 0;
    int? insertedChecklistNewlineOffset;

    for (final op in ops) {
      if (op.isRetain) {
        cursor += op.length ?? 0;
      } else if (op.isInsert) {
        final data = op.data;
        final attrs = op.attributes;
        if (data == '\n' &&
            attrs != null &&
            attrs.containsKey(quill.Attribute.list.key) &&
            (attrs.containsKey(EditorChecklistAttributes.progressKey) ||
                attrs.containsKey(EditorChecklistAttributes.commentKey) ||
                attrs[quill.Attribute.list.key] ==
                    quill.Attribute.checked.value)) {
          insertedChecklistNewlineOffset = cursor;
        }
        cursor += op.length ?? 0;
      }
    }

    if (insertedChecklistNewlineOffset != null) {
      final offset = insertedChecklistNewlineOffset;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final docLen = _quillController.document.length;
        if (offset < 0 || offset >= docLen) return;
        final query = _quillController.document.queryChild(offset);
        final line = query.node;
        if (line is! quill.Line) return;

        // Only reset if the newly created line is empty or represents the new
        // item created below the previous item.
        if (line.length <= 1) {
          _isNormalizingChecklistNewline = true;
          try {
            final lineOff = line.documentOffset;
            _quillController.formatText(
              lineOff,
              0,
              quill.Attribute.unchecked,
              // ignore: experimental_member_use
              shouldNotifyListeners: false,
            );
            _quillController.formatText(
              lineOff,
              0,
              EditorChecklistAttributes.progress(null),
              // ignore: experimental_member_use
              shouldNotifyListeners: false,
            );
            _quillController.formatText(
              lineOff,
              0,
              EditorChecklistAttributes.comment(null),
              // ignore: experimental_member_use
              shouldNotifyListeners: false,
            );
          } finally {
            _isNormalizingChecklistNewline = false;
          }
        }
      });
    }
  }

  Future<void> _verifyNoteAccess() async {
    final noteProvider = _noteProvider ?? context.read<NoteProvider>();
    if (noteProvider.isNoteLocked(_currentNote)) {
      final success = await LockScreenWidget.show(
        context: context,
        lockType: _currentNote.lockType,
        storedPinHash: _currentNote.pinHash,
        title: _currentNote.title.isEmpty ? 'Protected Note' : _currentNote.title,
      );
      if (success) {
        noteProvider.unlockNote(_currentNote.id);
      } else {
        if (mounted) Navigator.of(context).pop();
      }
    }
  }

  Future<void> _loadTags() async {
    await (_tagProvider ?? context.read<TagProvider>())
        .loadTagsForNote(_currentNote.id);
  }

  void _onContentChanged() {
    _debounceTimer?.cancel();
    _debounceTimer = Timer(const Duration(milliseconds: 1000), () {
      _autoSave();
    });
  }

  Future<void> _autoSave({bool snapshot = false}) async {
    if (!mounted) return;
    await _persistNote(snapshot: snapshot);
  }

  Future<void> _persistNote({bool snapshot = false}) async {
    final noteProvider = _noteProvider;
    if (noteProvider == null) return;

    final jsonContent =
        jsonEncode(_quillController.document.toDelta().toJson());
    final newTitle = _titleController.text.trim();

    _currentNote = _currentNote.copyWith(
      title: newTitle.isEmpty ? 'Untitled Note' : newTitle,
      content: jsonContent,
      updatedAt: DateTime.now(),
    );

    await noteProvider.updateNote(_currentNote, snapshotVersion: snapshot);

    // Sync wiki links and hashtags
    final linkProvider = _linkProvider;
    final tagProvider = _tagProvider;
    if (linkProvider != null && tagProvider != null) {
      final allNotes = noteProvider.allNotes;
      await linkProvider.syncLinksFromContent(
          _currentNote.id, jsonContent, allNotes);
      await tagProvider.syncTagsFromContent(_currentNote.id, jsonContent);
    }
  }

  @override
  void dispose() {
    _debounceTimer?.cancel();
    _docChangesSub?.cancel();
    _persistNote(snapshot: true);
    _titleController.dispose();
    _quillController.dispose();
    _editorFocusNode.dispose();
    _pageScrollController.dispose();
    _editorScrollController.dispose();
    _checklistProvider.dispose();
    for (final ctrl in _embeddedChecklistControllers.values) {
      ctrl.dispose();
    }
    _embeddedChecklistControllers.clear();
    _checklistEmbedKeys.clear();
    super.dispose();
  }

  // ---------------------------------------------------------------------------
  // Action Handlers
  // ---------------------------------------------------------------------------

  Future<void> _recoverLostImageIfAny() async {
    try {
      final recovered = await _imageService.recoverLostImage();
      if (!mounted || recovered == null) return;
      final savedPath = await _imageService.saveImagePermanently(recovered);
      if (!mounted) return;
      EditorFormattingHelper.insertImageEmbed(_quillController, savedPath);
      _onContentChanged();
    } on ImageServiceException catch (e) {
      debugPrint('[NoteEditorScreen] Lost image recovery error: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.message)),
        );
      }
    } catch (e) {
      debugPrint('[NoteEditorScreen] Unexpected recovery error: $e');
    }
  }

  Future<void> _pickImage(ImageSource source) async {
    if (_isPickingImage) return;
    _isPickingImage = true;
    try {
      final file = await _imageService.pickImage(source);
      if (!mounted || file == null) return;

      // Launch cropper; null means the user cancelled cropping and wants the
      // original validated image instead.
      final cropped = await _imageService.cropImage(file.path);
      if (!mounted) return;
      final finalFile = cropped ?? file;

      // Save locally and insert into editor safely
      final savedPath = await _imageService.saveImagePermanently(finalFile);
      if (!mounted) return;

      EditorFormattingHelper.insertImageEmbed(_quillController, savedPath);
      _onContentChanged();
    } on ImageServiceException catch (e) {
      debugPrint('[NoteEditorScreen] Image insertion failed: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.message)),
        );
      }
    } catch (e, st) {
      debugPrint('[NoteEditorScreen] Unexpected image insertion error: $e\n$st');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Unable to insert the selected image.'),
          ),
        );
      }
    } finally {
      _isPickingImage = false;
    }
  }

  Future<void> _drawSketch() async {
    final imagePath = await DrawingCanvasDialog.show(context);
    if (imagePath != null && mounted) {
      EditorFormattingHelper.insertImageEmbed(_quillController, imagePath);
      _onContentChanged();
    }
  }

  Future<void> _insertWikiLink() async {
    final selection = await WikiLinkPickerModal.show(
      context,
      excludeNoteId: _currentNote.id,
    );
    if (selection == null || selection.title.trim().isEmpty || !mounted) {
      return;
    }

    var targetNoteId = selection.noteId;
    if (targetNoteId == null) {
      final noteProvider = _noteProvider ?? context.read<NoteProvider>();
      final created = await noteProvider.createNote(
        title: selection.title.trim(),
        folderId: _currentNote.folderId,
      );
      if (!mounted) return;
      targetNoteId = created.id;
    }

    EditorFormattingHelper.insertWikiLink(
      _quillController,
      title: selection.title,
      targetNoteId: targetNoteId,
    );
    _onContentChanged();
    await _persistNote();
  }

  Future<void> _openWikiLink(WikiLinkHit hit) async {
    if (_isNavigatingWikiLink || !mounted) return;
    _isNavigatingWikiLink = true;
    try {
      await _persistNote();
      if (!mounted) return;

      final noteProvider = _noteProvider ?? context.read<NoteProvider>();
      final linkProvider = _linkProvider ?? context.read<LinkProvider>();
      final folderProvider = context.read<FolderProvider>();

      final target = await linkProvider.resolveWikiLinkTarget(
        sourceNoteId: _currentNote.id,
        linkUri: hit.uri,
        linkTitle: hit.title,
        allNotes: noteProvider.allNotes,
      );
      if (!mounted) return;

      if (target == null) {
        final label = hit.title.isEmpty ? 'Unknown note' : hit.title;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Linked note "$label" could not be found or was deleted.'),
          ),
        );
        return;
      }

      if (target.id == _currentNote.id) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Already viewing this note.')),
        );
        return;
      }

      final blockingFolder =
          folderProvider.findBlockingLockedFolder(target.folderId);
      if (blockingFolder != null) {
        final folderUnlocked = await LockScreenWidget.show(
          context: context,
          lockType: blockingFolder.lockType,
          storedPinHash: blockingFolder.pinHash,
          title: blockingFolder.name,
        );
        if (!folderUnlocked || !mounted) return;
        folderProvider.unlockFolder(blockingFolder.id);
      }

      if (noteProvider.isNoteLocked(target)) {
        final noteUnlocked = await LockScreenWidget.show(
          context: context,
          lockType: target.lockType,
          storedPinHash: target.pinHash,
          title: target.title.isEmpty ? 'Protected Note' : target.title,
        );
        if (!noteUnlocked || !mounted) return;
        noteProvider.unlockNote(target.id);
      }

      await Navigator.of(context).push(
        MaterialPageRoute(
          builder: (ctx) => NoteEditorScreen(
            note: target,
            imageService: widget.imageService,
          ),
        ),
      );
    } finally {
      _isNavigatingWikiLink = false;
    }
  }

  Future<void> _showOcrPicker() async {
    if (_isPickingImage) return;
    _isPickingImage = true;
    try {
      // Pick an image for on-device OCR
      final file = await _imageService.pickImage(ImageSource.gallery);
      if (file != null && mounted) {
        ImageOcrModal.show(
          context: context,
          imagePath: file.path,
          onInsertIntoNote: (extractedText) {
            final selection = _quillController.selection;
            final docLen = _quillController.document.length;
            final maxOffset = math.max(0, docLen - 1);
            final start = selection.start.clamp(0, maxOffset);
            final end = selection.end.clamp(0, maxOffset);
            _quillController.replaceText(
              start,
              math.max(0, end - start),
              '\n$extractedText\n',
              TextSelection.collapsed(offset: start + extractedText.length + 2),
            );
            _onContentChanged();
          },
        );
      }
    } on ImageServiceException catch (e) {
      debugPrint('[NoteEditorScreen] OCR image pick failed: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.message)),
        );
      }
    } catch (e, st) {
      debugPrint('[NoteEditorScreen] Unexpected OCR picker error: $e\n$st');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Unable to open the selected image for OCR.'),
          ),
        );
      }
    } finally {
      _isPickingImage = false;
    }
  }

  /// Toggles monospaced code block formatting on the selected text or inserts a template.
  void _toggleCodeBlock() {
    final selection = _quillController.selection;
    final currentStyle = _quillController.getSelectionStyle();
    final isCodeBlock =
        currentStyle.attributes.containsKey(quill.Attribute.codeBlock.key);

    if (isCodeBlock) {
      _quillController.formatSelection(
        quill.Attribute.clone(quill.Attribute.codeBlock, null),
      );
    } else {
      if (selection.isCollapsed) {
        final index = selection.baseOffset < 0 ? 0 : selection.baseOffset;
        _quillController.replaceText(
          index,
          0,
          '// Monospaced code block\n',
          null,
        );
        _quillController.updateSelection(
          TextSelection(
            baseOffset: index,
            extentOffset: index + '// Monospaced code block'.length,
          ),
          quill.ChangeSource.local,
        );
      }
      _quillController.formatSelection(quill.Attribute.codeBlock);
    }
  }

  /// Dialog allowing software engineering students to select their language and insert clean code blocks.
  Future<void> _showCodeInsertDialog() async {
    final codeController = TextEditingController();
    String selectedLanguage = 'Dart';
    final languages = [
      'Dart',
      'Flutter',
      'Python',
      'JavaScript',
      'TypeScript',
      'C++',
      'Rust',
      'Go',
      'Java',
      'HTML/CSS',
      'SQL',
      'Bash',
      'JSON',
    ];

    final inserted = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          final dialogTheme = Theme.of(ctx);
          final isDarkDialog = dialogTheme.brightness == Brightness.dark;
          final dialogTextColor = isDarkDialog
              ? const Color(0xFFF5F5F5)
              : const Color(0xFF1E1E1E);
          final dialogHintColor = isDarkDialog
              ? const Color(0xFFA5A5A5)
              : const Color(0xFF757575);

          return AlertDialog(
            title: const Row(
              children: [
                Icon(Icons.terminal, color: Colors.indigo),
                SizedBox(width: 8),
                Text('Insert Monospaced Code'),
              ],
            ),
            content: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 500),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  DropdownButtonFormField<String>(
                    initialValue: selectedLanguage,
                    decoration: const InputDecoration(
                      labelText: 'Language / Environment',
                      border: OutlineInputBorder(),
                      contentPadding:
                          EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    ),
                    items: languages
                        .map((l) =>
                            DropdownMenuItem(value: l, child: Text(l)))
                        .toList(),
                    onChanged: (val) {
                      if (val != null) {
                        setDialogState(() => selectedLanguage = val);
                      }
                    },
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: codeController,
                    maxLines: 8,
                    style: TextStyle(
                      fontFamily: 'monospace',
                      fontFamilyFallback: const [
                        'Consolas',
                        'Menlo',
                        'Monaco',
                        'Courier New',
                        'monospace'
                      ],
                      fontSize: 13,
                      color: dialogTextColor,
                    ),
                    decoration: InputDecoration(
                      hintText: '// Paste or write code here...\n',
                      hintStyle: TextStyle(color: dialogHintColor),
                      border: const OutlineInputBorder(),
                    ),
                  ),
                ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(false),
                child: const Text('Cancel'),
              ),
              ElevatedButton.icon(
                icon: const Icon(Icons.code, size: 16),
                label: const Text('Insert Code Block'),
                onPressed: () => Navigator.of(ctx).pop(true),
              ),
            ],
          );
        },
      ),
    );

    if (inserted == true) {
      final codeText = codeController.text.trim();
      final snippet = codeText.isEmpty
          ? '// $selectedLanguage Snippet\n'
          : '// Language: $selectedLanguage\n$codeText\n';

      final index = _quillController.selection.baseOffset < 0
          ? 0
          : _quillController.selection.baseOffset;
      final length = _quillController.selection.extentOffset > index
          ? _quillController.selection.extentOffset - index
          : 0;

      _quillController.replaceText(index, length, snippet, null);
      _quillController.updateSelection(
        TextSelection(
          baseOffset: index,
          extentOffset: index + snippet.length,
        ),
        quill.ChangeSource.local,
      );
      _quillController.formatSelection(quill.Attribute.codeBlock);
    }
    codeController.dispose();
  }

  /// Builds custom styles for the editor including headings, blockquotes,
  /// list blocks, line spacing, monospaced code blocks, and theme-aware defaults.
  quill.DefaultStyles _buildCustomStyles(
    BuildContext context,
    ThemeData theme,
    bool isDark,
    bool isAmoled,
  ) {
    final textColor = isAmoled
        ? const Color(0xFFF5F5F5)
        : (isDark ? const Color(0xFFF5F5F5) : const Color(0xFF1E1E1E));
    final placeholderColor = isAmoled
        ? const Color(0xFF757575)
        : (isDark ? const Color(0xFFA5A5A5) : const Color(0xFF757575));
    final colorScheme = theme.colorScheme;

    final baseParagraphTextStyle = TextStyle(
      fontSize: _baseFontSize,
      color: textColor,
      height: _baseLineHeight,
    );

    final paragraphStyle = quill.DefaultTextBlockStyle(
      baseParagraphTextStyle,
      const quill.HorizontalSpacing(0, 0),
      const quill.VerticalSpacing(0, 4),
      const quill.VerticalSpacing(0, 0),
      null,
    );

    final h1Style = quill.DefaultTextBlockStyle(
      TextStyle(
        fontSize: 28,
        fontWeight: FontWeight.w800,
        color: textColor,
        height: 1.25,
        letterSpacing: -0.6,
      ),
      const quill.HorizontalSpacing(0, 0),
      const quill.VerticalSpacing(16, 6),
      const quill.VerticalSpacing(0, 0),
      null,
    );

    final h2Style = quill.DefaultTextBlockStyle(
      TextStyle(
        fontSize: 23,
        fontWeight: FontWeight.w700,
        color: textColor,
        height: 1.28,
        letterSpacing: -0.35,
      ),
      const quill.HorizontalSpacing(0, 0),
      const quill.VerticalSpacing(12, 4),
      const quill.VerticalSpacing(0, 0),
      null,
    );

    final h3Style = quill.DefaultTextBlockStyle(
      TextStyle(
        fontSize: 19,
        fontWeight: FontWeight.w600,
        color: textColor,
        height: 1.32,
        letterSpacing: -0.15,
      ),
      const quill.HorizontalSpacing(0, 0),
      const quill.VerticalSpacing(8, 4),
      const quill.VerticalSpacing(0, 0),
      null,
    );

    final h4Style = quill.DefaultTextBlockStyle(
      TextStyle(
        fontSize: 17,
        fontWeight: FontWeight.w600,
        color: colorScheme.primary,
        height: 1.35,
      ),
      const quill.HorizontalSpacing(0, 0),
      const quill.VerticalSpacing(6, 3),
      const quill.VerticalSpacing(0, 0),
      null,
    );

    final placeholderStyle = quill.DefaultTextBlockStyle(
      TextStyle(
        fontSize: _baseFontSize,
        color: placeholderColor,
        height: _baseLineHeight,
      ),
      const quill.HorizontalSpacing(0, 0),
      const quill.VerticalSpacing(0, 0),
      const quill.VerticalSpacing(0, 0),
      null,
    );

    final listBlockStyle = quill.DefaultListBlockStyle(
      baseParagraphTextStyle,
      const quill.HorizontalSpacing(0, 0),
      const quill.VerticalSpacing(4, 2),
      const quill.VerticalSpacing(0, 6),
      null,
      null,
      indentWidthBuilder: (block, ctx, count, numberPointWidthBuilder) {
        final attrs = block.style.attributes;
        final indent = attrs[quill.Attribute.indent.key];
        final extraIndent =
            (indent?.value is num) ? _baseFontSize * (indent!.value as num) : 0.0;
        final listVal = attrs[quill.Attribute.list.key]?.value;
        final listStyle = EditorListStyle.fromDeltaValue(listVal);
        final double baseIndent;
        if (listStyle != null && listStyle.isOrdered) {
          baseIndent = math.max(
            numberPointWidthBuilder(_baseFontSize, count),
            _baseFontSize * 2.0,
          );
        } else {
          baseIndent = _baseFontSize * 2.0;
        }
        return quill.HorizontalSpacing(baseIndent + extraIndent, 0);
      },
    );

    final quoteStyle = quill.DefaultTextBlockStyle(
      TextStyle(
        fontSize: _baseFontSize,
        height: _baseLineHeight,
        fontStyle: FontStyle.italic,
        color: textColor.withValues(alpha: 0.88),
      ),
      const quill.HorizontalSpacing(0, 0),
      const quill.VerticalSpacing(6, 6),
      const quill.VerticalSpacing(4, 2),
      BoxDecoration(
        color: colorScheme.primary.withValues(alpha: isDark ? 0.12 : 0.06),
        borderRadius: const BorderRadius.horizontal(right: Radius.circular(8)),
        border: Border(
          left: BorderSide(
            width: 4,
            color: colorScheme.primary,
          ),
        ),
      ),
    );

    const monoFont = 'monospace';
    const monoFallbacks = [
      'Consolas',
      'Menlo',
      'Monaco',
      'Courier New',
      'monospace'
    ];

    final codeTextColor = isAmoled
        ? const Color(0xFF7DD3FC)
        : (isDark ? const Color(0xFF93C5FD) : const Color(0xFF0366D6));

    final codeBgColor = isAmoled
        ? const Color(0xFF0D1117)
        : (isDark ? const Color(0xFF161B22) : const Color(0xFFF6F8FA));

    final codeBorderColor = isAmoled
        ? const Color(0xFF30363D)
        : (isDark ? const Color(0xFF30363D) : const Color(0xFFD0D7DE));

    final codeBlockStyle = quill.DefaultTextBlockStyle(
      TextStyle(
        fontFamily: monoFont,
        fontFamilyFallback: monoFallbacks,
        fontSize: 13.5,
        height: 1.45,
        color: codeTextColor,
        letterSpacing: 0.2,
      ),
      const quill.HorizontalSpacing(12, 12),
      const quill.VerticalSpacing(8, 8),
      const quill.VerticalSpacing(2, 2),
      BoxDecoration(
        color: codeBgColor,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: codeBorderColor, width: 1),
      ),
    );

    final inlineCodeStyle = quill.InlineCodeStyle(
      style: TextStyle(
        fontFamily: monoFont,
        fontFamilyFallback: monoFallbacks,
        fontSize: 13,
        color: isDark ? const Color(0xFFF472B6) : const Color(0xFFD73A49),
      ),
      header1: TextStyle(
        fontFamily: monoFont,
        fontFamilyFallback: monoFallbacks,
        fontSize: 22,
        color: isDark ? const Color(0xFFF472B6) : const Color(0xFFD73A49),
      ),
      header2: TextStyle(
        fontFamily: monoFont,
        fontFamilyFallback: monoFallbacks,
        fontSize: 18,
        color: isDark ? const Color(0xFFF472B6) : const Color(0xFFD73A49),
      ),
      header3: TextStyle(
        fontFamily: monoFont,
        fontFamilyFallback: monoFallbacks,
        fontSize: 15,
        color: isDark ? const Color(0xFFF472B6) : const Color(0xFFD73A49),
      ),
      backgroundColor: isAmoled
          ? const Color(0xFF161B22)
          : (isDark ? const Color(0xFF21262D) : const Color(0xFFEFF1F3)),
      radius: const Radius.circular(4),
    );

    return quill.DefaultStyles.getInstance(context).merge(
      quill.DefaultStyles(
        color: textColor,
        paragraph: paragraphStyle,
        placeHolder: placeholderStyle,
        h1: h1Style,
        h2: h2Style,
        h3: h3Style,
        h4: h4Style,
        lists: listBlockStyle,
        quote: quoteStyle,
        leading: quill.DefaultTextBlockStyle(
          baseParagraphTextStyle,
          const quill.HorizontalSpacing(0, 0),
          const quill.VerticalSpacing(0, 0),
          const quill.VerticalSpacing(0, 0),
          null,
        ),
        indent: quill.DefaultTextBlockStyle(
          baseParagraphTextStyle,
          const quill.HorizontalSpacing(0, 0),
          const quill.VerticalSpacing(2, 2),
          const quill.VerticalSpacing(0, 6),
          null,
        ),
        align: quill.DefaultTextBlockStyle(
          baseParagraphTextStyle,
          const quill.HorizontalSpacing(0, 0),
          const quill.VerticalSpacing(0, 0),
          const quill.VerticalSpacing(0, 0),
          null,
        ),
        lineHeightNormal: quill.DefaultTextBlockStyle(
          baseParagraphTextStyle.copyWith(height: 1.15),
          const quill.HorizontalSpacing(0, 0),
          const quill.VerticalSpacing(0, 0),
          const quill.VerticalSpacing(0, 0),
          null,
        ),
        lineHeightTight: quill.DefaultTextBlockStyle(
          baseParagraphTextStyle.copyWith(height: 1.3),
          const quill.HorizontalSpacing(0, 0),
          const quill.VerticalSpacing(0, 0),
          const quill.VerticalSpacing(0, 0),
          null,
        ),
        lineHeightOneAndHalf: quill.DefaultTextBlockStyle(
          baseParagraphTextStyle.copyWith(height: 1.55),
          const quill.HorizontalSpacing(0, 0),
          const quill.VerticalSpacing(0, 0),
          const quill.VerticalSpacing(0, 0),
          null,
        ),
        lineHeightDouble: quill.DefaultTextBlockStyle(
          baseParagraphTextStyle.copyWith(height: 2.0),
          const quill.HorizontalSpacing(0, 0),
          const quill.VerticalSpacing(0, 0),
          const quill.VerticalSpacing(0, 0),
          null,
        ),
        code: codeBlockStyle,
        inlineCode: inlineCodeStyle,
      ),
    );
  }

  void _showColorPicker() {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Note Color',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
            ),
            const SizedBox(height: 16),
            ColorPickerWidget(
              selectedColor: _currentNote.color,
              onColorSelected: (c) {
                setState(() {
                  _currentNote = _currentNote.copyWith(color: c);
                });
                context.read<NoteProvider>().updateNoteColor(_currentNote.id, c);
                Navigator.of(ctx).pop();
              },
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _toggleLock() async {
    if (_currentNote.isLocked) {
      // Unlock / Remove Lock
      setState(() {
        _currentNote = _currentNote.copyWith(
          isLocked: false,
          lockType: LockType.none,
          pinHash: () => null,
        );
      });
      await context.read<NoteProvider>().updateNote(_currentNote);
    } else {
      // Set lock
      final choice = await showDialog<LockType>(
        context: context,
        builder: (ctx) => SimpleDialog(
          title: const Text('Lock Note'),
          children: [
            SimpleDialogOption(
              onPressed: () => Navigator.of(ctx).pop(LockType.biometric),
              child: const Row(
                children: [
                  Icon(Icons.fingerprint),
                  SizedBox(width: 12),
                  Text('Biometric Lock'),
                ],
              ),
            ),
            SimpleDialogOption(
              onPressed: () => Navigator.of(ctx).pop(LockType.pin),
              child: const Row(
                children: [
                  Icon(Icons.pin),
                  SizedBox(width: 12),
                  Text('PIN Lock'),
                ],
              ),
            ),
          ],
        ),
      );

      if (choice == LockType.biometric) {
        setState(() {
          _currentNote = _currentNote.copyWith(
            isLocked: true,
            lockType: LockType.biometric,
          );
        });
        if (!mounted) return;
        await context.read<NoteProvider>().updateNote(_currentNote);
      } else if (choice == LockType.pin) {
        if (!mounted) return;
        final pinController = TextEditingController();
        final pinSet = await showDialog<String>(
          context: context,
          builder: (ctx) {
            final dialogTheme = Theme.of(ctx);
            final isDarkDialog = dialogTheme.brightness == Brightness.dark;
            final dialogTextColor = isDarkDialog
                ? const Color(0xFFF5F5F5)
                : const Color(0xFF1E1E1E);
            final dialogHintColor = isDarkDialog
                ? const Color(0xFFA5A5A5)
                : const Color(0xFF757575);

            return AlertDialog(
              title: const Text('Enter Note PIN'),
              content: TextField(
                controller: pinController,
                obscureText: true,
                keyboardType: TextInputType.number,
                style: TextStyle(color: dialogTextColor),
                decoration: InputDecoration(
                  hintText: '4-6 digits',
                  hintStyle: TextStyle(color: dialogHintColor),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(ctx).pop(),
                  child: const Text('Cancel'),
                ),
                ElevatedButton(
                  onPressed: () => Navigator.of(ctx).pop(pinController.text),
                  child: const Text('Save'),
                ),
              ],
            );
          },
        );
        pinController.dispose();

        if (pinSet != null && pinSet.length >= 4 && mounted) {
          final hash = AuthService.instance.hashPin(pinSet);
          setState(() {
            _currentNote = _currentNote.copyWith(
              isLocked: true,
              lockType: LockType.pin,
              pinHash: () => hash,
            );
          });
          await context.read<NoteProvider>().updateNote(_currentNote);
        }
      }
    }
  }

  Future<void> _openVersionHistory() async {
    final restored = await VersionHistoryScreen.show(context, _currentNote);
    if (restored != null && mounted) {
      setState(() {
        for (final ctrl in _embeddedChecklistControllers.values) {
          ctrl.dispose();
        }
        _embeddedChecklistControllers.clear();
        _checklistEmbedKeys.clear();
        _currentNote = _currentNote.copyWith(
          title: restored.title,
          content: restored.content,
        );
        _titleController.text =
            restored.title == 'Untitled Note' ? '' : restored.title;
        try {
          final doc = quill.Document.fromJson(jsonDecode(restored.content));
          _quillController.document = doc;
        } catch (_) {
          final doc = quill.Document()..insert(0, restored.content);
          _quillController.document = doc;
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final isAmoled = isDark && context.watch<ThemeProvider>().isAmoled;
    final textColor = isAmoled
        ? const Color(0xFFF5F5F5)
        : (isDark ? const Color(0xFFF5F5F5) : const Color(0xFF1E1E1E));
    final hintColor = isAmoled
        ? const Color(0xFF757575)
        : (isDark ? const Color(0xFFA5A5A5) : const Color(0xFF757575));
    final noteTags = context.watch<TagProvider>().tagsForNote(_currentNote.id);

    final baseBg = isAmoled ? Colors.black : theme.scaffoldBackgroundColor;
    final isDefaultColor = _currentNote.color == 0xFFFFFFFF;
    final scaffoldBg = isDefaultColor
        ? baseBg
        : Color.alphaBlend(
            Color(_currentNote.color).withValues(
              alpha: isAmoled ? 0.22 : (isDark ? 0.24 : 0.30),
            ),
            baseBg,
          );

    return Scaffold(
      backgroundColor: scaffoldBg,
      appBar: _isFocusMode
          ? null
          : AppBar(
              backgroundColor: Colors.transparent,
              elevation: 0,
              actions: [
                IconButton(
                  icon: const Icon(Icons.center_focus_strong_outlined),
                  tooltip: 'Focus Mode',
                  onPressed: () => setState(() => _isFocusMode = true),
                ),
                IconButton(
                  icon: Icon(
                    _currentNote.isPinned
                        ? Icons.push_pin
                        : Icons.push_pin_outlined,
                    color: _currentNote.isPinned ? colorScheme.primary : null,
                  ),
                  tooltip: 'Pin Note',
                  onPressed: () {
                    setState(() {
                      _currentNote = _currentNote.copyWith(
                        isPinned: !_currentNote.isPinned,
                      );
                    });
                    context.read<NoteProvider>().togglePin(_currentNote.id);
                  },
                ),
                IconButton(
                  icon: Icon(
                    _currentNote.isLocked ? Icons.lock : Icons.lock_open,
                    color: _currentNote.isLocked ? Colors.amber.shade700 : null,
                  ),
                  tooltip: 'Security Lock',
                  onPressed: _toggleLock,
                ),
                IconButton(
                  icon: const Icon(Icons.palette_outlined),
                  tooltip: 'Note Background Color',
                  onPressed: _showColorPicker,
                ),
                PopupMenuButton<String>(
                  onSelected: (val) {
                    switch (val) {
                      case 'backlinks':
                        BacklinksScreen.show(context, _currentNote);
                      case 'versions':
                        _openVersionHistory();
                      case 'delete':
                        context
                            .read<NoteProvider>()
                            .deleteNote(_currentNote.id);
                        Navigator.of(context).pop();
                    }
                  },
                  itemBuilder: (ctx) => [
                    const PopupMenuItem(
                      value: 'backlinks',
                      child: Row(
                        children: [
                          Icon(Icons.hub_outlined),
                          SizedBox(width: 8),
                          Flexible(
                            child: Text(
                              'Backlinks & Links',
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const PopupMenuItem(
                      value: 'versions',
                      child: Row(
                        children: [
                          Icon(Icons.history),
                          SizedBox(width: 8),
                          Flexible(
                            child: Text(
                              'Version History',
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const PopupMenuDivider(),
                    const PopupMenuItem(
                      value: 'delete',
                      child: Row(
                        children: [
                          Icon(Icons.delete_outline, color: Colors.red),
                          SizedBox(width: 8),
                          Flexible(
                            child: Text(
                              'Delete Note',
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(color: Colors.red),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ],
            ),
      body: Stack(
        children: [
          Column(
            children: [
              Expanded(
                child: ListView(
                  controller: _pageScrollController,
                  padding: EdgeInsets.symmetric(
                    horizontal: _isFocusMode ? 24 : 20,
                    vertical: _isFocusMode ? 28 : 8,
                  ),
                  children: [
                    if (_isFocusMode) const SizedBox(height: 24),

                    // Title Field
                    TextField(
                      controller: _titleController,
                      textCapitalization: TextCapitalization.sentences,
                      style: theme.textTheme.headlineMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                        color: textColor,
                      ),
                      decoration: InputDecoration(
                        hintText: 'Note Title...',
                        hintStyle: TextStyle(
                          color: hintColor,
                          fontWeight: FontWeight.bold,
                        ),
                        border: InputBorder.none,
                        enabledBorder: InputBorder.none,
                        focusedBorder: InputBorder.none,
                        filled: false,
                        contentPadding: EdgeInsets.zero,
                      ),
                    ),

                    // Inline Tag Chips (hidden in distraction-free focus mode)
                    if (!_isFocusMode && noteTags.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: noteTags
                            .map((t) => TagChipWidget(tag: t, compact: true))
                            .toList(),
                      ),
                      const SizedBox(height: 12),
                    ],

                    // Legacy SQLite progressive checklist: only shown for existing
                    // notes that already contain persisted legacy checklist rows.
                    if (!_isFocusMode && _showLegacyChecklist) ...[
                      ProgressiveChecklistContainer(
                        controller: _checklistProvider,
                        title: 'Progressive Checklist',
                        isVisible: _isLegacyChecklistVisible,
                        onToggleVisibility: () => setState(
                          () => _isLegacyChecklistVisible =
                              !_isLegacyChecklistVisible,
                        ),
                        onChanged: () => _autoSave(),
                        margin: const EdgeInsets.only(top: 8, bottom: 12),
                      ),
                    ],

                    const Divider(height: 24),

                    // Quill Rich Text Editor
                    quill.QuillEditor(
                      controller: _quillController,
                      focusNode: _editorFocusNode,
                      scrollController: _editorScrollController,
                      config: quill.QuillEditorConfig(
                        placeholder:
                            'Write thoughts, #tags, or [[Wiki Links]]...',
                        autoFocus: false,
                        expands: false,
                        scrollable: false,
                        padding: EdgeInsets.zero,
                        textCapitalization: TextCapitalization.sentences,
                        onTapDown: (details, _) =>
                            _isPointInsideChecklistEmbed(details.globalPosition),
                        onTapUp: (details, getPositionForOffset) {
                          if (_isPointInsideChecklistEmbed(
                              details.globalPosition)) {
                            return true;
                          }
                          final tappedPos =
                              getPositionForOffset(details.globalPosition);
                          final hit =
                              EditorFormattingHelper.findWikiLinkAtOffset(
                            _quillController.document,
                            tappedPos.offset,
                          );
                          if (hit != null) {
                            unawaited(_openWikiLink(hit));
                            return true;
                          }
                          return false;
                        },
                        onLaunchUrl: (url) {
                          if (url.startsWith(kWikiLinkUriPrefix)) {
                            unawaited(
                              _openWikiLink(WikiLinkHit(uri: url, title: '')),
                            );
                          }
                        },
                        customRecognizerBuilder: (attr, node) {
                          if (attr.key == quill.Attribute.link.key) {
                            final val = attr.value?.toString() ?? '';
                            if (val.startsWith(kWikiLinkUriPrefix)) {
                              return TapGestureRecognizer()
                                ..onTap = () => unawaited(
                                      _openWikiLink(
                                        WikiLinkHit(
                                          uri: val,
                                          title: node.toPlainText().trim(),
                                        ),
                                      ),
                                    );
                            }
                          }
                          return null;
                        },
                        onSingleLongTapStart: (details, _) =>
                            _isPointInsideChecklistEmbed(details.globalPosition),
                        onSingleLongTapMoveUpdate: (details, _) =>
                            _isPointInsideChecklistEmbed(details.globalPosition),
                        onSingleLongTapEnd: (details, _) =>
                            _isPointInsideChecklistEmbed(details.globalPosition),
                        // ignore: experimental_member_use
                        onKeyPressed: (event, node) {
                          if (event is KeyDownEvent &&
                              event.logicalKey == LogicalKeyboardKey.backspace &&
                              _quillController.selection.isCollapsed &&
                              _quillController.selection.baseOffset == 0) {
                            if (EditorFormattingHelper
                                .stepOutNestedListAtStartOfDocument(
                              _quillController,
                            )) {
                              return KeyEventResult.handled;
                            }
                          }
                          if (event is KeyDownEvent &&
                              event.logicalKey == LogicalKeyboardKey.tab &&
                              HardwareKeyboard.instance.isShiftPressed &&
                              node is quill.Line) {
                            final block = node.parent;
                            final attrs = block is quill.Block
                                ? block.style.attributes
                                : node.style.attributes;
                            if (attrs.containsKey(quill.Attribute.list.key)) {
                              EditorFormattingHelper.indentSelection(
                                _quillController,
                                false,
                              );
                              return KeyEventResult.handled;
                            }
                          }
                          return null;
                        },
                        embedBuilders: [
                          _checklistEmbedBuilder,
                          const NoteImageEmbedBuilder(),
                          const HorizontalRuleEmbedBuilder(),
                        ],
                        unknownEmbedBuilder: const FallbackEmbedBuilder(),
                        customStyles: _buildCustomStyles(
                          context,
                          theme,
                          isDark,
                          isAmoled,
                        ),
                        customStyleBuilder: (attr) {
                          if (attr == quill.Attribute.checked) {
                            return const TextStyle(
                              decoration: TextDecoration.lineThrough,
                            );
                          }
                          if (attr.key == quill.Attribute.link.key &&
                              (attr.value
                                      ?.toString()
                                      .startsWith(kWikiLinkUriPrefix) ??
                                  false)) {
                            return TextStyle(
                              color: colorScheme.primary,
                              decoration: TextDecoration.underline,
                              fontWeight: FontWeight.w500,
                            );
                          }
                          return const TextStyle();
                        },
                        // ignore: experimental_member_use
                        customLeadingBlockBuilder: (node, config) =>
                            buildCustomLeadingBlock(
                          context,
                          node,
                          config,
                          defaultTextColor: textColor,
                          baseFontSize: _baseFontSize,
                          lineHeightMultiplier: _baseLineHeight,
                          isReadOnly: _quillController.readOnly,
                          onProgressiveCheckChanged:
                              (lineOffset, percentage, comment) {
                            EditorFormattingHelper.updateChecklistLineProgress(
                              _quillController,
                              lineOffset,
                              percentage,
                              comment: comment,
                            );
                          },
                        ),
                      ),
                    ),
                    const SizedBox(height: 120),
                  ],
                ),
              ),

              // Redesigned Formatting Toolbar (hidden in Focus Mode)
              if (!_isFocusMode)
                KineticEditorToolbar(
                  controller: _quillController,
                  editorFocusNode: _editorFocusNode,
                  onAddChecklist: _addChecklistAtCursor,
                  onShowAllChecklists: () => _setAllChecklistsVisibility(true),
                  onHideAllChecklists: () => _setAllChecklistsVisibility(false),
                  onPickGalleryImage: () => _pickImage(ImageSource.gallery),
                  onTakePhoto: () => _pickImage(ImageSource.camera),
                  onDrawSketch: _drawSketch,
                  onRunOcr: _showOcrPicker,
                  onInsertWikiLink: _insertWikiLink,
                  onShowCodeInsertDialog: _showCodeInsertDialog,
                  onToggleCodeBlock: _toggleCodeBlock,
                  onToggleFocusMode: () => setState(() => _isFocusMode = true),
                ),
            ],
          ),

          // Floating Exit Focus Mode Pill
          if (_isFocusMode)
            Positioned(
              top: 0,
              right: 16,
              child: SafeArea(
                child: Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Material(
                    color: colorScheme.surfaceContainerHigh
                        .withValues(alpha: 0.9),
                    elevation: 2,
                    borderRadius: BorderRadius.circular(24),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(24),
                      onTap: () => setState(() => _isFocusMode = false),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.fullscreen_exit_rounded,
                              size: 18,
                              color: colorScheme.primary,
                            ),
                            const SizedBox(width: 6),
                            Text(
                              'Exit Focus',
                              style: theme.textTheme.labelMedium?.copyWith(
                                color: colorScheme.primary,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
