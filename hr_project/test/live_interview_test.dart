import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:hr_project/live_interview.dart';

void main() {
  test('decodes Gemini Live JSON text frames', () {
    expect(decodeLiveServerMessage('{"setupComplete":{}}'), {
      'setupComplete': <String, dynamic>{},
    });
  });

  test('decodes Gemini Live binary JSON frames', () {
    final frame = utf8.encode('{"setupComplete":{}}');

    expect(decodeLiveServerMessage(frame), {
      'setupComplete': <String, dynamic>{},
    });
  });

  test('rejects invalid server message frames', () {
    expect(() => decodeLiveServerMessage([0xff]), throwsFormatException);
    expect(() => decodeLiveServerMessage('[]'), throwsFormatException);
  });
}
