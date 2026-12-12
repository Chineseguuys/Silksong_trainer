import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:silksong_trainer/theme.dart';

void main() {
  test('silk theme builds', () {
    final theme = buildSilkTheme();
    expect(theme.brightness, Brightness.dark);
  });
}
