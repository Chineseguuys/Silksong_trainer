import 'dart:convert';
import 'dart:ui' show Offset, Rect;

import 'package:flutter/services.dart' show rootBundle;

/// Static map data imported from silksong_maps / SilksongCompletionMap.
class MapData {
  MapData({
    required this.bx,
    required this.by,
    required this.bw,
    required this.bh,
    required this.labels,
    required this.rooms,
    required this.categories,
    required this.items,
    Map<String, Offset> groupShifts = const {},
    this.roomGroups = const {},
  })  : dlcGroupShifts = groupShifts,
        categoryById = {for (final c in categories) c.id: c},
        itemById = {for (final i in items) i.id: i},
        coreCategoryIds = [
          for (final c in categories)
            if (c.defaultOn) c.id,
        ],
        allCategoryIds = [for (final c in categories) c.id] {
    orderedItems = List<MapItem>.from(items);
    orderedItems.sort((a, b) {
      final ra = _rank(a);
      final rb = _rank(b);
      final r = ra.compareTo(rb);
      if (r != 0) return r;
      return a.order.compareTo(b.order);
    });
    iconPaths = {
      for (final c in categories)
        if (c.icon != null) c.icon!,
      for (final i in items) ...[
        if (i.icon != null) i.icon!,
        for (final f in i.fish)
          if (f.icon != null) f.icon!,
      ],
    };
  }

  final double bx;
  final double by;
  final double bw;
  final double bh;
  final List<MapLabel> labels;
  final List<MapRoom> rooms;
  final List<MapCategory> categories;
  final List<MapItem> items;

  /// Per-isolated-group coordinate shifts for the Sea of Sorrow panels:
  /// raw Game_Map_Hornet coordinates + shift = project map coordinates.
  final Map<String, Offset> dlcGroupShifts;

  /// GameMapScene room name -> isolated group id, used as a fallback when
  /// the backend does not report the group directly.
  final Map<String, String> roomGroups;

  late final Map<String, MapCategory> categoryById;
  late final Map<String, MapItem> itemById;
  late final List<String> coreCategoryIds;
  late final List<String> allCategoryIds;
  late final List<MapItem> orderedItems;
  late final Set<String> iconPaths;

  /// Map image rectangle in map-space (Y down).
  Rect get mapRect => Rect.fromLTWH(bx, -(by + bh), bw, bh);

  /// Initial view, slightly padded around the map bounds.
  Rect get baseView => Rect.fromLTWH(bx - 1, -(by + bh) - 1, bw + 2, bh + 2);

  /// Convert raw Game_Map_Hornet coordinates from the game (Y up) into the
  /// Flutter map canvas space (Y down), applying the DLC panel shift if the
  /// player is on an isolated Sea of Sorrow island.
  Offset mapGameToCanvas(
    double mapX,
    double mapY, {
    String group = '',
    String room = '',
  }) {
    final groupId = group.isNotEmpty ? group : (roomGroups[room] ?? '');
    final shift = dlcGroupShifts[groupId];
    return Offset(
      mapX + (shift?.dx ?? 0),
      -(mapY + (shift?.dy ?? 0)),
    );
  }

  int _rank(MapItem item) {
    final group = categoryById[item.cat]?.group;
    if (group == 'collectibles') return 2;
    if (group == 'extras') return 1;
    return 0;
  }

