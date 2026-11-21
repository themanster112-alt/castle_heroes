import 'dart:convert';
import 'dart:io';

import 'package:castle_heroes/online_service.dart';
import 'package:castle_heroes/race_game.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('the app and the catalog tool give the banks the same version', () {
    final banks = [
      for (final name in ['children_questions', 'adults_questions'])
        (jsonDecode(File('data/$name.json').readAsStringSync()) as List)
            .map((q) => RaceQuestion.fromJson(Map<String, dynamic>.from(q)))
            .toList()
          ..sort((a, b) => a.number.compareTo(b.number)),
    ];
    final ProcessResult tool;
    try {
      tool = Process.runSync('node', [
        'tools/publish_online_catalog.cjs',
        '--dry-run',
      ], runInShell: true);
    } on ProcessException {
      markTestSkipped('node is not installed');
      return;
    }
    expect(tool.exitCode, 0, reason: '${tool.stderr}');
    expect(
      '${tool.stdout}',
      contains('version ${OnlineService.versionOf(banks)}.'),
    );
  });
}
