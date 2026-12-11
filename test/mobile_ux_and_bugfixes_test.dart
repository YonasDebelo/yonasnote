import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_quill/flutter_quill.dart' as quill;
import 'package:flutter_test/flutter_test.dart';
import 'package:image_cropper/image_cropper.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path/path.dart' as p;
import 'package:provider/provider.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:kinetic_notes/database/database_helper.dart';
import 'package:kinetic_notes/models/checklist_item.dart';
import 'package:kinetic_notes/models/enums.dart';
import 'package:kinetic_notes/models/folder.dart';
import 'package:kinetic_notes/models/note.dart';
import 'package:kinetic_notes/models/tag.dart';
import 'package:kinetic_notes/providers/checklist_provider.dart';
import 'package:kinetic_notes/providers/folder_provider.dart';
import 'package:kinetic_notes/providers/link_provider.dart';
import 'package:kinetic_notes/providers/note_provider.dart';
import 'package:kinetic_notes/providers/tag_provider.dart';
import 'package:kinetic_notes/providers/theme_provider.dart';
import 'package:kinetic_notes/providers/version_provider.dart';
import 'package:kinetic_notes/screens/home_screen.dart';
import 'package:kinetic_notes/screens/note_editor_screen.dart';
import 'package:kinetic_notes/screens/search_screen.dart';
import 'package:kinetic_notes/services/auth_service.dart';
import 'package:kinetic_notes/services/editor_formatting_helper.dart';
import 'package:kinetic_notes/services/image_service.dart';
import 'package:kinetic_notes/widgets/editor/platform_image_io.dart';
import 'package:kinetic_notes/widgets/folder_tree_widget.dart';

final Uint8List _valid1x1PngBytes = Uint8List.fromList(<int>[
  0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, //
  0x00, 0x00, 0x00, 0x0D, 0x49, 0x48, 0x44, 0x52, //
  0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01, //
  0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4, //
  0x89, 0x00, 0x00, 0x00, 0x0A, 0x49, 0x44, 0x41, //
  0x54, 0x78, 0x9C, 0x63, 0x00, 0x01, 0x00, 0x00, //
  0x05, 0x00, 0x01, 0x0D, 0x0A, 0x2D, 0xB4, 0x00, //
  0x00, 0x00, 0x00, 0x49, 0x45, 0x4E, 0x44, 0xAE, //
  0x42, 0x60, 0x82,
]);

class _FakeNoteProvider extends NoteProvider {
  _FakeNoteProvider(List<Note> initialNotes) {
    for (final note in initialNotes) {
      _store[note.id] = note;
    }
  }

  final Map<String, Note> _store = {};

  @override
  List<Note> get allNotes => List.unmodifiable(_store.values.toList());

  @override
  List<Note> get notes => super.searchQuery.isEmpty
      ? List.unmodifiable(_store.values.toList())
      : _store.values
          .where(
            (n) =>
                n.title.toLowerCase().contains(searchQuery.toLowerCase()) ||
                n.content.toLowerCase().contains(searchQuery.toLowerCase()),
          )
          .toList();

  @override
  List<Note> notesForFolder(String? folderId, {Folder? folder}) {
    if (folderId == null) {
      return _store.values.where((n) => n.folderId == null).toList();
    }
    return _store.values.where((n) => n.folderId == folderId).toList();
  }

  @override
  List<Note> sortedNotesForFolder(String? folderId, {Folder? folder}) {
    final list = notesForFolder(folderId, folder: folder);
    list.sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    return list;
  }

  @override
  Note? getNoteById(String id) => _store[id];

  @override
  Future<void> loadNotes() async {}

  @override
  Future<Note> createNote({
    required String title,
    String content = '[{"insert":"\\n"}]',
    String? folderId,
    int color = 0xFFFFFFFF,
  }) async {
    final note = Note.create(
      title: title.isEmpty ? 'Untitled Note' : title,
      content: content,
      folderId: folderId,
      color: color,
    );
    _store[note.id] = note;
    notifyListeners();
    return note;
  }

  @override
  Future<void> updateNote(Note note, {bool snapshotVersion = false}) async {
    _store[note.id] = note.copyWith(updatedAt: DateTime.now());
    notifyListeners();
  }
}

class _FakeFolderProvider extends FolderProvider {
  _FakeFolderProvider(List<Folder> initialFolders) {
    _items.addAll(initialFolders);
  }

  final List<Folder> _items = [];
  Folder? _active;
  final Set<String> _unlocked = {};

  @override
  List<Folder> get folders => List.unmodifiable(_items);

  @override
  Folder? get currentFolder => _active;

  @override
  bool isFolderLocked(Folder folder) =>
      folder.isLocked && !_unlocked.contains(folder.id);

  @override
  void unlockFolder(String folderId) {
    _unlocked.add(folderId);
    notifyListeners();
  }

