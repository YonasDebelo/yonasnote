/// Native-platform stub for database factory setup.
///
/// On Android, iOS, and macOS, `sqflite` configures its native database factory
/// automatically without overwriting the global `databaseFactory`.
void initializeDatabaseFactory() {}
