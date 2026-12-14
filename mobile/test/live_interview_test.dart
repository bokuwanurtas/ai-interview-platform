import 'package:flutter_test/flutter_test.dart';
import 'package:hr_project/live_interview.dart';

void main() {
  test('prefers installed Russian speech over network and missing voices', () {
    final voices = [
      {'locale': 'ru-RU', 'name': 'ru-server', 'network_required': '1'},
      {
        'locale': 'ru-RU',
        'name': 'missing',
        'network_required': '0',
        'features': 'notInstalled',
      },
      {'locale': 'ru_RU', 'name': 'ru-local', 'network_required': '0'},
    ];
    expect(installedVoice(voices, 'ru-RU')?['name'], 'ru-local');
    expect(installedVoice(voices, 'kk-KZ'), isNull);
  });
  test('parses questions and final feedback', () {
    for (final done in [false, true]) {
      final reply = LocalReply.parse({'text': ' Сәлем ', 'finished': done});
      expect(reply.text, 'Сәлем');
      expect(reply.finished, done);
    }
  });

  test('rejects empty or incomplete replies', () {
    for (final data in [
      {'text': ' ', 'finished': false},
      {'text': 'Hello'},
    ]) {
      expect(() => LocalReply.parse(data), throwsA(isA<LiveApiException>()));
    }
  });
}
