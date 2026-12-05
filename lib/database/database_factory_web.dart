import 'package:sqflite/sqflite.dart';
import 'package:sqflite_common_ffi_web/sqflite_ffi_web.dart';

/// Registers the IndexedDB-backed SQLite WebAssembly factory for Flutter Web.
void initializeDatabaseFactory() {
  databaseFactory = databaseFactoryFfiWeb;
}
