import 'map_data.dart';

class CrestStatus {
  const CrestStatus({
    required this.name,
    required this.display,
    required this.unlocked,
    required this.upgradedUnlocked,
    required this.baseVersion,
    required this.hidden,
  });

  final String name;
  final String display;
  final bool unlocked;
  final bool upgradedUnlocked;
  final bool baseVersion;
  final bool hidden;
}

/// Resolves exact per-location collected status for map items from the game.
/// Only items with a reliable one-to-one game state mapping return a value;
/// aggregate categories that are not mapped yet return null and stay on
/// manual map progress.
class MapGameStatus {
  MapGameStatus({
    required this.inGame,
    required this.pdValues,
    required this.tools,
    required this.collectibles,
    required this.crests,
    required this.persistentBools,
  });

  final bool inGame;
  final Map<String, bool> pdValues;
  final Map<String, bool> tools;
  final Map<String, bool> collectibles;
  final List<CrestStatus> crests;

  /// Saved per-scene persistent bools: sceneName -> objectName -> value.
  final Map<String, Map<String, bool>> persistentBools;

  static const Map<String, String> _toolAliases = {
    'cogfly': 'cogwork flier',
    'pimpillo': 'pimpilo',
  };

  static const Map<String, String> _collectibleAliases = {
    'pale oil': 'pale_oil',
  };

  static const Map<String, String> _keyPdFields = {
    'slab key a': 'HasSlabKeyA',
    'slab key b': 'HasSlabKeyB',
    'slab key c': 'HasSlabKeyC',
  };

  static const Map<String, String> _relicCollectibleByNk = {
    'UI/INV_NAME_R_ANCIENT_EGG': 'r ancient egg',
    'UI/INV_NAME_R_PSALM_CYL_MELODY': 'r librarian melody cylinder',
  };

  static const Map<String, List<String>> _crestCandidates = {
    'Tools/CREST_WARRIOR_NAME': ['warrior'],
    'Bay/CREST_SEAFARER_NAME': ['seafarer'],
    'Tools/CREST_PILGRIM_NAME': ['wanderer', 'pilgrim'],
    'Tools/CREST_REAPER_NAME': ['reaper'],
    'Tools/CREST_SPELL_NAME': ['spell'],
    'Tools/CREST_TOOLMASTER_NAME': ['toolmaster'],
    'Tools/CREST_HUNTER_NAME': ['hunter'],
    'Tools/CREST_WITCH_NAME': ['witch'],
  };

  static String _norm(String? value) => (value ?? '').trim().toLowerCase();

  static MapGameStatus fromApi({
    required Map<String, dynamic> pdResponse,
    required Map<String, dynamic> toolsResponse,
    required Map<String, dynamic> collectiblesResponse,
    required Map<String, dynamic> crestsResponse,
    required Map<String, dynamic> persistentResponse,
  }) {
    final inGame = pdResponse['inGame'] == true;
    final pdValues = <String, bool>{};
    final rawValues = pdResponse['values'];
    if (rawValues is Map) {
      rawValues.forEach((key, value) {
        if (value is bool) {
          pdValues[key.toString()] = value;
        }
      });
    }

    final tools = <String, bool>{};
    final rawTools = toolsResponse['tools'];
    if (rawTools is List) {
      for (final raw in rawTools) {
        if (raw is Map) {
          final name = _norm(raw['name']?.toString());
          if (name.isNotEmpty) {
            tools[name] = raw['unlocked'] == true;
          }
        }
      }
    }

    final collectibles = <String, bool>{};
    final rawCollectibles = collectiblesResponse['items'];
    if (rawCollectibles is List) {
      for (final raw in rawCollectibles) {
        if (raw is Map) {
          final name = _norm(raw['name']?.toString());
          if (name.isNotEmpty) {
            collectibles[name] = raw['collected'] == true;
          }
        }
      }
    }

    final crests = <CrestStatus>[];
    final rawCrests = crestsResponse['crests'];
    if (rawCrests is List) {
      for (final raw in rawCrests) {
        if (raw is Map) {
          crests.add(CrestStatus(
            name: raw['name']?.toString() ?? '',
            display: raw['display']?.toString() ?? '',
            unlocked: raw['unlocked'] == true,
            upgradedUnlocked: raw['upgradedUnlocked'] == true,
            baseVersion: raw['baseVersion'] != false,
            hidden: raw['hidden'] == true,
          ));
        }
      }
    }

    final persistentBools = <String, Map<String, bool>>{};
    final rawPersistent = persistentResponse['values'];
    if (rawPersistent is Map) {
      rawPersistent.forEach((scene, ids) {
        if (ids is! Map) return;
        final perScene = <String, bool>{};
        ids.forEach((id, value) {
          if (value is bool) {
            perScene[id.toString()] = value;
          }
        });
        persistentBools[scene.toString()] = perScene;
      });
    }

    return MapGameStatus(
      inGame: inGame,
      pdValues: pdValues,
      tools: tools,
      collectibles: collectibles,
      crests: crests,
      persistentBools: persistentBools,
    );
  }