  static Future<MapData> load() async {
    final raw = await rootBundle.loadString('assets/map/items.json');
    final json = jsonDecode(raw) as Map<String, dynamic>;
    final bounds = (json['bounds'] as List)
        .map((e) => (e as num).toDouble())
        .toList(growable: false);

    final labels = <MapLabel>[];
    for (final rawLabel in (json['labels'] as List? ?? const [])) {
      final l = rawLabel as Map<String, dynamic>;
      labels.add(MapLabel(
        text: (l['text'] ?? '').toString(),
        x: (l['x'] as num).toDouble(),
        y: -(l['y'] as num).toDouble(),
        sub: l['sub'] == true,
      ));
    }

    final rooms = <MapRoom>[];
    for (final rawRoom in (json['rooms'] as List? ?? const [])) {
      final r = rawRoom as Map<String, dynamic>;
      final b = (r['b'] as List).map((e) => (e as num).toDouble()).toList();
      rooms.add(MapRoom(
        id: (r['id'] ?? '').toString(),
        area: (r['area'] ?? '').toString(),
        rect: Rect.fromLTWH(b[0], -(b[1] + b[3]), b[2], b[3]),
      ));
    }

    final categories = <MapCategory>[];
    for (final rawCat in (json['categories'] as List? ?? const [])) {
      final c = rawCat as Map<String, dynamic>;
      categories.add(MapCategory(
        id: c['id'].toString(),
        name: (c['name'] ?? '').toString(),
        group: (c['group'] ?? '').toString(),
        groupName: (c['groupName'] ?? '').toString(),
        defaultOn: c['defaultOn'] == true,
        icon: c['icon'] as String?,
        count: (c['count'] as num?)?.toInt() ?? 0,
      ));
    }

    final items = <MapItem>[];
    var order = 0;
    for (final rawItem in (json['items'] as List? ?? const [])) {
      final it = rawItem as Map<String, dynamic>;
      final fish = <MapFish>[];
      for (final rawFish in (it['fish'] as List? ?? const [])) {
        final f = rawFish as Map<String, dynamic>;
        fish.add(MapFish(
          name: (f['name'] ?? '').toString(),
          icon: f['icon'] as String?,
          pct: (f['pct'] as num?)?.toDouble(),
          lure: (f['lure'] as num?)?.toInt(),
        ));
      }
      final tips = <String>[
        for (final t in (it['tips'] as List? ?? const [])) t.toString(),
      ];
      final name = (it['name'] ?? '').toString();
      final area = (it['area'] ?? '').toString();
      final catName = (it['catName'] ?? '').toString();
      final fishNames = fish.map((f) => f.name).join(' ');
      final rawKey = it['key'];
      List<String>? saveKey;
      if (rawKey is List && rawKey.length >= 2) {
        saveKey = [for (final part in rawKey) part.toString()];
      }
      items.add(MapItem(
        id: it['id'].toString(),
        cat: (it['cat'] ?? '').toString(),
        catName: catName,
        name: name,
        area: area,
        x: (it['x'] as num).toDouble(),
        y: -(it['y'] as num).toDouble(),
        icon: it['icon'] as String?,
        tips: tips,
        fish: fish,
        order: order++,
        haystack: '$name $area $catName $fishNames'.toLowerCase(),
        pd: it['pd'] as String?,
        nk: it['nk'] as String?,
        en: it['en'] as String?,
        saveKey: saveKey,
      ));
    }

    final groupShifts = <String, Offset>{};
    final rawGroupShifts = json['dlcGroups'];
    if (rawGroupShifts is Map) {
      rawGroupShifts.forEach((key, value) {
        if (value is! Map) return;
        final shift = value['shift'];
        if (shift is List && shift.length >= 2) {
          groupShifts[key.toString()] = Offset(
            (shift[0] as num).toDouble(),
            (shift[1] as num).toDouble(),
          );
        }
      });
    }

    final roomGroups = <String, String>{};
    final rawRoomGroups = json['roomGroups'];
    if (rawRoomGroups is Map) {
      rawRoomGroups.forEach((key, value) {
        roomGroups[key.toString()] = value.toString();
      });
    }

    return MapData(
      bx: bounds[0],
      by: bounds[1],
      bw: bounds[2],
      bh: bounds[3],
      labels: labels,
      rooms: rooms,
      categories: categories,
      items: items,
      groupShifts: groupShifts,
      roomGroups: roomGroups,
    );
  }
}

class MapCategory {
  const MapCategory({
    required this.id,
    required this.name,
    required this.group,
    required this.groupName,
    required this.defaultOn,
    required this.icon,
    required this.count,
  });

  final String id;
  final String name;
  final String group;
  final String groupName;
  final bool defaultOn;
  final String? icon;
  final int count;
}

class MapItem {
  const MapItem({
    required this.id,
    required this.cat,
    required this.catName,
    required this.name,
    required this.area,
    required this.x,
    required this.y,
    required this.icon,
    required this.tips,
    required this.fish,
    required this.order,
    required this.haystack,
    this.pd,
    this.nk,
    this.en,
    this.saveKey,
  });

  final String id;
  final String cat;
  final String catName;
  final String name;
  final String area;
  final double x;
  final double y;
  final String? icon;
  final List<String> tips;
  final List<MapFish> fish;
  final int order;
  final String haystack;

  /// Exact PlayerData field name from the upstream completion map, if any.
  final String? pd;

  /// Localisation/type key from upstream data (used for crests / relic types).
  final String? nk;

  /// Upstream English/internal item name (used to match ToolItem/CollectableItem).
  final String? en;

  /// Scene persistent-bool key `[sceneName, objectName]` (the pickup's
  /// PersistentBoolItem stores it in SceneData.PersistentBools), if any.
  final List<String>? saveKey;
}

class MapFish {
  const MapFish({
    required this.name,
    required this.icon,
    required this.pct,
    required this.lure,
  });

  final String name;
  final String? icon;
  final double? pct;
  final int? lure;
}

class MapLabel {
  const MapLabel({
    required this.text,
    required this.x,
    required this.y,
    required this.sub,
  });

  final String text;
  final double x;
  final double y;
  final bool sub;
}

class MapRoom {
  const MapRoom({
    required this.id,
    required this.area,
    required this.rect,
  });

  final String id;
  final String area;
  final Rect rect;
}
