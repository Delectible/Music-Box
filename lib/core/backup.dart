import 'dart:convert';
import 'dart:io';

import 'package:shared_preferences/shared_preferences.dart';

import 'native.dart';

/// Settings, playlists, favourites and play history (everything Roadie
/// keeps in its preferences) to and from a file in the device's main
/// storage, which survives uninstalling Roadie.
class Backup {
  static const name = 'Roadie-backup.json';

  static Future<File> file() async => File('${(await Native.roots()).first}/$name');

  static Future<bool> exists() async {
    try {
      return (await file()).existsSync();
    } on Object {
      return false;
    }
  }

  /// Writes the backup; returns where.
  static Future<String> save() async {
    final p = await SharedPreferences.getInstance();
    final data = <String, Object?>{};
    for (final k in p.getKeys()) {
      final v = p.get(k);
      data[k] = v is List ? {'list': v} : v;
    }
    final f = await file();
    await f.writeAsString(
      jsonEncode({'roadie': 1, 'saved': DateTime.now().toIso8601String(), 'prefs': data}),
    );
    return f.path;
  }

  /// Puts a backup back (Roadie must restart to use it). Returns how many
  /// values were restored.
  static Future<int> restore() async {
    final m = jsonDecode(await (await file()).readAsString()) as Map<String, Object?>;
    final data = (m['prefs'] as Map).cast<String, Object?>();
    final p = await SharedPreferences.getInstance();
    var n = 0;
    for (final e in data.entries) {
      final v = e.value;
      if (v is bool) {
        await p.setBool(e.key, v);
      } else if (v is int) {
        await p.setInt(e.key, v);
      } else if (v is double) {
        await p.setDouble(e.key, v);
      } else if (v is String) {
        await p.setString(e.key, v);
      } else if (v is Map && v['list'] is List) {
        await p.setStringList(e.key, (v['list'] as List).map((x) => '$x').toList());
      } else {
        continue;
      }
      n++;
    }
    return n;
  }

  /// A fresh install (nothing saved yet) with a backup lying around.
  static Future<bool> offerOnStart() async {
    final p = await SharedPreferences.getInstance();
    return p.getKeys().length < 3 && await exists();
  }
}
