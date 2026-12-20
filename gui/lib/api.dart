import 'dart:async';
import 'dart:convert';
import 'dart:io';

/// Client for the in-game BepInEx plugin's tiny local HTTP API.
class TrainerApi {
  TrainerApi({this.port = 8765});

  static const String host = '127.0.0.1';
  final int port;

  final HttpClient _client = HttpClient()
    ..connectionTimeout = const Duration(milliseconds: 900)
    ..idleTimeout = const Duration(seconds: 2);

  String get baseUrl => 'http://$host:$port';

  Future<Map<String, dynamic>> state() => _request('/api/state');

  Future<Map<String, dynamic>> ping() => _request('/api/ping');

  Future<Map<String, dynamic>> setField(String field, Object value) =>
      _request('/api/set', {'field': field, 'value': '$value'});

  Future<Map<String, dynamic>> setCheat(String name, bool enabled) =>
      _request('/api/cheat', {'name': name, 'enabled': enabled ? '1' : '0'});

  Future<Map<String, dynamic>> action(String name) =>
      _request('/api/action', {'name': name});

  Future<Map<String, dynamic>> tools() => _request('/api/tools');

  Future<Map<String, dynamic>> setTool(String name, bool enabled) =>
      _request('/api/tool', {'name': name, 'enabled': enabled ? '1' : '0'});

  Future<Map<String, dynamic>> clearForcedTools() =>
      _request('/api/tools/clear');

  Future<Map<String, dynamic>> fleas() => _request('/api/fleas');

  Future<Map<String, dynamic>> setFleaPins(bool enabled) =>
      _request('/api/fleas/pins', {'enabled': enabled ? '1' : '0'});

  Future<Map<String, dynamic>> collectibles() =>
      _request('/api/collectibles');

  Future<Map<String, dynamic>> sceneCollectibles() =>
      _request('/api/collectibles/scene');

  Future<Map<String, dynamic>> pd(List<String> fields) =>
      _request('/api/pd', {'fields': fields.join(',')});

  /// Queries per-scene persistent bools; entries are "SceneName|PersistentID".
  Future<Map<String, dynamic>> persistentBools(List<String> keys) async {
    if (keys.isEmpty) {
      return _request('/api/persistent', {'keys': ''});
    }
    // Keep each query well below the plugin's fixed 8 KB request buffer.
    const chunkSize = 20;
    final mergedValues = <String, dynamic>{};
    var inGame = true;
    for (var i = 0; i < keys.length; i += chunkSize) {
      final end = i + chunkSize < keys.length ? i + chunkSize : keys.length;
      final chunk = keys.sublist(i, end);
      final res = await _request('/api/persistent', {'keys': chunk.join(',')});
      if (res['inGame'] != true) inGame = false;
      final values = res['values'];
      if (values is Map) {
        values.forEach((scene, ids) {
          if (ids is! Map) return;
          final key = scene.toString();
          final existing = mergedValues[key];
          final target = existing is Map<String, dynamic>
              ? existing
              : <String, dynamic>{};
          ids.forEach((id, value) {
            target[id.toString()] = value;
          });
          mergedValues[key] = target;
        });
      }
    }
    return {'ok': true, 'inGame': inGame, 'values': mergedValues};
  }

  Future<Map<String, dynamic>> relics() => _request('/api/relics');

  Future<Map<String, dynamic>> player() => _request('/api/player');

  Future<Map<String, dynamic>> crests() => _request('/api/crests');

  Future<Map<String, dynamic>> _request(
    String path, [
    Map<String, String>? query,
  ]) async {
    final uri = Uri.parse('$baseUrl$path').replace(queryParameters: query);
    final request = await _client.getUrl(uri).timeout(
      const Duration(seconds: 2),
    );
    final response = await request.close().timeout(const Duration(seconds: 2));
    final text = await response
        .transform(utf8.decoder)
        .join()
        .timeout(const Duration(seconds: 2));

    if (response.statusCode != 200) {
      throw HttpException('HTTP ${response.statusCode}: $text');
    }

    final decoded = jsonDecode(text);
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('Unexpected API response');
    }
    return decoded;
  }
}

/// Convenience readers for the flat state document.
extension StateMap on Map<String, dynamic> {
  int intOf(String key, [int fallback = 0]) {
    final value = this[key];
    if (value is int) return value;
    if (value is num) return value.toInt();
    return fallback;
  }

  double doubleOf(String key, [double fallback = 0]) {
    final value = this[key];
    if (value is num) return value.toDouble();
    return fallback;
  }

  bool boolOf(String key, [bool fallback = false]) {
    final value = this[key];
    return value is bool ? value : fallback;
  }

  Map<String, dynamic> mapOf(String key) {
    final value = this[key];
    return value is Map<String, dynamic> ? value : const {};
  }

  String stringOf(String key, [String fallback = '']) {
    final value = this[key];
    return value is String ? value : fallback;
  }
}
