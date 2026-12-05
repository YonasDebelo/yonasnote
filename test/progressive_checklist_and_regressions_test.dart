import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_quill/flutter_quill.dart' as quill;
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:kinetic_notes/models/checklist_item.dart';
import 'package:kinetic_notes/models/note.dart';
import 'package:kinetic_notes/providers/checklist_provider.dart';
import 'package:kinetic_notes/providers/folder_provider.dart';
import 'package:kinetic_notes/providers/link_provider.dart';
import 'package:kinetic_notes/providers/note_provider.dart';
import 'package:kinetic_notes/providers/tag_provider.dart';
import 'package:kinetic_notes/providers/theme_provider.dart';
import 'package:kinetic_notes/providers/version_provider.dart';
import 'package:kinetic_notes/screens/note_editor_screen.dart';
import 'package:kinetic_notes/services/editor_formatting_helper.dart';
import 'package:kinetic_notes/widgets/checklist_widget.dart';
import 'package:kinetic_notes/widgets/editor/editor_embeds.dart';
import 'package:kinetic_notes/widgets/editor/editor_list_styles.dart';
import 'package:kinetic_notes/widgets/progressive_checkbox.dart';

quill.QuillController _controllerFromText(String text) {
  final normalized =
      text.endsWith('\n') ? text.substring(0, text.length - 1) : text;
  final doc = quill.Document();
  if (normalized.isNotEmpty) {
    doc.insert(0, normalized);
  }
  return quill.QuillController(
    document: doc,
    selection: const TextSelection.collapsed(offset: 0),
  );
}

quill.QuillController _roundTrip(quill.QuillController controller) {
  final encoded = jsonEncode(controller.document.toDelta().toJson());
  final decoded = jsonDecode(encoded) as List<dynamic>;
  return quill.QuillController(
    document: quill.Document.fromJson(decoded),
    selection: const TextSelection.collapsed(offset: 0),
  );
}

Widget _wrapEditorScreen({
  required Note note,
  ThemeMode themeMode = ThemeMode.light,
  bool isAmoled = false,
  Size viewportSize = const Size(390, 844),
}) {
  final themeProvider = ThemeProvider();
  themeProvider.setThemeMode(themeMode);
  if (isAmoled) {
    themeProvider.setAmoled(true);
  }

  return MultiProvider(
    providers: [
      ChangeNotifierProvider<ThemeProvider>.value(value: themeProvider),
      ChangeNotifierProvider(create: (_) => FolderProvider()),
      ChangeNotifierProvider(create: (_) => NoteProvider()),
      ChangeNotifierProvider(create: (_) => TagProvider()),
      ChangeNotifierProvider(create: (_) => LinkProvider()),
      ChangeNotifierProvider(create: (_) => VersionProvider()),
      ChangeNotifierProvider(create: (_) => ChecklistProvider()),
    ],
    child: MediaQuery(
      data: MediaQueryData(size: viewportSize),
      child: MaterialApp(
        theme: themeProvider.lightTheme,
        darkTheme: themeProvider.darkTheme,
        themeMode: themeProvider.themeMode,
        home: NoteEditorScreen(note: note),
      ),
    ),
  );
}