  bool? resolve(MapItem item) {
    // 1. Upstream PlayerData field mapping (fleas, abilities, maps, melodies,
    //    silk hearts, some keys/relics/mementos).
    final pd = item.pd;
    if (pd != null && pdValues.containsKey(pd)) {
      return pdValues[pd];
    }

    // 1b. Mask shards: each "Heart Piece" pickup has a PersistentBoolItem whose
    //     "Activated" bool is saved in SceneData.PersistentBools under
    //     (scene, object name), e.g. Peak_04c / "Heart Piece". This gives the
    //     exact per-location state instead of the aggregate heartPieces count.
    if (item.cat == 'mask') {
      final key = item.saveKey;
      if (key != null && key.length >= 2) {
        final value = persistentBools[key[0]]?[key[1]];
        if (value != null) return value;
      }
      return null;
    }

    final enNorm = _norm(item.en);

    // 2. Slab keys use PlayerData fields not present in upstream pd metadata.
    final keyPd = _keyPdFields[enNorm];
    if (keyPd != null && pdValues.containsKey(keyPd)) {
      return pdValues[keyPd];
    }

    // 3. Tools: English/internal name matches ToolItem.name (2 aliases).
    if (item.cat == 'tool') {
      final name = _toolAliases[enNorm] ?? enNorm;
      if (tools.containsKey(name)) {
        return tools[name];
      }
    }

    // 4. Collectables with distinct internal names.
    if (item.cat == 'memento' || item.cat == 'key' || item.cat == 'paleoil') {
      final name = _collectibleAliases[enNorm] ?? enNorm;
      if (collectibles.containsKey(name)) {
        return collectibles[name];
      }
    }

    // 5. Relics with only one map location are exact; multi-location relic
    //    types stay on manual progress (see docs/TODO.md).
    if (item.cat == 'relic') {
      final colName = _relicCollectibleByNk[item.nk];
      if (colName != null && collectibles.containsKey(colName)) {
        return collectibles[colName];
      }
    }

    // 6. Crests: match localized type key against ToolCrest names.
    if (item.cat == 'crest') {
      return _resolveCrest(item);
    }

    return null;
  }

  bool? _resolveCrest(MapItem item) {
    final nk = item.nk ?? '';
    final candidates = _crestCandidates[nk];
    if (candidates != null) {
      final matches = crests
          .where((c) {
            final name = _norm(c.name);
            return candidates.any((candidate) => name.contains(candidate));
          })
          .toList();

      if (matches.isNotEmpty) {
        if (nk == 'Tools/CREST_HUNTER_NAME') {
          // Hunter has multiple versions (base / v2 / v3). The map point is
          // the upgraded weapon crest; prefer the highest version.
          for (final exact in const ['hunter_v3', 'hunter3', 'huntercrest3']) {
            for (final crest in matches) {
              if (_norm(crest.name) == exact) {
                return crest.unlocked || crest.upgradedUnlocked;
              }
            }
          }
          final nonBase = matches.where((c) => !c.baseVersion).toList();
          if (nonBase.isNotEmpty) {
            // Prefer the crest whose upgraded version is unlocked.
            final upgraded = nonBase.where((c) => c.upgradedUnlocked).toList();
            if (upgraded.isNotEmpty) return upgraded.first.unlocked;
            return nonBase.last.unlocked;
          }
          final upgraded = matches.where((c) => c.upgradedUnlocked).toList();
          if (upgraded.isNotEmpty) return upgraded.first.unlocked;
        }
        return matches.first.unlocked;
      }
    }

    // Fallback: localized crest display name.
    if (item.name.isNotEmpty) {
      for (final crest in crests) {
        if (crest.display == item.name) {
          return crest.unlocked;
        }
      }
    }
    return null;
  }
}
