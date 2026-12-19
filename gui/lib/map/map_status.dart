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
/// Core collectibles have a reliable game-state mapping; anything without one
/// returns null and falls back to manual map progress.
class MapGameStatus {
  MapGameStatus({
    required this.inGame,
    required this.pdValues,
    required this.tools,
    required this.collectibles,
    required this.crests,
    required this.persistentBools,
    required this.relicStates,
    required this.relicDataLoaded,
  });

  final bool inGame;
  final Map<String, bool> pdValues;
  final Map<String, bool> tools;
  final Map<String, bool> collectibles;
  final List<CrestStatus> crests;

  /// Saved per-scene persistent bools: sceneName -> objectName -> value.
  final Map<String, Map<String, bool>> persistentBools;

  /// Per-relic collected state keyed by punctuation-stripped asset name.
  final Map<String, bool> relicStates;

  /// Whether `/api/relics` returned valid in-game data. When true, a relic
  /// missing from [relicStates] is simply not collected yet.
  final bool relicDataLoaded;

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

  static final RegExp _nonAlnum = RegExp(r'[^a-z0-9]');

  static String _norm(String? value) => (value ?? '').trim().toLowerCase();

  static String _normAsset(String? value) =>
      _norm(value).replaceAll(_nonAlnum, '');

  static MapGameStatus fromApi({
    required Map<String, dynamic> pdResponse,
    required Map<String, dynamic> toolsResponse,
    required Map<String, dynamic> collectiblesResponse,
    required Map<String, dynamic> crestsResponse,
    required Map<String, dynamic> persistentResponse,
    required Map<String, dynamic> relicsResponse,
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
            collectibles[name] =
                raw['collected'] == true || raw['deposited'] == true;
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

    final relicStates = <String, bool>{};
    final rawRelics = relicsResponse['relics'];
    if (rawRelics is List) {
      for (final raw in rawRelics) {
        if (raw is Map) {
          final name = _normAsset(raw['name']?.toString());
          if (name.isNotEmpty) {
            relicStates[name] = raw['collected'] == true;
          }
        }
      }
    }

    return MapGameStatus(
      inGame: inGame,
      pdValues: pdValues,
      tools: tools,
      collectibles: collectibles,
      crests: crests,
      persistentBools: persistentBools,
      relicStates: relicStates,
      relicDataLoaded: relicsResponse['inGame'] == true,
    );
  }

  bool? _persistentFor(MapItem item) {
    final key = item.saveKey;
    if (key == null || key.length < 2) return null;
    final scene = persistentBools[key[0]];
    if (scene == null) return null;
    return scene[key[1]];
  }

  bool? _collectibleFor(MapItem item, String enNorm) {
    final name = _collectibleAliases[enNorm] ?? enNorm;
    return collectibles[name];
  }

  bool? resolve(MapItem item) {
    // 1. Upstream PlayerData field mapping (fleas, abilities, maps, melodies,
    //    silk hearts, pd-backed keys/mementos/relics).
    final pd = item.pd;
    if (pd != null && pdValues.containsKey(pd)) {
      return pdValues[pd];
    }

    final enNorm = _norm(item.en);

    switch (item.cat) {
      case 'mask':
      case 'spool':
      case 'locket':
      case 'craftmetal':
        // Each pickup has its own PersistentBoolItem saved in
        // SceneData.PersistentBools under (scene, object name).
        return _persistentFor(item);

      case 'paleoil':
        // The pickup flag survives using the oil (inventory count drops to 0).
        final pb = _persistentFor(item);
        if (pb != null) return pb;
        return _collectibleFor(item, enNorm);

      case 'memento':
        // Pickup flag, or inventory/deposited state (deposited mementos have 0
        // in inventory but remain collected).
        final pb = _persistentFor(item);
        final col = _collectibleFor(item, enNorm);
        if (pb == true) return true;
        if (col != null) return col || (pb ?? false);
        return pb;

      case 'key':
        // Per-pickup flag (survives consuming the key) combined with slab key
        // PlayerData fields; Simple Key is shared by two map locations so the
        // shared inventory count is not used when a per-pickup key exists.
        final pb = _persistentFor(item);
        final keyPd = _keyPdFields[enNorm];
        final keyField = keyPd != null ? pdValues[keyPd] : null;
        if (pb != null || keyField != null) {
          return (pb == true) || (keyField == true);
        }
        return _collectibleFor(item, enNorm);

      case 'relic':
        final relicValue = relicStates[_normAsset(item.en)];
        if (relicValue != null) return relicValue;
        if (relicDataLoaded) return false;
        final colName = _relicCollectibleByNk[item.nk];
        if (colName != null && collectibles.containsKey(colName)) {
          return collectibles[colName];
        }
        return null;

      case 'tool':
        final name = _toolAliases[enNorm] ?? enNorm;
        return tools[name];

      case 'crest':
        return _resolveCrest(item);

      default:
        return null;
    }
  }

  bool? _resolveCrest(MapItem item) {
    // The item icon filename is the ToolCrest asset name (e.g. Hunter_v3,
    // Seafarer, Spell), matching how upstream checks `crest.IsUnlocked`.
    final iconPath = item.icon;
    if (iconPath != null && iconPath.isNotEmpty) {
      var iconName = iconPath.split('/').last;
      final dot = iconName.lastIndexOf('.');
      if (dot > 0) iconName = iconName.substring(0, dot);
      final want = _norm(iconName);
      for (final crest in crests) {
        if (_norm(crest.name) == want) return crest.unlocked;
      }
    }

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
        // Prefer the base crest; otherwise treat any unlocked variant as owned.
        final base = matches.where((c) => c.baseVersion).toList();
        if (base.isNotEmpty) return base.first.unlocked;
        if (nk == 'Tools/CREST_HUNTER_NAME') {
          for (final exact in const ['hunter_v3', 'hunter3', 'huntercrest3']) {
            for (final crest in matches) {
              if (_norm(crest.name) == exact) {
                return crest.unlocked || crest.upgradedUnlocked;
              }
            }
          }
        }
        final upgraded = matches.where((c) => c.upgradedUnlocked).toList();
        if (upgraded.isNotEmpty) return upgraded.first.unlocked;
        return matches.any((c) => c.unlocked);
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
