import 'package:flutter_test/flutter_test.dart';

import 'package:silksong_trainer/map/map_data.dart';
import 'package:silksong_trainer/map/map_status.dart';

MapItem _item({
  String cat = 'mask',
  List<String>? saveKey,
  String? pd,
  String? nk,
  String? en,
  String? icon,
  String name = '面具碎片',
}) =>
    MapItem(
      id: 'peak_04c:Heart Piece',
      cat: cat,
      catName: '面具碎片',
      name: name,
      area: '雪灵山',
      x: 0,
      y: 0,
      icon: icon,
      tips: const [],
      fish: const [],
      order: 0,
      haystack: '',
      pd: pd,
      nk: nk,
      en: en,
      saveKey: saveKey,
    );

MapGameStatus _status({
  Map<String, dynamic> pdValues = const {},
  Map<String, dynamic> tools = const {},
  List<dynamic> collectibles = const [],
  List<dynamic> crests = const [],
  Map<String, dynamic> persistent = const {},
  List<dynamic> relics = const [],
}) =>
    MapGameStatus.fromApi(
      pdResponse: {'inGame': true, 'values': pdValues},
      toolsResponse: {'tools': tools},
      collectiblesResponse: {'items': collectibles},
      crestsResponse: {'crests': crests},
      persistentResponse: {'inGame': true, 'values': persistent},
      relicsResponse: {'inGame': true, 'relics': relics},
    );

