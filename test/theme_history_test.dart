import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:piggy_log/main.dart';
import 'package:piggy_log/piggy_repository.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _ThemeFakeRepository implements PiggyRepository {
  @override
  Future<Map<String, dynamic>> createConversion(
    Map<String, Object?> conversion,
  ) async => {};

  @override
  Future<Map<String, dynamic>> createEntry(Map<String, Object?> entry) async =>
      {};

  @override
  Future<void> deleteEntry(int id) async {}

  @override
  Future<String> exportBackupJson() async => '{}';

  @override
  Future<List<Map<String, dynamic>>> loadEntries() async => [];

  @override
  Future<Map<String, dynamic>> loadPrices() async => {};

  @override
  Future<Map<String, dynamic>> loadSummary() async => {
    'totalIdr': 0.0,
    'profitIdr': 0.0,
    'profitPercent': 0.0,
  };

  @override
  Future<Map<String, dynamic>> refreshPrices() async => {};

  @override
  Future<void> restoreBackupJson(String jsonString) async {}
}

void main() {
  testWidgets('Dark theme toggle persists across rebuilds', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(PiggyLogApp(repository: _ThemeFakeRepository()));
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(Icons.settings_outlined));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('dark-theme-switch')));
    await tester.pumpAndSettle();

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('piggylog.theme_mode'), 'dark');
  });
}
