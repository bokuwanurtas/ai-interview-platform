import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hr_project/live_interview.dart';
import 'package:hr_project/practice_cv.dart';

void main() {
  test(
    'imports text and Word paragraphs without joining unrelated facts',
    () async {
      final archive = Archive()
        ..addFile(
          ArchiveFile.string(
            'word/document.xml',
            '<w:document xmlns:w="urn:word"><w:p><w:t>Java</w:t></w:p><w:p><w:t>Учёба</w:t></w:p></w:document>',
          ),
        );
      expect(
        await extractCv(
          'cv.docx',
          Uint8List.fromList(ZipEncoder().encode(archive)),
        ),
        'Java\nУчёба',
      );
      expect(await extractCv('cv.txt', utf8.encode('Қазақша')), 'Қазақша');
      await expectLater(
        extractCv('fake.pdf', Uint8List(3)),
        throwsFormatException,
      );
      await expectLater(
        extractCv('too-big.txt', Uint8List(5242881)),
        throwsFormatException,
      );
    },
  );

  test('simulation blocks suggestions and sends only approved fields and real answers', () async {
    const config = LiveInterviewConfig(
      industry: 'IT',
      profession: 'QA',
      jobDescription: 'testing',
      language: 'English',
      level: 'Junior',
      durationMinutes: 10,
      profile: {
        'skills': 'Java',
        'experience': '',
        'education': '',
        'projects': '',
      },
    );
    final history = [
      {'question': 'Q', 'answer': 'My own words'},
    ];
    final payload = LiveApi.practiceContext(config, history, 530);
    expect(payload['history'], history);
    expect(payload.containsKey('previous'), isFalse);
    await expectLater(
      LiveApi.suggest(config, history, 530, 'Q2', null),
      throwsA(isA<LiveApiException>()),
    );
  });
}