  @override
  void lockFolder(String folderId) {
    _unlocked.remove(folderId);
    notifyListeners();
  }

  @override
  List<Folder> get rootFolders =>
      _items.where((f) => f.parentId == null).toList();

  @override
  List<Folder> childrenOf(String parentId) =>
      _items.where((f) => f.parentId == parentId).toList();

  @override
  Folder? getFolderById(String id) {
    for (final f in _items) {
      if (f.id == id) return f;
    }
    return null;
  }

  @override
  void setCurrentFolder(Folder? folder) {
    _active = folder;
    notifyListeners();
  }

  @override
  void navigateToFolder(String? folderId) {
    _active = folderId == null ? null : getFolderById(folderId);
    notifyListeners();
  }

  @override
  Future<void> loadFolders() async {}

  @override
  Future<Folder> createFolder({
    required String name,
    String? parentId,
    int color = 0xFF3F51B5,
    String icon = 'folder',
    LockType lockType = LockType.none,
    String? lockPin,
    bool isSmart = false,
    String? smartTag,
  }) async {
    final folder = Folder.create(
      name: name,
      parentId: parentId,
      color: color,
      icon: icon,
      isLocked: lockType != LockType.none,
      lockType: lockType,
      pinHash: lockPin != null ? AuthService.instance.hashPin(lockPin) : null,
      sortOrder: _items.length,
      isSmart: isSmart,
      smartTag: smartTag,
    );
    _items.add(folder);
    notifyListeners();
    return folder;
  }
}

class _FakeTagProvider extends TagProvider {
  @override
  Future<void> loadTags() async {}

  @override
  Future<List<Tag>> loadTagsForNote(String noteId) async => const [];

  @override
  Future<void> syncTagsFromContent(String noteId, String content) async {}
}

Future<void> _pumpUntil(
  WidgetTester tester,
  bool Function() condition, {
  int maxIterations = 80,
}) async {
  for (var i = 0; i < maxIterations; i++) {
    if (condition()) return;
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 25)),
    );
    await tester.pump();
  }
}

class _InMemoryLinkProvider extends LinkProvider {
  @override
  Future<void> syncLinksFromContent(
    String sourceNoteId,
    String content,
    List<Note> allNotes,
  ) async {}

  @override
  Future<Note?> resolveWikiLinkTarget({
    required String sourceNoteId,
    String? linkUri,
    String? linkTitle,
    required List<Note> allNotes,
  }) async {
    if (linkUri != null && linkUri.startsWith(kWikiLinkUriPrefix)) {
      final targetId = linkUri.substring(kWikiLinkUriPrefix.length).trim();
      for (final note in allNotes) {
        if (note.id == targetId) return note;
      }
      return null;
    }
    final normalized = (linkTitle ?? '').trim().toLowerCase();
    for (final note in allNotes) {
      if (note.id != sourceNoteId &&
          note.title.trim().toLowerCase() == normalized) {
        return note;
      }
    }
    return null;
  }
}

Widget _wrapWithProviders({
  required Widget home,
  FolderProvider? folderProvider,
  NoteProvider? noteProvider,
  LinkProvider? linkProvider,
  Size viewport = const Size(390, 844),
}) {
  final themeProvider = ThemeProvider()..setThemeMode(ThemeMode.light);
  return MultiProvider(
    providers: [
      ChangeNotifierProvider<ThemeProvider>.value(value: themeProvider),
      ChangeNotifierProvider<FolderProvider>.value(
        value: folderProvider ?? _FakeFolderProvider([]),
      ),
      ChangeNotifierProvider<NoteProvider>.value(
        value: noteProvider ?? _FakeNoteProvider([]),
      ),
      ChangeNotifierProvider<TagProvider>(create: (_) => _FakeTagProvider()),
      ChangeNotifierProvider<LinkProvider>.value(
        value: linkProvider ?? LinkProvider(),
      ),
      ChangeNotifierProvider(create: (_) => VersionProvider()),
      ChangeNotifierProvider(create: (_) => ChecklistProvider()),
    ],
    child: MediaQuery(
      data: MediaQueryData(size: viewport),
      child: MaterialApp(
        theme: themeProvider.lightTheme,
        darkTheme: themeProvider.darkTheme,
        home: home,
      ),
    ),
  );
}

