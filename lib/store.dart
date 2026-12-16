import 'dart:ffi';
import 'dart:io';
import 'package:ffi/ffi.dart';

typedef Str = Pointer<Utf8>;
typedef Table = Pointer<Str>;
final _dll = DynamicLibrary.open(
  Platform.isMacOS ? '/usr/lib/libsqlite3.dylib' : 'winsqlite3.dll',
);
final _open = _dll
    .lookupFunction<
      Int32 Function(Str, Pointer<Pointer<Void>>),
      int Function(Str, Pointer<Pointer<Void>>)
    >('sqlite3_open');
final _query = _dll
    .lookupFunction<
      Int32 Function(
        Pointer<Void>,
        Str,
        Pointer<Table>,
        Pointer<Int32>,
        Pointer<Int32>,
        Pointer<Str>,
      ),
      int Function(
        Pointer<Void>,
        Str,
        Pointer<Table>,
        Pointer<Int32>,
        Pointer<Int32>,
        Pointer<Str>,
      )
    >('sqlite3_get_table');
final _free = _dll.lookupFunction<Void Function(Table), void Function(Table)>(
  'sqlite3_free_table',
);
final _close = _dll
    .lookupFunction<Int32 Function(Pointer<Void>), int Function(Pointer<Void>)>(
      'sqlite3_close',
    );

String _databasePath() {
  final root = Platform.isMacOS
      ? "${Platform.environment['HOME']!}/Library/Application Support"
      : Platform.environment['LOCALAPPDATA']!;
  final dir = Directory('$root/DrinkWaterCat')..createSync(recursive: true);
  return '${dir.path}/cat.db';
}

class Store {
  late final Pointer<Void> db;
  Store([String? path]) {
    using((arena) {
      final ptr = arena<Pointer<Void>>();
      final file = path ?? _databasePath();
      if (_open(file.toNativeUtf8(allocator: arena), ptr) != 0)
        throw StateError('无法打开数据库');
      db = ptr.value;
    });
    run(
      'CREATE TABLE IF NOT EXISTS prefs(k TEXT PRIMARY KEY,v INTEGER); CREATE TABLE IF NOT EXISTS drinks(t INTEGER PRIMARY KEY)',
    );
  }
  List<String> run(String sql) => using((a) {
    final table = a<Table>(), rows = a<Int32>(), cols = a<Int32>();
    final rc = _query(
      db,
      sql.toNativeUtf8(allocator: a),
      table,
      rows,
      cols,
      nullptr,
    );
    if (rc != 0) throw StateError('SQLite $rc');
    try {
      return List.generate(
        rows.value * cols.value,
        (i) => table.value[cols.value + i].toDartString(),
      );
    } finally {
      _free(table.value);
    }
  });
  Map<String, int> read() {
    final list = run('SELECT k,v FROM prefs');
    return {
      for (int i = 0; i < list.length; i += 2) list[i]: int.parse(list[i + 1]),
    };
  }

  void save(Map<String, int> values, {int? drink}) {
    final rows = values.entries.map((e) => "('${e.key}',${e.value})").join(',');
    try {
      run(
        'BEGIN; INSERT OR REPLACE INTO prefs VALUES $rows; ${drink == null ? "" : "INSERT INTO drinks VALUES ($drink);"} COMMIT;',
      );
    } catch (_) {
      run('ROLLBACK');
      rethrow;
    }
  }

  int count(DateTime now) {
    final start = DateTime(now.year, now.month, now.day).millisecondsSinceEpoch;
    final end = DateTime(
      now.year,
      now.month,
      now.day + 1,
    ).millisecondsSinceEpoch;
    return int.parse(
      run('SELECT COUNT(*) FROM drinks WHERE t >= $start AND t < $end').single,
    );
  }

  void close() => _close(db);
}