void main() {
  test('mask shards resolve from SceneData persistent bools', () {
    final status = _status(persistent: {
      'Peak_04c': {'Heart Piece': true},
      'Peak_06': {'Heart Piece': false},
    });

    expect(
      status.resolve(_item(saveKey: ['Peak_04c', 'Heart Piece'])),
      isTrue,
    );
    expect(
      status.resolve(_item(saveKey: ['Peak_06', 'Heart Piece'])),
      isFalse,
    );
    // Unknown key falls back to manual progress instead of guessing.
    expect(
      status.resolve(_item(saveKey: ['Unknown_Room', 'Heart Piece'])),
      isNull,
    );
    // Missing key metadata also stays on manual progress.
    expect(status.resolve(_item()), isNull);
  });

  test('pickup persistent bools resolve spool/locket/craftmetal/paleoil', () {
    final status = _status(persistent: {
      'Arborium_09': {'Silk Spool': true},
      'Ant_20': {'Collectable Item Pickup': false},
      'Bone_07': {'Collectable Item Pickup - Tool Metal': true},
      'Library_03': {'Collectable Item Pickup': true},
    });

    expect(
      status.resolve(_item(
        cat: 'spool',
        saveKey: ['Arborium_09', 'Silk Spool'],
      )),
      isTrue,
    );
    expect(
      status.resolve(_item(
        cat: 'locket',
        saveKey: ['Ant_20', 'Collectable Item Pickup'],
      )),
      isFalse,
    );
    expect(
      status.resolve(_item(
        cat: 'craftmetal',
        saveKey: ['Bone_07', 'Collectable Item Pickup - Tool Metal'],
      )),
      isTrue,
    );
    expect(
      status.resolve(_item(
        cat: 'paleoil',
        saveKey: ['Library_03', 'Collectable Item Pickup'],
      )),
      isTrue,
    );
  });

  test('keys use per-pickup state instead of shared inventory count', () {
    final status = _status(
      pdValues: {'HasSlabKeyA': true, 'CollectedDustCageKey': true},
      collectibles: [
        {'name': 'Simple Key', 'collected': true, 'amount': 1},
      ],
      persistent: {
        'Bellshrine_Coral': {'Collectable Item Pickup': false},
        'Bay_Island_Lab': {'Collectable Item Pickup': true},
        'Slab_14': {'Collectable Item Pickup (1)': true},
      },
    );

    // Another Simple Key in inventory must not mark this location collected.
    expect(
      status.resolve(_item(
        cat: 'key',
        en: 'Simple Key',
        saveKey: ['Bellshrine_Coral', 'Collectable Item Pickup'],
      )),
      isFalse,
    );
    // Consumed unique key still counts via its pickup flag.
    expect(
      status.resolve(_item(
        cat: 'key',
        en: 'Bay Island Lab Key',
        saveKey: ['Bay_Island_Lab', 'Collectable Item Pickup'],
      )),
      isTrue,
    );
    expect(
      status.resolve(_item(
        cat: 'key',
        en: 'Slab Key A',
        saveKey: ['Slab_14', 'Collectable Item Pickup (1)'],
      )),
      isTrue,
    );
    expect(
      status.resolve(_item(
        cat: 'key',
        en: 'Simple Key',
        pd: 'CollectedDustCageKey',
        saveKey: ['Dust_06', 'Collectable Item SimpleKey'],
      )),
      isTrue,
    );
  });

  test('relics resolve by normalized asset name and keep deposits', () {
    final status = _status(
      relics: [
        {'name': 'Seal Chit Aspid_01', 'collected': true, 'deposited': true},
        {'name': 'Bone Record Bay Fort', 'collected': false, 'deposited': false},
      ],
    );

    expect(
      status.resolve(_item(
        cat: 'relic',
        en: 'Seal Chit Aspid 01',
        nk: 'UI/INV_NAME_R_SEAL_CHIT',
      )),
      isTrue,
    );
    expect(
      status.resolve(_item(
        cat: 'relic',
        en: 'Bone Record Bay Fort',
        nk: 'UI/INV_NAME_R_BONE_RECORD',
      )),
      isFalse,
    );
    // With valid /api/relics data, an unlisted relic is not collected yet.
    expect(
      status.resolve(_item(
        cat: 'relic',
        en: 'Unlisted Relic',
        nk: 'UI/INV_NAME_R_SEAL_CHIT',
      )),
      isFalse,
    );
  });

  test('mementos stay collected when deposited or flagged', () {
    final status = _status(
      pdValues: {'PickedUpCrowMemento': true},
      collectibles: [
        {'name': 'Memento Surface', 'collected': false, 'amount': 0, 'deposited': true},
        {'name': 'Reelbug Memento', 'collected': true, 'amount': 1},
      ],
      persistent: {
        'Ant_Queen': {'Collectable Item Pickup': true},
      },
    );

    expect(
      status.resolve(_item(
        cat: 'memento',
        en: 'Memento Surface',
        saveKey: ['Abandoned_town', 'Collectable Item Pickup'],
      )),
      isTrue,
    );
    expect(
      status.resolve(_item(
        cat: 'memento',
        en: 'Hunter Heart',
        saveKey: ['Ant_Queen', 'Collectable Item Pickup'],
      )),
      isTrue,
    );
    expect(
      status.resolve(_item(
        cat: 'memento',
        en: 'Reelbug Memento',
      )),
      isTrue,
    );
    expect(
      status.resolve(_item(
        cat: 'memento',
        en: 'Crowman Memento',
        pd: 'PickedUpCrowMemento',
      )),
      isTrue,
    );
  });

  test('crest status matches icon asset name exactly', () {
    final status = _status(crests: [
      {'name': 'Hunter', 'display': '猎手', 'unlocked': true, 'upgradedUnlocked': true, 'baseVersion': true},
      {'name': 'Hunter_v3', 'display': '猎手', 'unlocked': false, 'upgradedUnlocked': false, 'baseVersion': false},
      {'name': 'Seafarer', 'display': '远航者', 'unlocked': true, 'upgradedUnlocked': false, 'baseVersion': true},
      {'name': 'Seafarer_v2', 'display': '远航者', 'unlocked': false, 'upgradedUnlocked': false, 'baseVersion': false},
    ]);

    expect(
      status.resolve(_item(
        cat: 'crest',
        name: '猎手',
        nk: 'Tools/CREST_HUNTER_NAME',
        icon: 'assets/map/icons/Hunter_v3.png',
      )),
      isFalse,
    );
    expect(
      status.resolve(_item(
        cat: 'crest',
        name: '远航者',
        nk: 'Bay/CREST_SEAFARER_NAME',
        icon: 'assets/map/icons/Seafarer.png',
      )),
      isTrue,
    );
  });
}
