import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:flutter_application_1/main.dart';

void main() {
  test('PustakooApp merupakan widget aplikasi', () {
    expect(const PustakooApp(), isA<StatelessWidget>());
  });
}