void main() {
  group('1. Original Progressive Checklist Restoration', () {
    testWidgets(
      'Renders bordered container, show/hide control, progressive gauge, and independent comments',
      (tester) async {
        final group = ChecklistGroup.create(
          noteId: 'note-1',
          items: [
            ChecklistItem.create(
              noteId: 'note-1',
              text: 'Draft outline',
              percentage: 60,
              comment: 'Focus on intro',
              sortOrder: 0,
            ),
            ChecklistItem.create(
              noteId: 'note-1',
              text: 'Review citations',
              percentage: 0,
              comment: 'Check APA format',
              sortOrder: 1,
            ),
          ],
        );

        final controller = EmbeddedChecklistController(initialGroup: group);
        addTearDown(controller.dispose);

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: ListenableBuilder(
                listenable: controller,
                builder: (context, _) => ProgressiveChecklistContainer(
                  controller: controller,
                  isVisible: controller.isVisible,
                  onToggleVisibility: controller.toggleVisibility,
                ),
              ),
            ),
          ),
        );

        expect(find.text('Progressive Checklist (0/2)'), findsOneWidget);
        expect(find.text('Hide Checklist'), findsOneWidget);
        expect(find.text('0/2 tasks • 30% average'), findsOneWidget);
        expect(find.byType(ProgressiveCheckbox), findsNWidgets(2));
        expect(find.text('60%'), findsOneWidget);

        // Comments are initially collapsed; expand ONLY the first item's comment
        expect(find.text('Focus on intro'), findsNothing);
        expect(find.text('Check APA format'), findsNothing);

        final carets = find.byIcon(Icons.expand_more);
        expect(carets, findsNWidgets(2));

        await tester.tap(carets.first);
        await tester.pumpAndSettle();

        expect(find.text('Focus on intro'), findsOneWidget);
        expect(find.text('Check APA format'), findsNothing);

        // Edit first item's comment independently
        await tester.enterText(
          find.widgetWithText(TextField, 'Focus on intro'),
          'Updated intro note',
        );
        expect(controller.items[0].comment, equals('Updated intro note'));
        expect(controller.items[1].comment, equals('Check APA format'));

        // Expand second item's comment while first stays open, then collapse first
        await tester.tap(carets.last);
        await tester.pumpAndSettle();
        expect(find.text('Check APA format'), findsOneWidget);

        await tester.tap(carets.first);
        await tester.pumpAndSettle();
        expect(find.text('Updated intro note'), findsNothing);
        expect(find.text('Check APA format'), findsOneWidget);

        // Tap second checkbox gauge to toggle 0% -> 100%
        final secondCheckboxGauge = find.descendant(
          of: find.byType(ProgressiveCheckbox).last,
          matching: find.byType(CustomPaint),
        );
        await tester.tap(secondCheckboxGauge.first);
        await tester.pumpAndSettle();
        expect(controller.items[1].percentage, equals(100));
        expect(controller.items[1].isChecked, isTrue);

        // Long press first checkbox to open Set Progress slider modal
        final firstCheckboxGauge = find.descendant(
          of: find.byType(ProgressiveCheckbox).first,
          matching: find.byType(CustomPaint),
        );
        await tester.longPress(firstCheckboxGauge.first);
        await tester.pumpAndSettle();
        expect(find.text('Set Progress'), findsOneWidget);
        await tester.tap(find.text('Cancel'));
        await tester.pumpAndSettle();

        // Hide and show entire checklist box
        await tester.tap(find.text('Hide Checklist'));
        await tester.pumpAndSettle();
        expect(find.text('Show Checklist'), findsOneWidget);
        expect(find.byType(ChecklistWidget), findsNothing);
        expect(find.text('Progressive Checklist (1/2)'), findsOneWidget);

        await tester.tap(find.text('Show Checklist'));
        await tester.pumpAndSettle();
        expect(find.text('Hide Checklist'), findsOneWidget);
        expect(find.byType(ChecklistWidget), findsOneWidget);
      },
    );

    test('ChecklistItem SQLite toMap/fromMap and Delta toJson/fromJson preserve all fields', () {
      final item = ChecklistItem.create(
        noteId: 'note-42',
        text: 'Verify backward compatibility',
        isChecked: false,
        percentage: 45,
        comment: 'Detailed comment',
        sortOrder: 3,
      );

      final fromSqlite = ChecklistItem.fromMap(item.toMap());
      expect(fromSqlite.text, equals(item.text));
      expect(fromSqlite.percentage, equals(45));
      expect(fromSqlite.comment, equals('Detailed comment'));
      expect(fromSqlite.sortOrder, equals(3));

      final group = ChecklistGroup.create(
        noteId: 'note-42',
        isVisible: false,
        items: [item],
      );
      final restoredGroup = ChecklistGroup.fromJsonString(group.toJsonString());
      expect(restoredGroup.id, equals(group.id));
      expect(restoredGroup.isVisible, isFalse);
      expect(restoredGroup.items.length, equals(1));
      expect(restoredGroup.items.first.percentage, equals(45));
      expect(restoredGroup.items.first.comment, equals('Detailed comment'));
    });
  });

  group('2. Cursor-Positioned Checklist Insertion & Persistence', () {
    test('Inserts checklist between two paragraphs without altering surrounding text or selection', () {
      final controller =
          _controllerFromText('First paragraph\n\nSecond paragraph\n');
      controller.updateSelection(
        const TextSelection.collapsed(offset: 16),
        quill.ChangeSource.local,
      );

      final group = EditorFormattingHelper.insertProgressiveChecklist(
        controller,
        noteId: 'note-1',
      );

      final reopened = _roundTrip(controller);
      final children = reopened.document.root.children.toList();
      expect(children.length, equals(3));
      expect(
        (children[0] as quill.Line).toPlainText().trim(),
        equals('First paragraph'),
      );
      expect(
        findChecklistEmbedOffset(reopened.document, group.id),
        equals(16),
      );
      expect(
        (children[2] as quill.Line).toPlainText().trim(),
        equals('Second paragraph'),
      );
    });

    test('Inserts checklist without replacing non-collapsed selected text', () {
      final controller =
          _controllerFromText('Keep this selected\nTrailing paragraph\n');
      controller.updateSelection(
        const TextSelection(baseOffset: 0, extentOffset: 18),
        quill.ChangeSource.local,
      );

      final group = EditorFormattingHelper.insertProgressiveChecklist(
        controller,
        noteId: 'note-1',
      );

      final plain = controller.document.toPlainText();
      expect(plain, contains('Keep this selected'));
      expect(plain, contains('Trailing paragraph'));
      expect(findChecklistEmbedOffset(controller.document, group.id), isNotNull);
    });

    testWidgets(
      'Inserts multiple checklists at different positions, edits items/comments, saves and reopens',
      (tester) async {
        tester.view.physicalSize = const Size(420, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final initialDoc = quill.Document()
          ..insert(0, 'Paragraph one\n\nParagraph two\n\nParagraph three');
        final note = Note.create(
          title: 'Multi Checklist Note',
          content: jsonEncode(initialDoc.toDelta().toJson()),
          folderId: 'folder-1',
        );

        await tester.pumpWidget(_wrapEditorScreen(note: note));
        await tester.pumpAndSettle();

        // Access QuillController from QuillEditor in the widget tree
        final editor = tester.widget<quill.QuillEditor>(
          find.byType(quill.QuillEditor),
        );
        final quillController = editor.controller;

        // Place cursor between Paragraph one and Paragraph two (offset 14)
        quillController.updateSelection(
          const TextSelection.collapsed(offset: 14),
          quill.ChangeSource.local,
        );
        await tester.tap(find.byTooltip('Add Checklist'));
        await tester.pumpAndSettle();

        expect(find.byType(ProgressiveChecklistContainer), findsOneWidget);

        // Add an item to the first checklist
        await tester.enterText(
          find.widgetWithText(TextField, 'Add new item...'),
          'First box item',
        );
        await tester.tap(find.byIcon(Icons.add).first);
        await tester.pumpAndSettle();
        expect(find.text('First box item'), findsOneWidget);

        // Expand and add a comment on the first box item
        await tester.tap(find.byIcon(Icons.expand_more).first);
        await tester.pumpAndSettle();
        await tester.enterText(
          find.widgetWithText(TextField, 'Add a comment...'),
          'Box 1 comment',
        );
        await tester.pumpAndSettle();

        // Place cursor between Paragraph two and Paragraph three (at end of Paragraph two + 1)
        final plainNow = quillController.document.toPlainText();
        final secondBlankOffset = plainNow.indexOf('Paragraph three') - 1;
        quillController.updateSelection(
          TextSelection.collapsed(offset: secondBlankOffset),
          quill.ChangeSource.local,
        );
        await tester.tap(find.byTooltip('Add Checklist'));
        await tester.pumpAndSettle();

        expect(find.byType(ProgressiveChecklistContainer), findsNWidgets(2));

        // Add an item to the second checklist and hide ONLY the second checklist
        final addFields = find.widgetWithText(TextField, 'Add new item...');
        await tester.enterText(addFields.last, 'Second box item');
        await tester.tap(find.byIcon(Icons.add).last);
        await tester.pumpAndSettle();
        expect(find.text('Second box item'), findsOneWidget);

        final hideButtons = find.text('Hide Checklist');
        expect(hideButtons, findsNWidgets(2));
        await tester.tap(hideButtons.last);
        await tester.pumpAndSettle();

        // First checklist stays visible, second is hidden
        expect(find.text('First box item'), findsOneWidget);
        expect(find.text('Second box item'), findsNothing);
        expect(find.text('Hide Checklist'), findsOneWidget);
        expect(find.text('Show Checklist'), findsOneWidget);

        // Save, close, and reopen with serialized Delta JSON
        final savedContent =
            jsonEncode(quillController.document.toDelta().toJson());
        final reopenedNote = note.copyWith(content: savedContent);

        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpAndSettle();

        await tester.pumpWidget(_wrapEditorScreen(note: reopenedNote));
        await tester.pumpAndSettle();

        // Verify both checklist containers and all paragraphs persist in order
        expect(find.byType(ProgressiveChecklistContainer), findsNWidgets(2));
        expect(find.text('First box item'), findsOneWidget);
        expect(find.text('Hide Checklist'), findsOneWidget);
        expect(find.text('Show Checklist'), findsOneWidget);

        // Show second checklist and verify its item persisted
        await tester.tap(find.text('Show Checklist'));
        await tester.pumpAndSettle();
        expect(find.text('Second box item'), findsOneWidget);

        // Verify first item's comment persisted
        await tester.tap(find.byIcon(Icons.expand_more).first);
        await tester.pumpAndSettle();
        expect(find.text('Box 1 comment'), findsOneWidget);

        // Verify all 3 surrounding paragraphs remained intact
        final reopenedEditor = tester.widget<quill.QuillEditor>(
          find.byType(quill.QuillEditor),
        );
        final reopenedPlain = reopenedEditor.controller.document.toPlainText();
        expect(reopenedPlain, contains('Paragraph one'));
        expect(reopenedPlain, contains('Paragraph two'));
        expect(reopenedPlain, contains('Paragraph three'));
        expect(
          reopenedPlain.indexOf('Paragraph one'),
          lessThan(reopenedPlain.indexOf('Paragraph two')),
        );
        expect(
          reopenedPlain.indexOf('Paragraph two'),
          lessThan(reopenedPlain.indexOf('Paragraph three')),
        );
      },
    );
  });

  group('3. Numbered-List Continuation After Nested Bullet Lists', () {
    test('Continues numbered list sequence across nested bullet lists and persists after round-trip', () {
      final deltaJson = [
        {'insert': 'Main topic one'},
        {'insert': '\n', 'attributes': {'list': 'ordered'}},
        {'insert': 'Subcategory A'},
        {'insert': '\n', 'attributes': {'list': 'bullet', 'indent': 1}},
        {'insert': 'Subcategory B'},
        {'insert': '\n', 'attributes': {'list': 'bullet', 'indent': 1}},
        {'insert': 'Main topic two'},
        {'insert': '\n', 'attributes': {'list': 'ordered'}},
        {'insert': 'Subcategory A'},
        {'insert': '\n', 'attributes': {'list': 'bullet', 'indent': 1}},
        {'insert': 'Subcategory B'},
        {'insert': '\n', 'attributes': {'list': 'bullet', 'indent': 1}},
        {'insert': 'Main topic three'},
        {'insert': '\n', 'attributes': {'list': 'ordered'}},
      ];

      final controller = quill.QuillController(
        document: quill.Document.fromJson(deltaJson),
        selection: const TextSelection.collapsed(offset: 0),
      );
      final reopened = _roundTrip(controller);

      final orderedLines = <quill.Line>[];
      for (final node in reopened.document.root.children) {
        if (node is quill.Block &&
            node.style.attributes[quill.Attribute.list.key]?.value ==
                'ordered') {
          orderedLines.addAll(node.children.whereType<quill.Line>());
        }
      }

      expect(orderedLines.length, equals(3));
      expect(computeOrderedListPosition(orderedLines[0]), equals(1));
      expect(computeOrderedListPosition(orderedLines[1]), equals(2));
      expect(computeOrderedListPosition(orderedLines[2]), equals(3));
    });

    test('Decrease indent and Enter on empty nested bullet restore parent numbered list', () {
      final deltaJson = [
        {'insert': 'Main topic one'},
        {'insert': '\n', 'attributes': {'list': 'ordered'}},
        {'insert': 'Subcategory A'},
        {'insert': '\n', 'attributes': {'list': 'bullet', 'indent': 1}},
        {'insert': 'Subcategory B'},
        {'insert': '\n', 'attributes': {'list': 'bullet', 'indent': 1}},
        {'insert': '\n', 'attributes': {'list': 'bullet', 'indent': 1}},
      ];

      final controller = quill.QuillController(
        document: quill.Document.fromJson(deltaJson),
        selection: const TextSelection.collapsed(offset: 43),
      );

      // Simulate pressing Enter on the empty nested bullet line at offset 43
      final handled =
          EditorFormattingHelper.stepOutNestedListOnEnter(controller, 43);
      expect(handled, isTrue);

      controller.replaceText(
        43,
        0,
        'Main topic two',
        const TextSelection.collapsed(offset: 57),
      );

      final blocks =
          controller.document.root.children.whereType<quill.Block>().toList();
      final lastBlock = blocks.last;
      expect(
        lastBlock.style.attributes[quill.Attribute.list.key]?.value,
        equals('ordered'),
      );
      expect(
        lastBlock.style.attributes.containsKey(quill.Attribute.indent.key),
        isFalse,
      );
      final lastLine = lastBlock.children.whereType<quill.Line>().last;
      expect(computeOrderedListPosition(lastLine), equals(2));

      // Also verify toolbar Decrease Indent restores parent ordered list
      controller.replaceText(
        57,
        0,
        '\n',
        const TextSelection.collapsed(offset: 58),
      );
      controller.indentSelection(true);
      EditorFormattingHelper.applyListStyle(
        controller,
        EditorListStyle.solidDisc,
      );
      controller.replaceText(
        58,
        0,
        'Main topic three',
        const TextSelection.collapsed(offset: 74),
      );
      EditorFormattingHelper.indentSelection(controller, false);

      final finalBlocks =
          controller.document.root.children.whereType<quill.Block>().toList();
      final topic3Line = finalBlocks.last.children.whereType<quill.Line>().last;
      expect(
        finalBlocks.last.style.attributes[quill.Attribute.list.key]?.value,
        equals('ordered'),
      );
      expect(computeOrderedListPosition(topic3Line), equals(3));
    });

    testWidgets('Renders 1., bullet subcategories, 2., bullet subcategories, 3. in editor', (tester) async {
      final deltaJson = [
        {'insert': 'Main topic one'},
        {'insert': '\n', 'attributes': {'list': 'ordered'}},
        {'insert': 'Subcategory A'},
        {'insert': '\n', 'attributes': {'list': 'bullet', 'indent': 1}},
        {'insert': 'Subcategory B'},
        {'insert': '\n', 'attributes': {'list': 'bullet', 'indent': 1}},
        {'insert': 'Main topic two'},
        {'insert': '\n', 'attributes': {'list': 'ordered'}},
        {'insert': 'Subcategory C'},
        {'insert': '\n', 'attributes': {'list': 'bullet', 'indent': 1}},
        {'insert': 'Main topic three'},
        {'insert': '\n', 'attributes': {'list': 'ordered'}},
      ];

      final note = Note.create(
        title: 'Nested List Note',
        content: jsonEncode(deltaJson),
        folderId: 'folder-1',
      );

      await tester.pumpWidget(_wrapEditorScreen(note: note));
      await tester.pumpAndSettle();

      final editorFinder = find.byType(quill.QuillEditor);
      expect(
        find.descendant(of: editorFinder, matching: find.text('1.')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: editorFinder, matching: find.text('2.')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: editorFinder, matching: find.text('3.')),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets(
      'Backspace at start of empty nested bullet outdents, restores parent numbered list, and persists across reopen',
      (tester) async {
        final deltaJson = [
          {'insert': 'Main topic one'},
          {'insert': '\n', 'attributes': {'list': 'ordered'}},
          {'insert': 'Subtopic A'},
          {'insert': '\n', 'attributes': {'list': 'bullet', 'indent': 1}},
          {'insert': 'Subtopic B'},
          {'insert': '\n', 'attributes': {'list': 'bullet', 'indent': 1}},
          {'insert': '\n', 'attributes': {'list': 'bullet', 'indent': 1}},
        ];

        final note = Note.create(
          title: 'Backspace Outdent',
          content: jsonEncode(deltaJson),
          folderId: 'folder-1',
        );

        await tester.pumpWidget(_wrapEditorScreen(note: note));
        await tester.pumpAndSettle();

        final editorFinder = find.byType(quill.QuillEditor);
        final editor = tester.widget<quill.QuillEditor>(editorFinder);
        final controller = editor.controller;

        // Focus editor on the empty nested bullet line (offset 37)
        editor.focusNode.requestFocus();
        await tester.pumpAndSettle();
        final emptyLineOffset = controller.document.length - 1;
        controller.updateSelection(
          TextSelection.collapsed(offset: emptyLineOffset),
          quill.ChangeSource.local,
        );
        await tester.pumpAndSettle();

        // Press Backspace -> outdent 1 level and restore parent numbered list (2.)
        await tester.sendKeyEvent(LogicalKeyboardKey.backspace);
        await tester.pumpAndSettle();

        expect(
          find.descendant(of: editorFinder, matching: find.text('1.')),
          findsOneWidget,
        );
        expect(
          find.descendant(of: editorFinder, matching: find.text('2.')),
          findsOneWidget,
        );
        expect(controller.selection.baseOffset, equals(emptyLineOffset));

        // Type Main topic two on the restored 2. line
        controller.replaceText(
          emptyLineOffset,
          0,
          'Main topic two',
          TextSelection.collapsed(offset: emptyLineOffset + 14),
        );
        await tester.pumpAndSettle();

        // Save, close, and reopen
        final savedJson = jsonEncode(controller.document.toDelta().toJson());
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpAndSettle();

        final reopenedNote = note.copyWith(content: savedJson);
        await tester.pumpWidget(_wrapEditorScreen(note: reopenedNote));
        await tester.pumpAndSettle();

        final reopenedEditor = find.byType(quill.QuillEditor);
        expect(
          find.descendant(of: reopenedEditor, matching: find.text('1.')),
          findsOneWidget,
        );
        expect(
          find.descendant(of: reopenedEditor, matching: find.text('2.')),
          findsOneWidget,
        );
        expect(
          tester.widget<quill.QuillEditor>(reopenedEditor).controller.document.toPlainText(),
          equals('Main topic one\nSubtopic A\nSubtopic B\nMain topic two\n'),
        );
      },
    );

    testWidgets(
      'Backspace on empty nested bullet twice removes empty item after reaching parent level',
      (tester) async {
        final deltaJson = [
          {'insert': 'Main topic one'},
          {'insert': '\n', 'attributes': {'list': 'ordered'}},
          {'insert': 'Subtopic A'},
          {'insert': '\n', 'attributes': {'list': 'bullet', 'indent': 1}},
          {'insert': '\n', 'attributes': {'list': 'bullet', 'indent': 1}},
        ];

        final note = Note.create(
          title: 'Double Backspace',
          content: jsonEncode(deltaJson),
          folderId: 'folder-1',
        );

        await tester.pumpWidget(_wrapEditorScreen(note: note));
        await tester.pumpAndSettle();

        final editor = tester.widget<quill.QuillEditor>(
          find.byType(quill.QuillEditor),
        );
        final controller = editor.controller;
        editor.focusNode.requestFocus();
        await tester.pumpAndSettle();

        final emptyOffset = controller.document.length - 1;
        controller.updateSelection(
          TextSelection.collapsed(offset: emptyOffset),
          quill.ChangeSource.local,
        );
        await tester.pumpAndSettle();

        // 1st Backspace: steps out to parent numbered item (2.)
        await tester.sendKeyEvent(LogicalKeyboardKey.backspace);
        await tester.pumpAndSettle();
        expect(controller.document.length - 1, equals(emptyOffset));
        expect(
          find.descendant(
            of: find.byType(quill.QuillEditor),
            matching: find.text('2.'),
          ),
          findsOneWidget,
        );

        // 2nd Backspace: standard editor behavior removes empty list line
        await tester.sendKeyEvent(LogicalKeyboardKey.backspace);
        await tester.pumpAndSettle();
        expect(
          controller.document.toPlainText(),
          equals('Main topic one\nSubtopic A\n'),
        );
      },
    );

    testWidgets(
      'Backspace works for nested numbered item, mid-text deletion, and beginning of non-empty nested item',
      (tester) async {
        final deltaJson = [
          {'insert': 'Parent bullet'},
          {'insert': '\n', 'attributes': {'list': 'bullet'}},
          {'insert': 'Nested one'},
          {'insert': '\n', 'attributes': {'list': 'ordered', 'indent': 1}},
          {'insert': '\n', 'attributes': {'list': 'ordered', 'indent': 1}},
          {'insert': 'Non empty child'},
          {'insert': '\n', 'attributes': {'list': 'bullet', 'indent': 1}},
        ];

        final note = Note.create(
          title: 'Backspace Edge Cases',
          content: jsonEncode(deltaJson),
          folderId: 'folder-1',
        );

        await tester.pumpWidget(_wrapEditorScreen(note: note));
        await tester.pumpAndSettle();

        final editor = tester.widget<quill.QuillEditor>(
          find.byType(quill.QuillEditor),
        );
        final controller = editor.controller;
        editor.focusNode.requestFocus();
        await tester.pumpAndSettle();

        // 1. Backspace at start of empty nested numbered item (offset 25) -> restores parent bullet
        final emptyNestedNumOffset =
            controller.document.toPlainText().indexOf('\n\n') + 1;
        controller.updateSelection(
          TextSelection.collapsed(offset: emptyNestedNumOffset),
          quill.ChangeSource.local,
        );
        await tester.pumpAndSettle();

        await tester.sendKeyEvent(LogicalKeyboardKey.backspace);
        await tester.pumpAndSettle();

        final lineNode =
            controller.document.queryChild(emptyNestedNumOffset).node as quill.Line;
        final block = lineNode.parent as quill.Block;
        expect(
          block.style.attributes[quill.Attribute.list.key]?.value,
          equals('bullet'),
        );
        expect(
          block.style.attributes.containsKey(quill.Attribute.indent.key),
          isFalse,
        );

        // 2. Backspace in the middle of text ("Nested one" -> "Nestd one")
        controller.updateSelection(
          const TextSelection.collapsed(offset: 19),
          quill.ChangeSource.local,
        );
        await tester.pumpAndSettle();
        await tester.sendKeyEvent(LogicalKeyboardKey.backspace);
        await tester.pumpAndSettle();
        expect(controller.document.toPlainText(), contains('Nestd one'));

        // 3. Backspace at beginning of non-empty nested item ("Non empty child")
        // Must NOT delete another paragraph; preserves all text via standard merge.
        final nonEmptyStart =
            controller.document.toPlainText().indexOf('Non empty child');
        controller.updateSelection(
          TextSelection.collapsed(offset: nonEmptyStart),
          quill.ChangeSource.local,
        );
        await tester.pumpAndSettle();
        await tester.sendKeyEvent(LogicalKeyboardKey.backspace);
        await tester.pumpAndSettle();

        final plainAfter = controller.document.toPlainText();
        expect(plainAfter, contains('Parent bullet'));
        expect(plainAfter, contains('Nestd one'));
        expect(plainAfter, contains('Non empty child'));
      },
    );
  });

  group('4. Sensible Autocapitalization', () {
    test('Capitalizes start of document, paragraphs, and sentences without over-capitalizing', () {
      // Document start
      var doc = quill.Document();
      expect(
        EditorFormattingHelper.maybeAutoCapitalize(doc, 0, 0, 'h'),
        equals('H'),
      );

      // Mid-word / after ordinary space -> NOT capitalized
      doc = quill.Document()..insert(0, 'Hello ');
      expect(
        EditorFormattingHelper.maybeAutoCapitalize(doc, 6, 0, 'w'),
        isNull,
      );

      // After comma -> NOT capitalized
      doc = quill.Document()..insert(0, 'Hello, ');
      expect(
        EditorFormattingHelper.maybeAutoCapitalize(doc, 7, 0, 'w'),
        isNull,
      );

      // After semicolon or colon -> NOT capitalized
      doc = quill.Document()..insert(0, 'First; ');
      expect(
        EditorFormattingHelper.maybeAutoCapitalize(doc, 7, 0, 's'),
        isNull,
      );

      // After sentence-ending '.', '!', '?' + space -> capitalized
      doc = quill.Document()..insert(0, 'Hello world. ');
      expect(
        EditorFormattingHelper.maybeAutoCapitalize(doc, 13, 0, 'n'),
        equals('N'),
      );

      doc = quill.Document()..insert(0, 'Amazing! ');
      expect(
        EditorFormattingHelper.maybeAutoCapitalize(doc, 9, 0, 'y'),
        equals('Y'),
      );

      doc = quill.Document()..insert(0, 'Really? ');
      expect(
        EditorFormattingHelper.maybeAutoCapitalize(doc, 8, 0, 'y'),
        equals('Y'),
      );

      // Start of new paragraph -> capitalized
      doc = quill.Document()..insert(0, 'First paragraph\n');
      expect(
        EditorFormattingHelper.maybeAutoCapitalize(doc, 16, 0, 's'),
        equals('S'),
      );

      // Abbreviations and ellipses -> NOT capitalized
      doc = quill.Document()..insert(0, 'For e.g. ');
      expect(
        EditorFormattingHelper.maybeAutoCapitalize(doc, 9, 0, 't'),
        isNull,
      );

      doc = quill.Document()..insert(0, 'Wait... ');
      expect(
        EditorFormattingHelper.maybeAutoCapitalize(doc, 8, 0, 'w'),
        isNull,
      );

      // Existing word at cursor -> NOT unexpectedly altered
      doc = quill.Document()..insert(0, 'apple');
      expect(
        EditorFormattingHelper.maybeAutoCapitalize(doc, 0, 0, 'b'),
        isNull,
      );

      // Inside code block -> NOT capitalized
      doc = quill.Document()
        ..insert(0, '')
        ..format(0, 0, quill.Attribute.codeBlock);
      expect(
        EditorFormattingHelper.maybeAutoCapitalize(doc, 0, 0, 'v'),
        isNull,
      );
    });

    testWidgets('Editor controller applies autocapitalization on local typing', (tester) async {
      final note = Note.create(
        title: 'Autocap',
        content: '[{"insert":"\\n"}]',
        folderId: 'folder-1',
      );
      await tester.pumpWidget(_wrapEditorScreen(note: note));
      await tester.pumpAndSettle();

      final editor = tester.widget<quill.QuillEditor>(
        find.byType(quill.QuillEditor),
      );
      final controller = editor.controller;

      // Type sentence: "hello, world. next\nnew line"
      for (final ch in 'hello, world. next\nnew line'.split('')) {
        final offset = controller.selection.baseOffset;
        controller.replaceText(
          offset,
          0,
          ch,
          TextSelection.collapsed(offset: offset + 1),
        );
      }

      expect(
        controller.document.toPlainText(),
        equals('Hello, world. Next\nNew line\n'),
      );
    });
  });

  group('5. Responsive Layout & Zero Overflow Warnings', () {
    testWidgets(
      'Checklist dropdown and all toolbar menus open without RenderFlex overflow at narrow and wide sizes',
      (tester) async {
        final viewports = <Size>[
          const Size(320, 640),
          const Size(360, 740),
          const Size(1280, 800),
        ];

        for (final size in viewports) {
          tester.view.physicalSize = size;
          tester.view.devicePixelRatio = 1.0;

          final note = Note.create(
            title: 'Overflow Check',
            content: '[{"insert":"Sample text\\n"}]',
            folderId: 'folder-1',
          );

          await tester.pumpWidget(
            _wrapEditorScreen(note: note, viewportSize: size),
          );
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);

          // Open Checklist dropdown menu (the previous source of RIGHT OVERFLOWED BY 17 PIXELS)
          final checklistMenu = find.byTooltip('Checklist Options');
          await tester.ensureVisible(checklistMenu);
          await tester.pumpAndSettle();
          await tester.tap(checklistMenu);
          await tester.pumpAndSettle();
          expect(
            find.text('Add Progressive Checklist at Cursor'),
            findsOneWidget,
          );
          expect(tester.takeException(), isNull);

          // Dismiss menu
          await tester.tapAt(const Offset(10, 10));
          await tester.pumpAndSettle();

          // Open List Style menu
          final listMenu = find.byTooltip('Choose List Style');
          await tester.ensureVisible(listMenu);
          await tester.pumpAndSettle();
          await tester.tap(listMenu);
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          await tester.tapAt(const Offset(10, 10));
          await tester.pumpAndSettle();

          // Open Media menu
          final mediaMenu = find.byTooltip('Insert Media, Sketch & OCR');
          await tester.ensureVisible(mediaMenu);
          await tester.pumpAndSettle();
          await tester.tap(mediaMenu);
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          await tester.tapAt(const Offset(10, 10));
          await tester.pumpAndSettle();

          await tester.pumpWidget(const SizedBox.shrink());
          await tester.pumpAndSettle();
        }

        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      },
    );
  });
}
