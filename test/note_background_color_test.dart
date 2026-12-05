import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_quill/flutter_quill.dart' as quill;
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:kinetic_notes/models/note.dart';
import 'package:kinetic_notes/providers/checklist_provider.dart';
import 'package:kinetic_notes/providers/folder_provider.dart';
import 'package:kinetic_notes/providers/link_provider.dart';
import 'package:kinetic_notes/providers/note_provider.dart';
import 'package:kinetic_notes/providers/tag_provider.dart';
import 'package:kinetic_notes/providers/theme_provider.dart';
import 'package:kinetic_notes/providers/version_provider.dart';
import 'package:kinetic_notes/screens/note_editor_screen.dart';
import 'package:kinetic_notes/theme/app_colors.dart';
import 'package:kinetic_notes/theme/app_theme.dart';

/// In-memory [NoteProvider] for widget tests so [updateNoteColor] and
/// auto-save [updateNote] calls can be verified without SQLite platform channels.
class _InMemoryNoteProvider extends NoteProvider {
  _InMemoryNoteProvider(Note initialNote) {
    _stored[initialNote.id] = initialNote;
  }

  final Map<String, Note> _stored = {};

  Note? latestNote(String id) => _stored[id];

  @override
  Note? getNoteById(String id) => _stored[id];

  @override
  Future<void> updateNote(Note note, {bool snapshotVersion = false}) async {
    _stored[note.id] = note.copyWith(updatedAt: DateTime.now());
    notifyListeners();
  }
}

Widget _wrapEditor({
  required Note note,
  required ThemeMode themeMode,
  bool isAmoled = false,
  NoteProvider? noteProvider,
  ThemeProvider? themeProvider,
}) {
  final activeThemeProvider = themeProvider ?? (ThemeProvider()..setThemeMode(themeMode));
  if (themeProvider == null && isAmoled) {
    activeThemeProvider.setAmoled(true);
  }

  return MultiProvider(
    providers: [
      ChangeNotifierProvider<ThemeProvider>.value(value: activeThemeProvider),
      ChangeNotifierProvider(create: (_) => FolderProvider()),
      ChangeNotifierProvider<NoteProvider>(
        create: (_) => noteProvider ?? NoteProvider(),
      ),
      ChangeNotifierProvider(create: (_) => TagProvider()),
      ChangeNotifierProvider(create: (_) => LinkProvider()),
      ChangeNotifierProvider(create: (_) => VersionProvider()),
      ChangeNotifierProvider(create: (_) => ChecklistProvider()),
    ],
    child: Consumer<ThemeProvider>(
      builder: (context, tp, _) => MediaQuery(
        data: const MediaQueryData(size: Size(390, 844)),
        child: MaterialApp(
          theme: tp.lightTheme,
          darkTheme: tp.darkTheme,
          themeMode: tp.themeMode,
          home: NoteEditorScreen(note: note),
        ),
      ),
    ),
  );
}