void main() {
  group('A. Image Insertion Pipeline & Error Handling', () {
    late Directory tempDir;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('yonas_img_test_');
    });

    tearDown(() async {
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    });

    test('Valid pick + crop saves permanently and handles cancellation', () async {
      final picked = File(p.join(tempDir.path, 'source.png'));
      await picked.writeAsBytes(_valid1x1PngBytes, flush: true);
      final cropped = File(p.join(tempDir.path, 'cropped.png'));
      await cropped.writeAsBytes(_valid1x1PngBytes, flush: true);

      final service = ImageService.forTesting(
        pickHandler: (_) async => XFile(picked.path),
        cropHandler: (_) async => CroppedFile(cropped.path),
        documentsDirectoryProvider: () async => tempDir,
        tempDirectoryProvider: () async => tempDir,
      );

      final pickedFile = await service.pickImage(ImageSource.gallery);
      expect(pickedFile, isNotNull);
      final croppedFile = await service.cropImage(pickedFile!.path);
      expect(croppedFile, isNotNull);
      final savedPath = await service.saveImagePermanently(croppedFile!);
      expect(File(savedPath).existsSync(), isTrue);
      expect(savedPath, contains('note_images'));

      // Cancellation returns null cleanly without throwing
      final cancelService = ImageService.forTesting(
        pickHandler: (_) async => null,
        documentsDirectoryProvider: () async => tempDir,
        tempDirectoryProvider: () async => tempDir,
      );
      expect(await cancelService.pickImage(ImageSource.gallery), isNull);
    });

    test('Rejects corrupted, zero-byte, and inaccessible URI images cleanly', () async {
      final badFile = File(p.join(tempDir.path, 'corrupt.jpg'));
      await badFile.writeAsBytes(utf8.encode('not-an-image'), flush: true);

      final emptyFile = File(p.join(tempDir.path, 'empty.png'));
      await emptyFile.writeAsBytes(const [], flush: true);

      final corruptService = ImageService.forTesting(
        pickHandler: (_) async => XFile(badFile.path),
        documentsDirectoryProvider: () async => tempDir,
        tempDirectoryProvider: () async => tempDir,
      );
      await expectLater(
        corruptService.pickImage(ImageSource.gallery),
        throwsA(isA<ImageServiceException>()),
      );

      final emptyService = ImageService.forTesting(
        pickHandler: (_) async => XFile(emptyFile.path),
        documentsDirectoryProvider: () async => tempDir,
        tempDirectoryProvider: () async => tempDir,
      );
      await expectLater(
        emptyService.pickImage(ImageSource.gallery),
        throwsA(isA<ImageServiceException>()),
      );

      final uriErrorService = ImageService.forTesting(
        pickHandler: (_) async =>
            throw PlatformException(code: 'no_valid_image_uri'),
        documentsDirectoryProvider: () async => tempDir,
        tempDirectoryProvider: () async => tempDir,
      );
      await expectLater(
        uriErrorService.pickImage(ImageSource.gallery),
        throwsA(isA<ImageServiceException>()),
      );
    });

    test('Materializes readable content:// XFile bytes into staged local file', () async {
      final service = ImageService.forTesting(
        pickHandler: (_) async => XFile.fromData(
          _valid1x1PngBytes,
          name: 'photo.png',
          path: 'content://media/external/images/media/42',
        ),
        documentsDirectoryProvider: () async => tempDir,
        tempDirectoryProvider: () async => tempDir,
      );

      final result = await service.pickImage(ImageSource.gallery);
      expect(result, isNotNull);
      expect(result!.existsSync(), isTrue);
      expect(result.path.startsWith('content://'), isFalse);
    });

    testWidgets(
      'NoteEditorScreen inserts picked image preserving text and survives failures/cancellation',
      (tester) async {
        final sourceFile = File(p.join(tempDir.path, 'pic.png'));
        sourceFile.writeAsBytesSync(_valid1x1PngBytes, flush: true);

        final successService = ImageService.forTesting(
          pickHandler: (_) async => XFile(sourceFile.path),
          cropHandler: (_) async => null, // User skipped/cancelled cropper
          documentsDirectoryProvider: () async => tempDir,
          tempDirectoryProvider: () async => tempDir,
          imageValidator: (bytes) async =>
              bytes.length >= 4 && bytes[0] == 0x89 && bytes[1] == 0x50,
        );

        final note = Note.create(
          title: 'Image Test',
          content: jsonEncode([
            {'insert': 'Before text After text\n'},
          ]),
        );

        await tester.pumpWidget(
          _wrapWithProviders(
            home: NoteEditorScreen(note: note, imageService: successService),
            noteProvider: _FakeNoteProvider([note]),
          ),
        );
        await tester.pumpAndSettle();

        final editor =
            tester.widget<quill.QuillEditor>(find.byType(quill.QuillEditor));
        editor.controller.updateSelection(
          const TextSelection.collapsed(offset: 12),
          quill.ChangeSource.local,
        );

        // Open Media menu and pick Gallery image
        final mediaMenu = find.byTooltip('Insert Media, Sketch & OCR');
        await tester.ensureVisible(mediaMenu);
        await tester.pumpAndSettle();
        await tester.tap(mediaMenu);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Insert Image from Gallery'));
        await tester.pumpAndSettle();
        await _pumpUntil(
          tester,
          () => editor.controller.document.toDelta().toList().any(
                (op) => op.data is Map && (op.data as Map).containsKey('image'),
              ),
        );
        await tester.pumpAndSettle();

        final ops = editor.controller.document.toDelta().toList();
        expect(
          ops.any((op) => op.data is Map && (op.data as Map).containsKey('image')),
          isTrue,
        );
        final plain = editor.controller.document.toPlainText();
        expect(plain, contains('Before text '));
        expect(plain, contains('After text'));
        expect(tester.takeException(), isNull);

        // Cleanly unmount first editor (cancels debounce timer)
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpAndSettle();

        // Now verify failed pick shows SnackBar and never crashes
        final failingService = ImageService.forTesting(
          pickHandler: (_) async =>
              throw PlatformException(code: 'no_valid_image_uri'),
          documentsDirectoryProvider: () async => tempDir,
          tempDirectoryProvider: () async => tempDir,
        );
        await tester.pumpWidget(
          _wrapWithProviders(
            home: NoteEditorScreen(note: note, imageService: failingService),
            noteProvider: _FakeNoteProvider([note]),
          ),
        );
        await tester.pumpAndSettle();

        await tester.ensureVisible(mediaMenu);
        await tester.pumpAndSettle();
        await tester.tap(mediaMenu);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Insert Image from Gallery'));
        await tester.pumpAndSettle();
        await _pumpUntil(
          tester,
          () => find
              .text('The selected image URI could not be accessed.')
              .evaluate()
              .isNotEmpty,
        );
        await tester.pumpAndSettle();

        expect(
          find.text('The selected image URI could not be accessed.'),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets('buildPlatformImage handles invalid/content/missing paths gracefully', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Column(
              children: [
                buildPlatformImage(''),
                buildPlatformImage('content://media/external/images/1'),
                buildPlatformImage(p.join(tempDir.path, 'does_not_exist.png')),
              ],
            ),
          ),
        ),
      );
      expect(find.text('Image unavailable'), findsNWidgets(3));
      expect(tester.takeException(), isNull);
    });
  });

  group('B, C, D. Folder-First Home, Contextual Creation & Locked Folders', () {
    testWidgets(
      'Home screen shows only root folders and root notes, supports contextual + New Folder, and keeps locked folder names visible',
      (tester) async {
        final rootFolder = Folder.create(name: 'Work');
        final nestedFolder = Folder.create(
          name: 'Projects',
          parentId: rootFolder.id,
        );
        final lockedFolder = Folder.create(
          name: 'Private Vault',
          isLocked: true,
          lockType: LockType.pin,
          pinHash: AuthService.instance.hashPin('1234'),
        );
        final hiddenChildOfLocked = Folder.create(
          name: 'Secret Subfolder',
          parentId: lockedFolder.id,
        );

        final rootNote = Note.create(
          title: 'Root Scratchpad',
          folderId: null,
          content: '[{"insert":"Root note body\\n"}]',
        );
        final workNote = Note.create(
          title: 'Work Agenda',
          folderId: rootFolder.id,
          content: '[{"insert":"Work body\\n"}]',
        );
        final nestedNote = Note.create(
          title: 'Nested Spec',
          folderId: nestedFolder.id,
          content: '[{"insert":"Nested body\\n"}]',
        );
        final lockedNote = Note.create(
          title: 'Vault Secret',
          folderId: lockedFolder.id,
          content: '[{"insert":"Top secret body\\n"}]',
        );

        final folderProvider = _FakeFolderProvider([
          rootFolder,
          nestedFolder,
          lockedFolder,
          hiddenChildOfLocked,
        ]);
        final noteProvider = _FakeNoteProvider([
          rootNote,
          workNote,
          nestedNote,
          lockedNote,
        ]);

        await tester.pumpWidget(
          _wrapWithProviders(
            home: const HomeScreen(),
            folderProvider: folderProvider,
            noteProvider: noteProvider,
          ),
        );
        await tester.pumpAndSettle();

        // No global All Notes screen on startup
        expect(find.text('All Notes'), findsNothing);
        // Root folders + root notes visible
        expect(find.text('Work'), findsOneWidget);
        expect(find.text('Root Scratchpad'), findsOneWidget);
        // Locked folder name IS visible with lock indicator (never masked as ●●●●●)
        expect(find.text('Private Vault'), findsOneWidget);
        expect(find.byIcon(Icons.lock), findsWidgets);
        expect(find.textContaining('●●●●●'), findsNothing);
        // Folder notes and nested folders are NOT exposed on root home
        expect(find.text('Work Agenda'), findsNothing);
        expect(find.text('Projects'), findsNothing);
        expect(find.text('Nested Spec'), findsNothing);
        expect(find.text('Vault Secret'), findsNothing);
        expect(find.text('Secret Subfolder'), findsNothing);

        // Contextual + New Folder at root creates top-level folder without parent selector
        await tester.tap(find.text('+ New Folder'));
        await tester.pumpAndSettle();
        expect(find.text('Parent Folder'), findsNothing);
        await tester.enterText(
          find.widgetWithText(TextFormField, 'Enter folder name...'),
          'Personal',
        );
        await tester.tap(find.text('Create'));
        await tester.pumpAndSettle();

        expect(find.text('Personal'), findsOneWidget);
        expect(
          folderProvider.rootFolders.any((f) => f.name == 'Personal' && f.parentId == null),
          isTrue,
        );

        // Open Work folder -> shows immediate child folder (Projects) and Work's note (Work Agenda)
        await tester.tap(find.text('Work'));
        await tester.pumpAndSettle();
        expect(find.text('Projects'), findsOneWidget);
        expect(find.text('Work Agenda'), findsOneWidget);
        expect(find.text('Root Scratchpad'), findsNothing);
        expect(find.text('Nested Spec'), findsNothing);

        // Contextual + New Folder inside Work creates child of Work automatically
        await tester.tap(find.text('+ New Folder'));
        await tester.pumpAndSettle();
        expect(find.text('Inside "Work"'), findsOneWidget);
        expect(find.text('Parent Folder'), findsNothing);
        await tester.enterText(
          find.widgetWithText(TextFormField, 'Enter folder name...'),
          'Q4 Reports',
        );
        await tester.tap(find.text('Create'));
        await tester.pumpAndSettle();

        expect(find.text('Q4 Reports'), findsOneWidget);
        expect(
          folderProvider
              .childrenOf(rootFolder.id)
              .any((f) => f.name == 'Q4 Reports' && f.parentId == rootFolder.id),
          isTrue,
        );

        // Navigate into nested Projects folder -> shows only Nested Spec
        await tester.tap(find.text('Projects'));
        await tester.pumpAndSettle();
        expect(find.text('Nested Spec'), findsOneWidget);
        expect(find.text('Work Agenda'), findsNothing);

        // Navigate back Home and verify locked folder prompts PIN before revealing contents
        await tester.tap(find.text('Home').first);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Private Vault'));
        await tester.pumpAndSettle();

        expect(find.text('Enter PIN to unlock'), findsOneWidget);
        expect(find.text('Vault Secret'), findsNothing);

        // Enter PIN 1234 -> unlocks and reveals Vault Secret & Secret Subfolder
        for (final digit in ['1', '2', '3', '4']) {
          await tester.tap(find.widgetWithText(OutlinedButton, digit));
        }
        await tester.pumpAndSettle();
        expect(find.text('Vault Secret'), findsOneWidget);
        expect(find.text('Secret Subfolder'), findsOneWidget);
      },
    );

    testWidgets('FolderTreeWidget shows locked folder name alongside lock icon', (tester) async {
      final treeProvider = FolderTreeProvider();
      treeProvider.setFolders([
        Folder.create(
          name: 'Confidential',
          isLocked: true,
          lockType: LockType.pin,
        ),
      ]);

      await tester.pumpWidget(
        ChangeNotifierProvider<FolderTreeProvider>.value(
          value: treeProvider,
          child: const MaterialApp(
            home: Scaffold(body: FolderTreeWidget()),
          ),
        ),
      );

      expect(find.text('Confidential'), findsOneWidget);
      expect(find.text('●●●●●'), findsNothing);
      expect(find.byIcon(Icons.lock), findsOneWidget);
    });

    testWidgets('SearchScreen hides preview for notes inside locked folders', (tester) async {
      final lockedFolder = Folder.create(
        name: 'Private',
        isLocked: true,
        lockType: LockType.pin,
        pinHash: AuthService.instance.hashPin('9999'),
      );
      final secretNote = Note.create(
        title: 'Secret Plan',
        folderId: lockedFolder.id,
        content: '[{"insert":"Sensitive secret body\\n"}]',
      );
      final folderProvider = _FakeFolderProvider([lockedFolder]);
      final noteProvider = _FakeNoteProvider([secretNote]);

      await tester.pumpWidget(
        _wrapWithProviders(
          home: const SearchScreen(),
          folderProvider: folderProvider,
          noteProvider: noteProvider,
        ),
      );
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField), 'Secret');
      await tester.pumpAndSettle();

      expect(find.text('Secret Plan'), findsOneWidget);
      expect(find.text('🔒 Protected content'), findsOneWidget);
      expect(find.textContaining('Sensitive secret body'), findsNothing);
    });
  });

  group('E. Mobile List Indent & Outdent Controls', () {
    testWidgets(
      'Mobile toolbar exposes Indent/Outdent in lists, supports sub-bullets under numbered lists, and preserves numbering',
      (tester) async {
        final deltaJson = [
          {'insert': 'Main one'},
          {'insert': '\n', 'attributes': {'list': 'ordered'}},
          {'insert': 'Sub item'},
          {'insert': '\n', 'attributes': {'list': 'ordered'}},
        ];
        final note = Note.create(
          title: 'Mobile Sub-Bullets',
          content: jsonEncode(deltaJson),
        );

        await tester.pumpWidget(
          _wrapWithProviders(
            home: NoteEditorScreen(note: note),
            noteProvider: _FakeNoteProvider([note]),
            viewport: const Size(360, 740),
          ),
        );
        await tester.pumpAndSettle();

        final editor =
            tester.widget<quill.QuillEditor>(find.byType(quill.QuillEditor));
        final controller = editor.controller;

        // Place cursor on "Sub item" (offset 9)
        controller.updateSelection(
          const TextSelection.collapsed(offset: 9),
          quill.ChangeSource.local,
        );
        await tester.pumpAndSettle();

        // Contextual mobile controls are immediately discoverable without scrolling
        expect(find.byTooltip('Indent List Item'), findsOneWidget);
        expect(find.byTooltip('Outdent List Item'), findsOneWidget);
        expect(tester.takeException(), isNull);

        // Tap Indent -> indents to Level 2 (indent: 1)
        await tester.tap(find.byTooltip('Indent List Item'));
        await tester.pumpAndSettle();
        expect(
          EditorFormattingHelper.currentIndentLevel(controller),
          equals(1),
        );
        expect(find.text('Level 2'), findsOneWidget);

        // Switch nested item to bullet (sub-bullet under 1.)
        await tester.tap(find.byTooltip('Switch to Bullet List'));
        await tester.pumpAndSettle();

        final blocksAfterSubBullet =
            controller.document.root.children.whereType<quill.Block>().toList();
        expect(
          blocksAfterSubBullet[1].style.attributes[quill.Attribute.list.key]?.value,
          equals('bullet'),
        );
        expect(
          blocksAfterSubBullet[1].style.attributes[quill.Attribute.indent.key]?.value,
          equals(1),
        );

        // Tap Outdent -> steps back to Level 1 and restores parent ordered (2.)
        await tester.tap(find.byTooltip('Outdent List Item'));
        await tester.pumpAndSettle();

        expect(
          EditorFormattingHelper.currentIndentLevel(controller),
          equals(0),
        );
        expect(
          find.descendant(
            of: find.byType(quill.QuillEditor),
            matching: find.text('2.'),
          ),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
      },
    );
  });

  group('F. Wiki-Link Tap Navigation & Relationship Integrity', () {
    testWidgets(
      'Tapping a wiki-link opens the target note and handles deleted targets gracefully',
      (tester) async {
        final target = Note.create(
          title: 'Destination Note',
          content: '[{"insert":"Welcome to destination\\n"}]',
        );
        final missingId = 'missing-note-id-999';
        final sourceDelta = [
          {'insert': 'Open '},
          {
            'insert': '[[Destination Note]]',
            'attributes': {'link': '$kWikiLinkUriPrefix${target.id}'},
          },
          {'insert': ' or '},
          {
            'insert': '[[Deleted Note]]',
            'attributes': {'link': '$kWikiLinkUriPrefix$missingId'},
          },
          {'insert': '\n'},
        ];
        final source = Note.create(
          title: 'Origin Note',
          content: jsonEncode(sourceDelta),
        );

        final noteProvider = _FakeNoteProvider([source, target]);
        final linkProvider = _InMemoryLinkProvider();

        await tester.pumpWidget(
          _wrapWithProviders(
            home: NoteEditorScreen(note: source),
            noteProvider: noteProvider,
            linkProvider: linkProvider,
          ),
        );
        await tester.pumpAndSettle();

        // Hit detection locates both valid and deleted wiki links cleanly
        final editor =
            tester.widget<quill.QuillEditor>(find.byType(quill.QuillEditor));
        final validHit = EditorFormattingHelper.findWikiLinkAtOffset(
          editor.controller.document,
          8,
        );
        expect(validHit?.uri, equals('$kWikiLinkUriPrefix${target.id}'));

        final deletedHit = EditorFormattingHelper.findWikiLinkAtOffset(
          editor.controller.document,
          32,
        );
        expect(deletedHit?.uri, equals('$kWikiLinkUriPrefix$missingId'));

        // Helper to compute exact screen coordinates of a substring inside Quill RichText
        Offset centerOfLinkText(String needle) {
          final richFinder = find.byWidgetPredicate(
            (w) => w is RichText && w.text.toPlainText().contains(needle),
          );
          expect(richFinder, findsOneWidget);
          final rich = tester.widget<RichText>(richFinder);
          final renderObj = tester.renderObject(richFinder) as dynamic;
          final full = rich.text.toPlainText();
          final idx = full.indexOf(needle);
          final boxes = renderObj.getBoxesForSelection(
            TextSelection(baseOffset: idx + 2, extentOffset: idx + needle.length - 2),
          ) as List<TextBox>;
          expect(boxes, isNotEmpty);
          final localCenter = boxes.first.toRect().center;
          return (renderObj as RenderBox).localToGlobal(localCenter);
        }

        // Tap missing/deleted wiki link -> SnackBar shown, no crash
        await tester.tapAt(centerOfLinkText('[[Deleted Note]]'));
        await tester.pump();
        await _pumpUntil(
          tester,
          () => find
              .textContaining('could not be found or was deleted')
              .evaluate()
              .isNotEmpty,
        );
        await tester.pumpAndSettle();
        expect(
          find.textContaining('could not be found or was deleted'),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);

        // Tap valid wiki link -> navigates to Destination Note
        await tester.tapAt(centerOfLinkText('[[Destination Note]]'));
        await tester.pump();
        await _pumpUntil(
          tester,
          () => find.text('Destination Note').evaluate().isNotEmpty,
        );
        await tester.pumpAndSettle();

        expect(find.text('Destination Note'), findsOneWidget);
        expect(tester.takeException(), isNull);

        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpAndSettle();
      },
    );
  });

  group('G. SQLite Migration & Link Persistence', () {
    late Directory tempDbDir;

    setUpAll(() {
      sqfliteFfiInit();
      databaseFactory = databaseFactoryFfi;
    });

    setUp(() async {
      tempDbDir = await Directory.systemTemp.createTemp('yonas_sql_test_');
      await databaseFactory.setDatabasesPath(tempDbDir.path);
    });

    tearDown(() async {
      await DatabaseHelper.instance.close();
      if (await tempDbDir.exists()) {
        await tempDbDir.delete(recursive: true);
      }
    });

    test('Migrates legacy v2 DB with NOT NULL folderId while preserving all data and allowing root notes', () async {
      final dbPath = p.join(tempDbDir.path, 'kinetic_notes.db');
      final legacyDb = await openDatabase(
        dbPath,
        version: 2,
        onCreate: (db, version) async {
          await db.execute('''
            CREATE TABLE folders (
              id TEXT PRIMARY KEY, name TEXT NOT NULL, parentId TEXT,
              color INTEGER NOT NULL, icon TEXT NOT NULL,
              isLocked INTEGER NOT NULL DEFAULT 0, lockType TEXT NOT NULL DEFAULT 'none',
              pinHash TEXT, sortOrder INTEGER NOT NULL DEFAULT 0,
              isSmart INTEGER NOT NULL DEFAULT 0, smartTag TEXT,
              createdAt TEXT NOT NULL, updatedAt TEXT NOT NULL
            )
          ''');
          await db.execute('''
            CREATE TABLE notes (
              id TEXT PRIMARY KEY, title TEXT NOT NULL, content TEXT NOT NULL,
              folderId TEXT NOT NULL,
              isLocked INTEGER NOT NULL DEFAULT 0, lockType TEXT NOT NULL DEFAULT 'none',
              pinHash TEXT, isPinned INTEGER NOT NULL DEFAULT 0,
              color INTEGER NOT NULL, sortOrder INTEGER NOT NULL DEFAULT 0,
              createdAt TEXT NOT NULL, updatedAt TEXT NOT NULL,
              FOREIGN KEY (folderId) REFERENCES folders(id) ON DELETE CASCADE
            )
          ''');
          await db.execute('''
            CREATE TABLE tags (id TEXT PRIMARY KEY, name TEXT NOT NULL UNIQUE, color INTEGER NOT NULL, createdAt TEXT NOT NULL)
          ''');
          await db.execute('''
            CREATE TABLE note_tags (
              noteId TEXT NOT NULL, tagId TEXT NOT NULL, PRIMARY KEY (noteId, tagId),
              FOREIGN KEY (noteId) REFERENCES notes(id) ON DELETE CASCADE,
              FOREIGN KEY (tagId) REFERENCES tags(id) ON DELETE CASCADE
            )
          ''');
          await db.execute('''
            CREATE TABLE note_links (
              id TEXT PRIMARY KEY, sourceNoteId TEXT NOT NULL, targetNoteId TEXT NOT NULL, createdAt TEXT NOT NULL,
              FOREIGN KEY (sourceNoteId) REFERENCES notes(id) ON DELETE CASCADE,
              FOREIGN KEY (targetNoteId) REFERENCES notes(id) ON DELETE CASCADE
            )
          ''');
          await db.execute('''
            CREATE TABLE note_versions (
              id TEXT PRIMARY KEY, noteId TEXT NOT NULL, title TEXT NOT NULL, content TEXT NOT NULL,
              versionNumber INTEGER NOT NULL, createdAt TEXT NOT NULL,
              FOREIGN KEY (noteId) REFERENCES notes(id) ON DELETE CASCADE
            )
          ''');
          await db.execute('''
            CREATE TABLE checklist_items (
              id TEXT PRIMARY KEY, noteId TEXT NOT NULL, text TEXT NOT NULL,
              isChecked INTEGER NOT NULL DEFAULT 0, percentage INTEGER NOT NULL DEFAULT 0,
              comment TEXT NOT NULL DEFAULT '', sortOrder INTEGER NOT NULL DEFAULT 0,
              parentId TEXT, createdAt TEXT NOT NULL, updatedAt TEXT NOT NULL,
              FOREIGN KEY (noteId) REFERENCES notes(id) ON DELETE CASCADE
            )
          ''');
        },
      );

      final folder = Folder.create(name: 'Legacy Folder');
      final legacyNote = Note.create(
        title: 'Legacy Note',
        folderId: folder.id,
        content: '[{"insert":"Preserved\\n"}]',
      );
      final tag = Tag.create(name: 'preserved');
      final checklist = ChecklistItem.create(
        noteId: legacyNote.id,
        text: 'Legacy task',
        percentage: 50,
      );
      await legacyDb.insert('folders', folder.toMap());
      await legacyDb.insert('notes', legacyNote.toMap());
      await legacyDb.insert('tags', tag.toMap());
      await legacyDb.insert('note_tags', {'noteId': legacyNote.id, 'tagId': tag.id});
      await legacyDb.insert('checklist_items', checklist.toMap());
      await legacyDb.close();

      // Reopen via DatabaseHelper (migrates folderId to nullable without data loss)
      final reopenedNotes = await DatabaseHelper.instance.getAllNotes();
      expect(reopenedNotes.length, equals(1));
      expect(reopenedNotes.single.id, equals(legacyNote.id));
      expect(reopenedNotes.single.folderId, equals(folder.id));
      expect(
        (await DatabaseHelper.instance.getTagsForNote(legacyNote.id)).single.name,
        equals('preserved'),
      );
      expect(
        (await DatabaseHelper.instance.getChecklistItems(legacyNote.id)).single.percentage,
        equals(50),
      );

      // Root note (folderId == null) can now be persisted and queried cleanly
      final rootNote = Note.create(
        title: 'Root Note',
        folderId: null,
        content: '[{"insert":"At root\\n"}]',
      );
      await DatabaseHelper.instance.insertNote(rootNote);

      final rootNotes = await DatabaseHelper.instance.getRootNotes();
      expect(rootNotes.map((n) => n.id), equals([rootNote.id]));
      final folderNotes = await DatabaseHelper.instance.getNotesByFolder(folder.id);
      expect(folderNotes.map((n) => n.id), equals([legacyNote.id]));
    });

    test('Deduplicates note_links and resolves targets by stable ID even after title rename', () async {
      final source = Note.create(
        title: 'Source',
        content: '[{"insert":"Plain source\\n"}]',
      );
      final target = Note.create(
        title: 'Original Title',
        content: '[{"insert":"Target body\\n"}]',
      );

      final linkDoc = jsonEncode([
        {'insert': 'First '},
        {
          'insert': '[[Original Title]]',
          'attributes': {'link': '$kWikiLinkUriPrefix${target.id}'},
        },
        {'insert': ' and duplicate '},
        {
          'insert': '[[Original Title]]',
          'attributes': {'link': '$kWikiLinkUriPrefix${target.id}'},
        },
        {'insert': '\n'},
      ]);
      final updatedSource = source.copyWith(content: linkDoc);

      await DatabaseHelper.instance.insertNote(updatedSource);
      await DatabaseHelper.instance.insertNote(target);

      final linkProvider = LinkProvider();
      await linkProvider.syncLinksFromContent(
        updatedSource.id,
        linkDoc,
        [updatedSource, target],
      );
      // Syncing a second time must not create duplicate relationships
      await linkProvider.syncLinksFromContent(
        updatedSource.id,
        linkDoc,
        [updatedSource, target],
      );

      final outgoingRows =
          await DatabaseHelper.instance.getNoteLinksForSource(updatedSource.id);
      expect(outgoingRows.length, equals(1));
      expect(outgoingRows.single.targetNoteId, equals(target.id));

      final backlinks = await linkProvider.getBacklinkNotes(target.id);
      expect(backlinks.map((n) => n.id), equals([updatedSource.id]));

      // Even if target note is renamed later, kinetic-note://<id> resolves accurately
      final renamedTarget = target.copyWith(title: 'Renamed Target');
      final resolved = await linkProvider.resolveWikiLinkTarget(
        sourceNoteId: updatedSource.id,
        linkUri: '$kWikiLinkUriPrefix${target.id}',
        linkTitle: 'Original Title',
        allNotes: [updatedSource, renamedTarget],
      );
      expect(resolved?.id, equals(target.id));
    });
  });
}
