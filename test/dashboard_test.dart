import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:piggy_log/main.dart';
import 'package:piggy_log/piggy_repository.dart';

class _FakePiggyRepository implements PiggyRepository {
  @override
  Future<Map<String, dynamic>> createConversion(
    Map<String, Object?> conversion,
  ) async => {};

  @override
  Future<Map<String, dynamic>> createEntry(Map<String, Object?> entry) async =>
      {...entry, 'id': 1, 'costBasisIdr': 100000.0, 'kind': 'saving'};

  @override
  Future<void> deleteEntry(int id) async {}

  @override
  Future<String> exportBackupJson() async => '{}';

  @override
  Future<List<Map<String, dynamic>>> loadEntries() async => [];

  @override
  Future<Map<String, dynamic>> loadPrices() async => {
    'idr': {'idrPerUnit': 1.0, 'source': 'fixed'},
    'usd': {'idrPerUnit': 16000.0, 'source': 'exchange-api'},
  };

  @override
  Future<Map<String, dynamic>> loadSummary() async => {
    'totalIdr': 0.0,
    'profitIdr': 0.0,
    'profitPercent': 0.0,
  };

  @override
  Future<Map<String, dynamic>> refreshPrices() => loadPrices();

  @override
  Future<void> restoreBackupJson(String jsonString) async {}
}

void main() {
  testWidgets('App launches directly to dashboard without login', (
    tester,
  ) async {
    await tester.pumpWidget(PiggyLogApp(repository: _FakePiggyRepository()));
    await tester.pumpAndSettle();

    expect(find.text('PiggyLog'), findsWidgets);
    expect(find.byType(SavingsPage), findsOneWidget);
  });

  testWidgets('Settings page shows backup and restore options without logout', (
    tester,
  ) async {
    await tester.pumpWidget(PiggyLogApp(repository: _FakePiggyRepository()));
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(Icons.settings_outlined));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('export-backup-tile')), findsOneWidget);
    expect(find.byKey(const ValueKey('restore-backup-tile')), findsOneWidget);
    expect(find.byKey(const ValueKey('logout-button')), findsNothing);
  });
}
