import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

/// Manages SQLite schema creation and database lifecycle.
class DatabaseHelper {
  DatabaseHelper({String? dbPath}) : _customPath = dbPath;

  DatabaseHelper.withDatabase(Database database)
      : _database = database,
        _customPath = null;

  static const String _dbName = 'contacts_manager.db';
  static const int _dbVersion = 1;

  final String? _customPath;
  Database? _database;

  Future<Database> get database async {
    if (_database != null && _database!.isOpen) {
      return _database!;
    }
    _database = await _initDatabase();
    return _database!;
  }

  Future<Database> _initDatabase() async {
    final path = _customPath ?? p.join(await getDatabasesPath(), _dbName);
    return openDatabase(
      path,
      version: _dbVersion,
      onCreate: onCreate,
    );
  }

  /// Creates the schema; exposed for in-memory test databases.
  static Future<void> onCreate(Database db, int version) async {
    await db.execute('''
      CREATE TABLE contacts (
        local_id TEXT PRIMARY KEY,
        server_id INTEGER,
        first_name TEXT NOT NULL,
        last_name TEXT NOT NULL,
        email TEXT NOT NULL,
        phone TEXT NOT NULL,
        image TEXT,
        username TEXT,
        company_name TEXT,
        job_title TEXT,
        city TEXT,
        sync_status TEXT NOT NULL DEFAULT 'synced',
        is_deleted INTEGER NOT NULL DEFAULT 0,
        sync_error TEXT,
        updated_at TEXT NOT NULL
      )
    ''');

    await db.execute('''
      CREATE INDEX idx_contacts_server_id ON contacts (server_id)
    ''');

    await db.execute('''
      CREATE INDEX idx_contacts_deleted ON contacts (is_deleted)
    ''');

    await db.execute('''
      CREATE TABLE sync_queue (
        id TEXT PRIMARY KEY,
        contact_local_id TEXT NOT NULL,
        contact_server_id INTEGER,
        operation_type TEXT NOT NULL,
        payload_json TEXT NOT NULL,
        retry_count INTEGER NOT NULL DEFAULT 0,
        next_retry_at TEXT,
        last_error TEXT,
        status TEXT NOT NULL DEFAULT 'pending',
        created_at TEXT NOT NULL
      )
    ''');

    await db.execute('''
      CREATE INDEX idx_sync_queue_contact ON sync_queue (contact_local_id)
    ''');

    await db.execute('''
      CREATE TABLE sync_metadata (
        key TEXT PRIMARY KEY,
        value TEXT NOT NULL
      )
    ''');
  }

  Future<void> close() async {
    await _database?.close();
    _database = null;
  }
}
