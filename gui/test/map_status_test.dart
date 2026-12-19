import 'package:flutter_test/flutter_test.dart';

import 'package:silksong_trainer/map/map_data.dart';
import 'package:silksong_trainer/map/map_status.dart';

MapItem _item({String cat = 'mask', List<String>? saveKey}) => MapItem(
      id: 'peak_04c:Heart Piece',
      cat: cat,
      catName: '面具碎片',
      name: '面具碎片',
      area: '雪灵山',
      x: 0,
      y: 0,
      icon: null,
      tips: const [],
      fish: const [],
      order: 0,
      haystack: '',
      saveKey: saveKey,
    );

void main() {
  test('mask shards resolve from SceneData persistent bools', () {
    final status = MapGameStatus.fromApi(
      pdResponse: {'inGame': true, 'values': <String, dynamic>{}},
      toolsResponse: {'tools': <dynamic>[]},
      collectiblesResponse: {'items': <dynamic>[]},
      crestsResponse: {'crests': <dynamic>[]},
      persistentResponse: {
        'ok': true,
        'values': {
          'Peak_04c': {'Heart Piece': true},
          'Peak_06': {'Heart Piece': false},
        },
      },
    );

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
}
