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
import 'package:kinetic_notes/services/editor_formatting_helper.dart';
import 'package:kinetic_notes/widgets/editor/editor_list_styles.dart';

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
  required ThemeMode themeMode,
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
  group('1. Multiple Bullet & List Styles', () {
    test('Supports all 6 list styles, preserves text, and persists via Delta JSON', () {
      final controller = _controllerFromText('Alpha item\nBeta item\n');

      for (final style in EditorListStyle.values) {
        controller.updateSelection(
          const TextSelection.collapsed(offset: 2),
          quill.ChangeSource.local,
        );
        EditorFormattingHelper.applyListStyle(controller, style);

        // Verify text preserved
        expect(controller.document.toPlainText(), equals('Alpha item\nBeta item\n'));

        // Verify Delta JSON round-trip preserves exact list style
        final reopened = _roundTrip(controller);
        final line1 = reopened.document.root.children.first;
        final blockAttr = line1.style.attributes[quill.Attribute.list.key];
        expect(blockAttr?.value, equals(style.deltaValue));

        // Switch to another style in place without losing text
        if (style != EditorListStyle.alphaLower) {
          controller.updateSelection(
            const TextSelection.collapsed(offset: 2),
            quill.ChangeSource.local,
          );
        }
      }
    });

    test('Ordered list markers compute nested numbering for 1., A., a.', () {
      final deltaJson = [
        {'insert': 'First'},
        {
          'insert': '\n',
          'attributes': {'list': 'ordered-alpha-upper'},
        },
        {'insert': 'Nested'},
        {
          'insert': '\n',
          'attributes': {'list': 'ordered-alpha-upper', 'indent': 1},
        },
        {'insert': 'Second'},
        {
          'insert': '\n',
          'attributes': {'list': 'ordered-alpha-upper'},
        },
      ];
      final doc = quill.Document.fromJson(deltaJson);
      final lines = <quill.Line>[];
      for (final node in doc.root.children) {
        if (node is quill.Block) {
          lines.addAll(node.children.whereType<quill.Line>());
        }
      }
      expect(lines.length, equals(3));
      expect(
        formatOrderedMarker(
          EditorListStyle.alphaUpper,
          computeOrderedListPosition(lines[0]),
          0,
        ),
        equals('A.'),
      );
      expect(
        formatOrderedMarker(
          EditorListStyle.alphaUpper,
          computeOrderedListPosition(lines[1]),
          1,
        ),
        equals('a.'),
      );
      expect(
        formatOrderedMarker(
          EditorListStyle.alphaUpper,
          computeOrderedListPosition(lines[2]),
          0,
        ),
        equals('B.'),
      );
      expect(
        formatOrderedMarker(EditorListStyle.alphaLower, 3, 0),
        equals('c.'),
      );
      expect(
        formatOrderedMarker(EditorListStyle.numbered, 4, 0),
        equals('4.'),
      );
    });

    test('Nested indentation works on custom bullet and ordered lists', () {
      final controller = _controllerFromText('Parent\nChild\n');
      controller.updateSelection(
        const TextSelection(baseOffset: 0, extentOffset: 10),
        quill.ChangeSource.local,
      );
      EditorFormattingHelper.applyListStyle(
        controller,
        EditorListStyle.hollowCircle,
      );

      controller.updateSelection(
        const TextSelection.collapsed(offset: 8),
        quill.ChangeSource.local,
      );
      controller.indentSelection(true);

      final reopened = _roundTrip(controller);
      final blocks = reopened.document.root.children.whereType<quill.Block>().toList();
      expect(blocks.length, equals(2));
      expect(
        blocks[0].style.attributes[quill.Attribute.list.key]?.value,
        equals('bullet-circle'),
      );
      expect(
        blocks[1].style.attributes[quill.Attribute.list.key]?.value,
        equals('bullet-circle'),
      );
      expect(
        blocks[1].style.attributes[quill.Attribute.indent.key]?.value,
        equals(1),
      );
    });
  });

  group('2. Text Color Customization & Marker Colors', () {
    test('Colors selected text without affecting unrelated paragraphs', () {
      final controller = _controllerFromText('First line\nSecond line\n');
      controller.updateSelection(
        const TextSelection(baseOffset: 0, extentOffset: 5),
        quill.ChangeSource.local,
      );
      EditorFormattingHelper.applyTextColor(controller, const Color(0xFF1976D2));

      final reopened = _roundTrip(controller);
      final firstLine = reopened.document.root.children.first as quill.Line;
      final secondLine = reopened.document.root.children.last as quill.Line;

      final firstText = firstLine.children.first as quill.QuillText;
      final secondText = secondLine.children.first as quill.QuillText;

      expect(
        parseQuillColor(firstText.style.attributes[quill.Attribute.color.key]?.value),
        equals(const Color(0xFF1976D2)),
      );
      expect(secondText.style.attributes.containsKey(quill.Attribute.color.key), isFalse);
    });

    test('Future typing uses selected color when selection is collapsed', () {
      final controller = _controllerFromText('Hello ');
      controller.updateSelection(
        const TextSelection.collapsed(offset: 6),
        quill.ChangeSource.local,
      );

      EditorFormattingHelper.applyTextColor(controller, const Color(0xFF7B1FA2));
      controller.replaceText(
        6,
        0,
        'Purple',
        const TextSelection.collapsed(offset: 12),
      );

      final line = controller.document.root.children.first as quill.Line;
      final segments = line.children.whereType<quill.QuillText>().toList();
      expect(segments.length, equals(2));
      expect(segments[0].value, equals('Hello '));
      expect(segments[0].style.attributes.containsKey(quill.Attribute.color.key), isFalse);
      expect(segments[1].value, equals('Purple'));
      expect(
        parseQuillColor(segments[1].style.attributes[quill.Attribute.color.key]?.value),
        equals(const Color(0xFF7B1FA2)),
      );
    });

    test('List marker color follows associated line text color and never defaults to red', () {
      final controller = _controllerFromText('Colored item\nDefault item\n');
      controller.updateSelection(
        const TextSelection(baseOffset: 0, extentOffset: 20),
        quill.ChangeSource.local,
      );
      EditorFormattingHelper.applyListStyle(controller, EditorListStyle.square);

      controller.updateSelection(
        const TextSelection(baseOffset: 0, extentOffset: 12),
        quill.ChangeSource.local,
      );
      EditorFormattingHelper.applyTextColor(controller, const Color(0xFF2E7D32));

      final block = controller.document.root.children.first as quill.Block;
      final lines = block.children.whereType<quill.Line>().toList();
      const defaultDarkText = Color(0xFFF5F5F5);

      expect(
        resolveLineMarkerColor(lines[0], defaultDarkText),
        equals(const Color(0xFF2E7D32)),
      );
      expect(
        resolveLineMarkerColor(lines[1], defaultDarkText),
        equals(defaultDarkText),
      );
    });

    test('Text color works across headings, quotes, checklists, and code blocks', () {
      final controller = _controllerFromText('Heading\nQuote\nTask\nCode\n');
      final targets =
          <({int start, int end, quill.Attribute<dynamic> attr, Color color})>[
        (start: 0, end: 7, attr: quill.Attribute.h1, color: const Color(0xFF1976D2)),
        (start: 8, end: 13, attr: quill.Attribute.blockQuote, color: const Color(0xFFEF6C00)),
        (start: 14, end: 18, attr: quill.Attribute.unchecked, color: const Color(0xFF2E7D32)),
        (start: 19, end: 23, attr: quill.Attribute.codeBlock, color: const Color(0xFF7B1FA2)),
      ];

      for (final t in targets) {
        controller.updateSelection(
          TextSelection(baseOffset: t.start, extentOffset: t.end),
          quill.ChangeSource.local,
        );
        controller.formatSelection(t.attr);
        EditorFormattingHelper.applyTextColor(controller, t.color);
      }

      final reopened = _roundTrip(controller);
      final deltaOps = reopened.document.toDelta().toList();
      final coloredTexts = deltaOps
          .where((op) =>
              op.attributes != null &&
              op.attributes!.containsKey(quill.Attribute.color.key))
          .toList();
      expect(coloredTexts.length, equals(4));
    });
  });

  group('3. Checklist Insertion & Conversion', () {
    test('Inserting checklist between two existing paragraphs keeps both intact', () {
      final controller = _controllerFromText('First paragraph\n\nSecond paragraph\n');
      // Cursor on the blank line (offset 16) between First and Second paragraphs.
      controller.updateSelection(
        const TextSelection.collapsed(offset: 16),
        quill.ChangeSource.local,
      );

      EditorFormattingHelper.insertOrConvertChecklist(controller);
      controller.replaceText(
        16,
        0,
        'Middle task',
        const TextSelection.collapsed(offset: 27),
      );

      final reopened = _roundTrip(controller);
      expect(
        reopened.document.toPlainText(),
        equals('First paragraph\nMiddle task\nSecond paragraph\n'),
      );

      final children = reopened.document.root.children.toList();
      expect(children[0], isA<quill.Line>()); // First paragraph
      expect(children[1], isA<quill.Block>()); // Checklist block
      expect(
        children[1].style.attributes[quill.Attribute.list.key]?.value,
        equals('unchecked'),
      );
      expect(children[2], isA<quill.Line>()); // Second paragraph
    });

    test('Adding multiple checklist items below existing item preserves progressive state', () {
      final controller = _controllerFromText('First task\n');
      controller.updateSelection(
        const TextSelection(baseOffset: 0, extentOffset: 10),
        quill.ChangeSource.local,
      );
      EditorFormattingHelper.convertSelectionToChecklist(controller);

      // Update first item to 60% progress
      EditorFormattingHelper.updateChecklistLineProgress(
        controller,
        0,
        60,
        comment: 'Halfway',
      );

      // Move cursor to end of first task and insert a new checklist item below
      controller.updateSelection(
        const TextSelection.collapsed(offset: 10),
        quill.ChangeSource.local,
      );
      EditorFormattingHelper.insertOrConvertChecklist(controller);
      controller.replaceText(
        controller.selection.baseOffset,
        0,
        'Second task',
        TextSelection.collapsed(offset: controller.selection.baseOffset + 11),
      );

      final reopened = _roundTrip(controller);
      expect(reopened.document.toPlainText(), equals('First task\nSecond task\n'));

      final block = reopened.document.root.children.first as quill.Block;
      final lines = block.children.whereType<quill.Line>().toList();
      expect(lines.length, equals(2));
      expect(
        lines[0].style.attributes[EditorChecklistAttributes.progressKey]?.value,
        equals(60),
      );
      expect(
        lines[0].style.attributes[EditorChecklistAttributes.commentKey]?.value,
        equals('Halfway'),
      );
      expect(
        lines[1].style.attributes[EditorChecklistAttributes.progressKey],
        isNull,
      );
    });

    test('Selected text/paragraphs convert cleanly to checklist preserving text', () {
      final controller = _controllerFromText('Intro\nBuy milk\nCall mom\nOutro\n');
      // Select "Buy milk\nCall mom"
      controller.updateSelection(
        const TextSelection(baseOffset: 6, extentOffset: 23),
        quill.ChangeSource.local,
      );

      EditorFormattingHelper.convertSelectionToChecklist(controller);

      final reopened = _roundTrip(controller);
      expect(
        reopened.document.toPlainText(),
        equals('Intro\nBuy milk\nCall mom\nOutro\n'),
      );
      final children = reopened.document.root.children.toList();
      expect(children[0], isA<quill.Line>()); // Intro
      expect(children[1], isA<quill.Block>()); // Checklist (2 items)
      expect((children[1] as quill.Block).children.length, equals(2));
      expect(children[2], isA<quill.Line>()); // Outro
    });
  });

  group('4. Additional Premium Features', () {
    test('Undo, redo, highlight, alignment, divider, blockquote, font size & spacing work and persist', () {
      final controller = _controllerFromText('Sample body\n');

      // Highlight
      controller.updateSelection(
        const TextSelection(baseOffset: 0, extentOffset: 6),
        quill.ChangeSource.local,
      );
      EditorFormattingHelper.applyHighlightColor(
        controller,
        const Color(0x66FDE047),
      );

      // Font size
      EditorFormattingHelper.setFontSize(controller, '20');

      // Alignment + Line spacing + Blockquote
      EditorFormattingHelper.setAlignment(
        controller,
        quill.Attribute.centerAlignment,
      );
      EditorFormattingHelper.setLineSpacing(
        controller,
        quill.LineHeightAttribute.lineHeightOneAndHalf,
      );
      EditorFormattingHelper.toggleBlockquote(controller);

      expect(controller.hasUndo, isTrue);
      controller.undo();
      expect(
        controller.getSelectionStyle().attributes.containsKey(quill.Attribute.blockQuote.key),
        isFalse,
      );
      expect(controller.hasRedo, isTrue);
      controller.redo();
      expect(
        controller.getSelectionStyle().attributes.containsKey(quill.Attribute.blockQuote.key),
        isTrue,
      );

      // Horizontal divider
      controller.updateSelection(
        const TextSelection.collapsed(offset: 11),
        quill.ChangeSource.local,
      );
      EditorFormattingHelper.insertHorizontalDivider(controller);

      final reopened = _roundTrip(controller);
      final ops = reopened.document.toDelta().toList();
      expect(
        ops.any((op) => op.data is Map && (op.data as Map).containsKey('divider')),
        isTrue,
      );
      expect(
        ops.any((op) => op.attributes?['background'] != null),
        isTrue,
      );
      expect(
        ops.any((op) => op.attributes?['size'] == '20'),
        isTrue,
      );
      expect(
        ops.any((op) => op.attributes?['align'] == 'center'),
        isTrue,
      );
      expect(
        ops.any((op) => op.attributes?['line-height'] == 1.5),
        isTrue,
      );
    });
  });

  group('5. Editor Widget, Themes, Responsive Mobile & Focus Mode', () {
    testWidgets('New note has no automatic checklist at top and supports focus mode', (tester) async {
      tester.view.physicalSize = const Size(360, 740);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final note = Note.create(
        title: 'Fresh Note',
        content: '[{"insert":"Paragraph one\\nParagraph two\\n"}]',
        folderId: 'folder-1',
      );

      await tester.pumpWidget(
        _wrapEditorScreen(
          note: note,
          themeMode: ThemeMode.light,
          viewportSize: const Size(360, 740),
        ),
      );
      await tester.pumpAndSettle();

      // Bug fix verification: no automatic checklist widget or toggle at top!
      expect(find.textContaining('Progressive Checklist'), findsNothing);
      expect(find.text('Hide Checklist'), findsNothing);

      // Toolbar controls present
      expect(find.byTooltip('Undo'), findsOneWidget);
      expect(find.byTooltip('Redo'), findsOneWidget);
      expect(find.byTooltip('Text Color'), findsOneWidget);
      expect(find.byTooltip('Highlight Color'), findsOneWidget);
      expect(find.byTooltip('Add Checklist'), findsOneWidget);

      // Enter Focus Mode via AppBar button (last matching tooltip)
      await tester.tap(find.byTooltip('Focus Mode').last);
      await tester.pumpAndSettle();
      expect(find.text('Exit Focus'), findsOneWidget);
      expect(find.byTooltip('Undo'), findsNothing);

      // Exit Focus Mode
      await tester.tap(find.text('Exit Focus'));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Undo'), findsOneWidget);
    });

    testWidgets('Renders cleanly in Dark and AMOLED themes without errors', (tester) async {
      tester.view.physicalSize = const Size(360, 740);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final note = Note.create(
        title: 'Dark Note',
        content:
            '[{"insert":"Bold","attributes":{"bold":true}},{"insert":"\\n","attributes":{"list":"bullet-square"}}]',
        folderId: 'folder-1',
      );

      for (final amoled in [false, true]) {
        await tester.pumpWidget(
          _wrapEditorScreen(
            note: note,
            themeMode: ThemeMode.dark,
            isAmoled: amoled,
            viewportSize: const Size(360, 740),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      }
    });

    testWidgets('Renders all list styles, colored items, checklist, quote, and divider without errors', (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final richDelta = [
        {'insert': 'Title Heading'},
        {'insert': '\n', 'attributes': {'header': 1}},
        {'insert': 'Disc item', 'attributes': {'color': '#FF1976D2'}},
        {'insert': '\n', 'attributes': {'list': 'bullet'}},
        {'insert': 'Hollow item', 'attributes': {'color': '#FF2E7D32'}},
        {'insert': '\n', 'attributes': {'list': 'bullet-circle'}},
        {'insert': 'Square item', 'attributes': {'color': '#FF7B1FA2'}},
        {'insert': '\n', 'attributes': {'list': 'bullet-square'}},
        {'insert': 'Numbered item'},
        {'insert': '\n', 'attributes': {'list': 'ordered'}},
        {'insert': 'Upper alpha item'},
        {'insert': '\n', 'attributes': {'list': 'ordered-alpha-upper'}},
        {'insert': 'Lower alpha item'},
        {'insert': '\n', 'attributes': {'list': 'ordered-alpha-lower'}},
        {'insert': 'Progressive task', 'attributes': {'color': '#FFEF6C00'}},
        {'insert': '\n', 'attributes': {'list': 'unchecked', 'progress': 50}},
        {'insert': 'Done task'},
        {'insert': '\n', 'attributes': {'list': 'checked'}},
        {'insert': 'Inspiring quote'},
        {'insert': '\n', 'attributes': {'blockquote': true}},
        {'insert': {'divider': 'hr'}},
        {'insert': '\n'},
      ];

      final note = Note.create(
        title: 'Full Showcase',
        content: jsonEncode(richDelta),
        folderId: 'folder-1',
      );

      await tester.pumpWidget(
        _wrapEditorScreen(
          note: note,
          themeMode: ThemeMode.light,
          viewportSize: const Size(390, 844),
        ),
      );
      await tester.pumpAndSettle();

      // Verify custom ordered markers and progressive percentage badge render
      expect(find.text('1.'), findsOneWidget);
      expect(find.text('A.'), findsOneWidget);
      expect(find.text('a.'), findsOneWidget);
      expect(find.text('50%'), findsOneWidget);
      expect(tester.takeException(), isNull);

      // Open List Style dropdown and verify all 6 list options
      final listFinder = find.byTooltip('Choose List Style');
      await tester.ensureVisible(listFinder);
      await tester.pumpAndSettle();
      await tester.tap(listFinder);
      await tester.pumpAndSettle();
      for (final style in EditorListStyle.values) {
        expect(find.text(style.label), findsOneWidget);
      }
      await tester.tap(find.text(EditorListStyle.hollowCircle.label));
      await tester.pumpAndSettle();

      // Open Text Color bottom sheet and verify curated colors + custom picker
      final colorFinder = find.byTooltip('Text Color');
      await tester.ensureVisible(colorFinder);
      await tester.pumpAndSettle();
      await tester.tap(colorFinder);
      await tester.pumpAndSettle();
      expect(find.text('Text Color'), findsOneWidget);
      expect(find.text('Custom Color Picker'), findsOneWidget);
      await tester.tap(find.text('Default'));
      await tester.pumpAndSettle();
    });
  });
}
