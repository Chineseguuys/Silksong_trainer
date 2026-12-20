import 'package:flutter_test/flutter_test.dart';

import 'package:silksong_trainer/map/map_data.dart';

void main() {
  test('raw game map coordinates map to canvas and apply DLC panel shifts', () {
    final data = MapData(
      bx: 0,
      by: 0,
      bw: 100,
      bh: 50,
      labels: const [],
      rooms: const [],
      categories: const [],
      items: const [],
      groupShifts: const {'Bay_Fort': Offset(5.0, 4.0)},
      roomGroups: const {'Bay_Fort_06': 'Bay_Fort'},
    );

    // Base map: Game_Map_Hornet Y-up -> canvas Y-down, no shift.
    expect(
      data.mapGameToCanvas(-392.5, 75.3),
      const Offset(-392.5, -75.3),
    );
    // Isolated DLC island: shift applied via explicit group.
    expect(
      data.mapGameToCanvas(-361.0, 67.0, group: 'Bay_Fort'),
      const Offset(-356.0, -71.0),
    );
    // Fallback lookup by GameMapScene room name.
    expect(
      data.mapGameToCanvas(-361.0, 67.0, room: 'Bay_Fort_06'),
      const Offset(-356.0, -71.0),
    );
  });
}
