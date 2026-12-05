import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:kinetic_notes/database/database_factory_stub.dart' as db_stub;
import 'package:kinetic_notes/database/database_helper.dart';
import 'package:kinetic_notes/models/checklist_item.dart';
import 'package:kinetic_notes/models/folder.dart';
import 'package:kinetic_notes/models/note.dart';
import 'package:kinetic_notes/models/note_link.dart';
import 'package:kinetic_notes/models/tag.dart';

void main() {
  late Directory tempDbDir;

  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  setUp(() async {
    tempDbDir = await Directory.systemTemp.createTemp('kinetic_notes_db_test_');
    await databaseFactory.setDatabasesPath(tempDbDir.path);
  });

  tearDown(() async {
    await DatabaseHelper.instance.close();
    if (await tempDbDir.exists()) {
      await tempDbDir.delete(recursive: true);
    }
  });

  group('DatabaseHelper native SQLite compatibility and schema', () {
    test('Native stub leaves databaseFactory intact and opens version 2 kinetic_notes.db with foreign keys enabled', () async {
      final beforeFactory = databaseFactory;
      db_stub.initializeDatabaseFactory();
      expect(identical(databaseFactory, beforeFactory), isTrue);

      final db = await DatabaseHelper.instance.database;
      expect(db.path, endsWith('kinetic_notes.db'));
      expect(await db.getVersion(), equals(2));

      final fkRows = await db.rawQuery('PRAGMA foreign_keys');
      expect(fkRows.first.values.first, equals(1));
    });

    test('Persists folders, nested folders, notes, tags, links, versions, checklists, and cascades note deletion', () async {
      final rootFolder = Folder.create(name: 'Root Folder', color: 0xFF3F51B5);
      final childFolder = Folder.create(
        name: 'Nested Folder',
        parentId: rootFolder.id,
      );
      await DatabaseHelper.instance.insertFolder(rootFolder);
      await DatabaseHelper.instance.insertFolder(childFolder);

      final noteA = Note.create(
        title: 'Note A',
        content: '[{"insert":"Hello #study [[Note B]]\\n"}]',
        folderId: childFolder.id,
        color: 0xFF90CAF9,
      );
      final noteB = Note.create(
        title: 'Note B',
        content: '[{"insert":"Target\\n"}]',
        folderId: rootFolder.id,
      );
      await DatabaseHelper.instance.insertNote(noteA);
      await DatabaseHelper.instance.insertNote(noteB);

      final tag = Tag.create(name: 'study');
      await DatabaseHelper.instance.insertTag(tag);
      await DatabaseHelper.instance.addTagToNote(
        NoteTag(noteId: noteA.id, tagId: tag.id),
      );

      final link = NoteLink.create(
        sourceNoteId: noteA.id,
        targetNoteId: noteB.id,
      );
      await DatabaseHelper.instance.insertNoteLink(link);
      await DatabaseHelper.instance.saveNoteVersion(noteA);

      final checklist = ChecklistItem.create(
        noteId: noteA.id,
        text: 'Verify persistence',
        percentage: 50,
        comment: 'Halfway',
      );
      await DatabaseHelper.instance.insertChecklistItem(checklist);

      // Reopen database from disk to verify persistence
      await DatabaseHelper.instance.close();
      final reopenedNotes = await DatabaseHelper.instance.getAllNotes();
      expect(reopenedNotes.length, equals(2));
      expect(
        reopenedNotes.firstWhere((n) => n.id == noteA.id).color,
        equals(0xFF90CAF9),
      );
      expect(
        (await DatabaseHelper.instance.getChildFolders(rootFolder.id)).single.id,
        equals(childFolder.id),
      );
      expect(
        (await DatabaseHelper.instance.getTagsForNote(noteA.id)).single.name,
        equals('study'),
      );
      expect(
        (await DatabaseHelper.instance.getBacklinks(noteB.id)).single.id,
        equals(noteA.id),
      );
      expect(
        (await DatabaseHelper.instance.getNoteVersions(noteA.id)).length,
        equals(1),
      );
      expect(
        (await DatabaseHelper.instance.getChecklistItems(noteA.id)).single.percentage,
        equals(50),
      );

      // Deleting noteA cascades to note_tags, note_links, note_versions, checklist_items
      await DatabaseHelper.instance.deleteNote(noteA.id);
      expect(await DatabaseHelper.instance.getNote(noteA.id), isNull);
      expect(await DatabaseHelper.instance.getTagsForNote(noteA.id), isEmpty);
      expect(await DatabaseHelper.instance.getBacklinks(noteB.id), isEmpty);
      expect(await DatabaseHelper.instance.getNoteVersions(noteA.id), isEmpty);
      expect(await DatabaseHelper.instance.getChecklistItems(noteA.id), isEmpty);
    });
  });
}
