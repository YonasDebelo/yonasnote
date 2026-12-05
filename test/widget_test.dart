import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kinetic_notes/models/checklist_item.dart';
import 'package:kinetic_notes/models/enums.dart';
import 'package:kinetic_notes/models/folder.dart';
import 'package:kinetic_notes/theme/app_theme.dart';
import 'package:kinetic_notes/utils/string_utils.dart';

void main() {
  group('Kinetic Notes Architectural Core Tests', () {
    test('Folder infinite nesting parent-child model test', () {
      final rootFolder = Folder.create(
        name: 'Root Archive',
        color: 0xFF3F51B5,
      );
      expect(rootFolder.parentId, isNull);

      final childFolder = Folder.create(
        name: 'Nested Phase 1',
        parentId: rootFolder.id,
        lockType: LockType.pin,
      );
      expect(childFolder.parentId, equals(rootFolder.id));
      expect(childFolder.lockType, equals(LockType.pin));
    });

    test('Folder icons include church cross and developer terminal', () {
      expect(Folder.getIconData('church'), equals(Icons.church));
      expect(Folder.getIconData('terminal'), equals(Icons.terminal));
      expect(Folder.getIconData('folder_special'), equals(Icons.folder_special));
    });

    test('iPhone-Style Smart Folder model serialization and tags', () {
      final smartFolder = Folder.create(
        name: 'Bible Preaches',
        icon: 'church',
        isSmart: true,
        smartTag: 'scripture',
      );

      expect(smartFolder.isSmart, isTrue);
      expect(smartFolder.smartTag, equals('scripture'));
      expect(smartFolder.icon, equals('church'));

      final map = smartFolder.toMap();
      expect(map['isSmart'], equals(1));
      expect(map['smartTag'], equals('scripture'));

      final restored = Folder.fromMap(map);
      expect(restored.isSmart, isTrue);
      expect(restored.smartTag, equals('scripture'));
      expect(restored.name, equals('Bible Preaches'));
    });

    test('Premium AMOLED Deep-Black theme pitch-black properties', () {
      final amoled = AppTheme.amoledTheme;
      expect(amoled.brightness, equals(Brightness.dark));
      expect(amoled.scaffoldBackgroundColor, equals(Colors.black));
      expect(amoled.colorScheme.surface, equals(Colors.black));
      expect(amoled.appBarTheme.backgroundColor, equals(Colors.black));
    });

    test('Progressive checklist item gauge transitions', () {
      final item = ChecklistItem.create(
        noteId: 'note-1',
        text: 'Implement OCR Pipeline',
      );

      expect(item.percentage, equals(0));
      expect(item.isChecked, isFalse);

      final partial = item.copyWith(percentage: 60);
      expect(partial.percentage, equals(60));
      expect(partial.isChecked, isFalse);

      final completed = item.copyWith(percentage: 100, isChecked: true);
      expect(completed.percentage, equals(100));
      expect(completed.isChecked, isTrue);
    });

    test('Wiki-link and hierarchical hashtag extraction', () {
      const content =
          'Researching [[Quantum Architecture]] and linking to [[Neural Networks]] under #project/phase1 and #research and #scripture.';

      final links = StringUtils.extractWikiLinks(content);
      expect(links, contains('Quantum Architecture'));
      expect(links, contains('Neural Networks'));

      final tags = StringUtils.extractHashtags(content);
      expect(tags, contains('project/phase1'));
      expect(tags, contains('research'));
      expect(tags, contains('scripture'));
    });

    test('Theme text styles inherit black in light mode and white/light-grey in dark mode', () {
      final light = AppTheme.lightTheme;
      final dark = AppTheme.darkTheme;
      final amoled = AppTheme.amoledTheme;

      // Light theme uses dark/black text
      expect(light.textTheme.bodyLarge?.color, equals(const Color(0xFF1E1E1E)));
      expect(light.textTheme.bodyMedium?.color, equals(const Color(0xFF1E1E1E)));
      expect(light.inputDecorationTheme.labelStyle?.color, equals(const Color(0xFF1E1E1E)));
      expect(light.inputDecorationTheme.hintStyle?.color, equals(const Color(0xFF666666)));

      // Dark theme uses white/light-grey text
      expect(dark.textTheme.bodyLarge?.color, equals(const Color(0xFFF5F5F5)));
      expect(dark.textTheme.bodyMedium?.color, equals(const Color(0xFFF5F5F5)));
      expect(dark.inputDecorationTheme.labelStyle?.color, equals(const Color(0xFFF5F5F5)));
      expect(dark.inputDecorationTheme.hintStyle?.color, equals(const Color(0xFFA5A5A5)));

      // AMOLED theme uses pitch-black surface with light text
      expect(amoled.textTheme.bodyLarge?.color, equals(const Color(0xFFF5F5F5)));
      expect(amoled.inputDecorationTheme.labelStyle?.color, equals(const Color(0xFFF5F5F5)));
    });
  });
}