void main() {
  group('Note background color rendering and independence', () {
    const selectedColorValue = 0xFF90CAF9; // Blue from AppColors.palette

    testWidgets('Light theme blends selected note color over opaque scaffold background', (tester) async {
      final note = Note.create(
        title: 'Light Colored Note',
        folderId: 'folder-1',
        color: selectedColorValue,
      );

      await tester.pumpWidget(
        _wrapEditor(note: note, themeMode: ThemeMode.light),
      );
      await tester.pumpAndSettle();

      final scaffold = tester.widget<Scaffold>(find.byType(Scaffold));
      final appBar = tester.widget<AppBar>(find.byType(AppBar));
      final expectedBg = Color.alphaBlend(
        const Color(selectedColorValue).withValues(alpha: 0.30),
        AppTheme.lightTheme.scaffoldBackgroundColor,
      );

      expect(scaffold.backgroundColor, equals(expectedBg));
      expect(scaffold.backgroundColor!.a, equals(1.0));
      expect(appBar.backgroundColor, equals(Colors.transparent));

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    });

    testWidgets('Dark theme blends selected note color over opaque scaffold background', (tester) async {
      final note = Note.create(
        title: 'Dark Colored Note',
        folderId: 'folder-1',
        color: selectedColorValue,
      );

      await tester.pumpWidget(
        _wrapEditor(note: note, themeMode: ThemeMode.dark),
      );
      await tester.pumpAndSettle();

      final scaffold = tester.widget<Scaffold>(find.byType(Scaffold));
      final expectedBg = Color.alphaBlend(
        const Color(selectedColorValue).withValues(alpha: 0.24),
        AppTheme.darkTheme.scaffoldBackgroundColor,
      );

      expect(scaffold.backgroundColor, equals(expectedBg));
      expect(scaffold.backgroundColor!.a, equals(1.0));

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    });

    testWidgets('AMOLED theme blends selected note color over opaque Colors.black', (tester) async {
      final note = Note.create(
        title: 'AMOLED Colored Note',
        folderId: 'folder-1',
        color: selectedColorValue,
      );

      await tester.pumpWidget(
        _wrapEditor(note: note, themeMode: ThemeMode.dark, isAmoled: true),
      );
      await tester.pumpAndSettle();

      final scaffold = tester.widget<Scaffold>(find.byType(Scaffold));
      final expectedBg = Color.alphaBlend(
        const Color(selectedColorValue).withValues(alpha: 0.22),
        Colors.black,
      );

      expect(scaffold.backgroundColor, equals(expectedBg));
      expect(scaffold.backgroundColor!.a, equals(1.0));

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    });

    testWidgets('Default note color preserves theme backgrounds in Light, Dark, and AMOLED', (tester) async {
      final defaultNote = Note.create(
        title: 'Default Note',
        folderId: 'folder-1',
      );
      expect(defaultNote.color, equals(0xFFFFFFFF));

      // Light
      await tester.pumpWidget(
        _wrapEditor(note: defaultNote, themeMode: ThemeMode.light),
      );
      await tester.pumpAndSettle();
      expect(
        tester.widget<Scaffold>(find.byType(Scaffold)).backgroundColor,
        equals(AppTheme.lightTheme.scaffoldBackgroundColor),
      );

      // Dark
      await tester.pumpWidget(
        _wrapEditor(note: defaultNote, themeMode: ThemeMode.dark),
      );
      await tester.pumpAndSettle();
      expect(
        tester.widget<Scaffold>(find.byType(Scaffold)).backgroundColor,
        equals(AppTheme.darkTheme.scaffoldBackgroundColor),
      );

      // AMOLED
      await tester.pumpWidget(
        _wrapEditor(note: defaultNote, themeMode: ThemeMode.dark, isAmoled: true),
      );
      await tester.pumpAndSettle();
      expect(
        tester.widget<Scaffold>(find.byType(Scaffold)).backgroundColor,
        equals(Colors.black),
      );

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    });

    testWidgets(
      'Selecting note background color updates full-note background, survives auto-save, and preserves text highlighting',
      (tester) async {
        const highlightHex = '#66FDE047';
        final delta = [
          {
            'insert': 'Highlighted text',
            'attributes': {'background': highlightHex},
          },
          {'insert': ' and plain text\n'},
        ];

        final note = Note.create(
          title: 'Highlight & Background',
          content: jsonEncode(delta),
          folderId: 'folder-1',
        );
        final provider = _InMemoryNoteProvider(note);

        await tester.pumpWidget(
          _wrapEditor(
            note: note,
            themeMode: ThemeMode.light,
            noteProvider: provider,
          ),
        );
        await tester.pumpAndSettle();

        // Initially default light background.
        expect(
          tester.widget<Scaffold>(find.byType(Scaffold)).backgroundColor,
          equals(AppTheme.lightTheme.scaffoldBackgroundColor),
        );

        // Open Note Background Color picker and pick Yellow (index 3 in AppColors.palette).
        await tester.tap(find.byTooltip('Note Background Color'));
        await tester.pumpAndSettle();
        expect(find.text('Note Color'), findsOneWidget);

        final targetPaletteColor = AppColors.palette[3]; // 0xFFFFF59D
        final swatchFinder = find.byWidgetPredicate(
          (w) =>
              w is AnimatedContainer &&
              w.decoration is BoxDecoration &&
              (w.decoration as BoxDecoration).color == targetPaletteColor,
        );
        expect(swatchFinder, findsOneWidget);

        await tester.tap(swatchFinder);
        await tester.pumpAndSettle();

        // Verify note background updated to blended opaque color.
        final expectedBg = Color.alphaBlend(
          targetPaletteColor.withValues(alpha: 0.30),
          AppTheme.lightTheme.scaffoldBackgroundColor,
        );
        final updatedScaffold = tester.widget<Scaffold>(find.byType(Scaffold));
        expect(updatedScaffold.backgroundColor, equals(expectedBg));
        expect(updatedScaffold.backgroundColor!.a, equals(1.0));
        expect(
          provider.latestNote(note.id)?.color,
          equals(targetPaletteColor.toARGB32()),
        );

        // Verify existing text highlight in Quill document is untouched.
        final editor = tester.widget<quill.QuillEditor>(
          find.byType(quill.QuillEditor),
        );
        final opsBeforeEdit = editor.controller.document.toDelta().toList();
        expect(opsBeforeEdit.first.attributes?['background'], equals(highlightHex));

        // Trigger a subsequent content edit and wait past the 1s auto-save debounce.
        await tester.enterText(
          find.byType(TextField).first,
          'Updated Title After Color',
        );
        await tester.pump(const Duration(milliseconds: 1200));
        await tester.pumpAndSettle();

        // Selected note color and text highlight both survive auto-save.
        final persisted = provider.latestNote(note.id)!;
        expect(persisted.title, equals('Updated Title After Color'));
        expect(persisted.color, equals(targetPaletteColor.toARGB32()));
        final persistedOps = quill.Document.fromJson(
          jsonDecode(persisted.content) as List<dynamic>,
        ).toDelta().toList();
        expect(persistedOps.first.attributes?['background'], equals(highlightHex));

        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpAndSettle();
      },
    );
  });

  group('Theme-switching round-trip for note background colors', () {
    const selectedColorValue = 0xFF90CAF9; // Blue from AppColors.palette
    const highlightHex = '#66FDE047';
    const textColorHex = '#FF1976D2';

    testWidgets(
      'Light -> AMOLED Dark -> Light restores exact Light background and preserves Note.color, text colors, and highlights',
      (tester) async {
        final delta = [
          {
            'insert': 'Colored & highlighted',
            'attributes': {
              'color': textColorHex,
              'background': highlightHex,
            },
          },
          {'insert': ' plain\n'},
        ];
        final note = Note.create(
          title: 'AMOLED Round-Trip',
          content: jsonEncode(delta),
          folderId: 'folder-1',
          color: selectedColorValue,
        );
        final noteProvider = _InMemoryNoteProvider(note);
        final themeProvider = ThemeProvider()..setThemeMode(ThemeMode.light);

        final expectedLightBg = Color.alphaBlend(
          const Color(selectedColorValue).withValues(alpha: 0.30),
          AppTheme.lightTheme.scaffoldBackgroundColor,
        );
        final expectedAmoledBg = Color.alphaBlend(
          const Color(selectedColorValue).withValues(alpha: 0.22),
          Colors.black,
        );

        await tester.pumpWidget(
          _wrapEditor(
            note: note,
            themeMode: ThemeMode.light,
            noteProvider: noteProvider,
            themeProvider: themeProvider,
          ),
        );
        await tester.pumpAndSettle();

        // 1. Original Light theme
        expect(
          tester.widget<Scaffold>(find.byType(Scaffold)).backgroundColor,
          equals(expectedLightBg),
        );
        expect(
          tester.widget<TextField>(find.byType(TextField).first).style?.color,
          equals(const Color(0xFF1E1E1E)),
        );
        expect(
          tester
              .widget<quill.QuillEditor>(find.byType(quill.QuillEditor))
              .config
              .customStyles
              ?.color,
          equals(const Color(0xFF1E1E1E)),
        );
        expect(noteProvider.latestNote(note.id)?.color, equals(selectedColorValue));

        // 2. Switch to AMOLED Dark
        themeProvider.setAmoled(true);
        await tester.pumpAndSettle();

        expect(
          tester.widget<Scaffold>(find.byType(Scaffold)).backgroundColor,
          equals(expectedAmoledBg),
        );
        expect(
          tester.widget<TextField>(find.byType(TextField).first).style?.color,
          equals(const Color(0xFFF5F5F5)),
        );
        expect(
          tester
              .widget<quill.QuillEditor>(find.byType(quill.QuillEditor))
              .config
              .customStyles
              ?.color,
          equals(const Color(0xFFF5F5F5)),
        );
        expect(noteProvider.latestNote(note.id)?.color, equals(selectedColorValue));

        // 3. Switch back to Light while ThemeProvider.isAmoled stays true
        themeProvider.setThemeMode(ThemeMode.light);
        await tester.pumpAndSettle();

        expect(themeProvider.isAmoled, isTrue);
        expect(
          tester.widget<Scaffold>(find.byType(Scaffold)).backgroundColor,
          equals(expectedLightBg),
        );
        expect(
          tester.widget<TextField>(find.byType(TextField).first).style?.color,
          equals(const Color(0xFF1E1E1E)),
        );
        expect(
          tester
              .widget<quill.QuillEditor>(find.byType(quill.QuillEditor))
              .config
              .customStyles
              ?.color,
          equals(const Color(0xFF1E1E1E)),
        );
        expect(noteProvider.latestNote(note.id)?.color, equals(selectedColorValue));

        // Text color and highlight formatting remain intact
        final ops = tester
            .widget<quill.QuillEditor>(find.byType(quill.QuillEditor))
            .controller
            .document
            .toDelta()
            .toList();
        expect(ops.first.attributes?['color'], equals(textColorHex));
        expect(ops.first.attributes?['background'], equals(highlightHex));

        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpAndSettle();
      },
    );

    testWidgets(
      'Light -> normal Dark -> Light restores exact Light background and preserves Note.color',
      (tester) async {
        final note = Note.create(
          title: 'Dark Round-Trip',
          folderId: 'folder-1',
          color: selectedColorValue,
        );
        final noteProvider = _InMemoryNoteProvider(note);
        final themeProvider = ThemeProvider()..setThemeMode(ThemeMode.light);

        final expectedLightBg = Color.alphaBlend(
          const Color(selectedColorValue).withValues(alpha: 0.30),
          AppTheme.lightTheme.scaffoldBackgroundColor,
        );
        final expectedDarkBg = Color.alphaBlend(
          const Color(selectedColorValue).withValues(alpha: 0.24),
          AppTheme.darkTheme.scaffoldBackgroundColor,
        );

        await tester.pumpWidget(
          _wrapEditor(
            note: note,
            themeMode: ThemeMode.light,
            noteProvider: noteProvider,
            themeProvider: themeProvider,
          ),
        );
        await tester.pumpAndSettle();

        expect(
          tester.widget<Scaffold>(find.byType(Scaffold)).backgroundColor,
          equals(expectedLightBg),
        );

        themeProvider.setThemeMode(ThemeMode.dark);
        await tester.pumpAndSettle();

        expect(
          tester.widget<Scaffold>(find.byType(Scaffold)).backgroundColor,
          equals(expectedDarkBg),
        );
        expect(noteProvider.latestNote(note.id)?.color, equals(selectedColorValue));

        themeProvider.setThemeMode(ThemeMode.light);
        await tester.pumpAndSettle();

        expect(
          tester.widget<Scaffold>(find.byType(Scaffold)).backgroundColor,
          equals(expectedLightBg),
        );
        expect(noteProvider.latestNote(note.id)?.color, equals(selectedColorValue));

        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpAndSettle();
      },
    );

    testWidgets(
      'Default note color restores theme background across Light -> AMOLED Dark -> Light and Light -> Dark -> Light',
      (tester) async {
        final defaultNote = Note.create(
          title: 'Default Round-Trip',
          folderId: 'folder-1',
        );
        final themeProvider = ThemeProvider()..setThemeMode(ThemeMode.light);

        await tester.pumpWidget(
          _wrapEditor(
            note: defaultNote,
            themeMode: ThemeMode.light,
            themeProvider: themeProvider,
          ),
        );
        await tester.pumpAndSettle();

        expect(
          tester.widget<Scaffold>(find.byType(Scaffold)).backgroundColor,
          equals(AppTheme.lightTheme.scaffoldBackgroundColor),
        );

        // Normal Dark
        themeProvider.setThemeMode(ThemeMode.dark);
        await tester.pumpAndSettle();
        expect(
          tester.widget<Scaffold>(find.byType(Scaffold)).backgroundColor,
          equals(AppTheme.darkTheme.scaffoldBackgroundColor),
        );

        // Back to Light
        themeProvider.setThemeMode(ThemeMode.light);
        await tester.pumpAndSettle();
        expect(
          tester.widget<Scaffold>(find.byType(Scaffold)).backgroundColor,
          equals(AppTheme.lightTheme.scaffoldBackgroundColor),
        );

        // AMOLED Dark
        themeProvider.setAmoled(true);
        await tester.pumpAndSettle();
        expect(
          tester.widget<Scaffold>(find.byType(Scaffold)).backgroundColor,
          equals(Colors.black),
        );

        // Back to Light (with isAmoled still true)
        themeProvider.setThemeMode(ThemeMode.light);
        await tester.pumpAndSettle();
        expect(
          tester.widget<Scaffold>(find.byType(Scaffold)).backgroundColor,
          equals(AppTheme.lightTheme.scaffoldBackgroundColor),
        );

        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpAndSettle();
      },
    );
  });
}
