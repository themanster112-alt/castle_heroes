import 'dart:convert';

import 'package:castle_heroes/race_game.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  List<Map<String, dynamic>> bank(int size, String tag) => [
    for (var i = 0; i < size; i++)
      {
        'id': '$i',
        'question': 'سؤال $tag $i',
        'options': ['أ$i', 'ب$i', 'ج$i'],
        'correctOptionIndex': 0,
        'level': 1,
        'category': 'ثقافة عامة',
      },
  ];

  test(
    'A bank downloads once, is kept, and is used without a connection',
    () async {
      SharedPreferences.setMockInitialValues({});
      final requests = <String>[];
      var file = 'children-aaa.json';
      var online = true;
      final client = MockClient((request) async {
        requests.add(request.url.path.split('/').last);
        if (!online) throw http.ClientException('offline');
        if (request.url.path.endsWith('manifest.json')) {
          return http.Response.bytes(
            utf8.encode(
              jsonEncode({'children': file, 'adults': 'adults-x.json'}),
            ),
            200,
          );
        }
        return http.Response.bytes(
          utf8.encode(jsonEncode(bank(120, request.url.path.split('/').last))),
          200,
        );
      });
      Future<QuestionBank> load() => http.runWithClient(() {
        QuestionRepository.resetSession();
        return const QuestionRepository().load(WarriorAge.child);
      }, () => client);

      // First start: the manifest, then the file.
      var loaded = await load();
      expect(loaded.offline, isFalse);
      expect(loaded.questions.length, 120);
      expect(requests, ['manifest.json', 'children-aaa.json']);

      // Next start, same file: only the manifest.
      requests.clear();
      loaded = await load();
      expect(requests, ['manifest.json']);
      expect(loaded.questions.first.text, contains('children-aaa.json'));

      // A new bank on the website: downloaded once.
      file = 'children-bbb.json';
      requests.clear();
      loaded = await load();
      expect(requests, ['manifest.json', 'children-bbb.json']);
      expect(loaded.questions.first.text, contains('children-bbb.json'));

      // No connection: the kept copy.
      online = false;
      loaded = await load();
      expect(loaded.offline, isFalse);
      expect(loaded.questions.first.text, contains('children-bbb.json'));

      // Never downloaded and no connection: the app's own bank.
      SharedPreferences.setMockInitialValues({});
      loaded = await load();
      expect(loaded.offline, isTrue);
      expect(loaded.questions.length, greaterThan(500));
    },
  );
}
