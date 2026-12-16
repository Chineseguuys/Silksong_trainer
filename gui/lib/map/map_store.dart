import 'dart:convert';
import 'dart:io';

class MapProgress {
  const MapProgress({
    required this.done,
    required this.enabledCats,
    required this.hideDone,
  });

  final Set<String> done;
  final Set<String>? enabledCats;
  final bool hideDone;
}

/// Persists manual "collected" marks and category filters as a small JSON file
/// under the user's config directory (equivalent to the web map's localStorage).
class MapStore {
  static File _progressFile() {
    final env = Platform.environment;
    final configHome = env['XDG_CONFIG_HOME'] ??
        '${env['HOME'] ?? '.'}/.config';
    return File('$configHome/silksong-trainer/map_progress.json');
  }

  static Future<MapProgress> load() async {
    try {
      final file = _progressFile();
      if (!await file.exists()) {
        return const MapProgress(done: {}, enabledCats: null, hideDone: false);
      }
      final json = jsonDecode(await file.readAsString()) as Map<String, dynamic>;
      final done = <String>{
        for (final id in (json['done'] as List? ?? const [])) id.toString(),
      };
      final rawCats = json['cats'];
      final enabled = rawCats is List
          ? <String>{for (final id in rawCats) id.toString()}
          : null;
      return MapProgress(
        done: done,
        enabledCats: enabled,
        hideDone: json['hideDone'] == true,
      );
    } catch (_) {
      return const MapProgress(done: {}, enabledCats: null, hideDone: false);
    }
  }

  static Future<void> save({
    required Set<String> done,
    required Set<String> enabledCats,
    required bool hideDone,
  }) async {
    try {
      final file = _progressFile();
      await file.parent.create(recursive: true);
      await file.writeAsString(jsonEncode({
        'done': done.toList(),
        'cats': enabledCats.toList(),
        'hideDone': hideDone,
      }));
    } catch (_) {
      // Progress persistence is best-effort; ignore disk errors.
    }
  }
}
