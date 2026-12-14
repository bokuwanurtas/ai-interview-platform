import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:file_selector/file_selector.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart' show MethodChannel;
import 'package:xml/xml.dart';

Future<String> extractCv(String name, Uint8List bytes) async {
  if (bytes.length > 5 * 1024 * 1024) throw const FormatException();
  final ext = name.split('.').last.toLowerCase();
  if (ext == 'txt') return utf8.decode(bytes);
  if (ext == 'docx') {
    final archive = ZipDecoder().decodeBytes(bytes);
    final file = archive.findFile('word/document.xml');
    if (file == null || file.size > 2000000 || file.size <= 0) {
      throw const FormatException();
    }
    final xml = utf8.decode(file.content);
    if (xml.contains('<!DOCTYPE')) throw const FormatException();
    final document = XmlDocument.parse(xml);
    return document
        .findAllElements('w:p')
        .map((p) => p.findAllElements('w:t').map((t) => t.innerText).join())
        .join('\n');
  }
  if (ext != 'pdf' ||
      !latin1.decode(bytes.take(5).toList()).startsWith('%PDF-')) {
    throw const FormatException();
  }
  final text = await const MethodChannel('interview/pdf')
      .invokeMethod<String>('extract', bytes);
  if (text == null || text.trim().isEmpty) throw const FormatException();
  return text;
}

typedef Profile = Map<String, String>;
typedef ProfileRequest = Future<Profile> Function(String method, Profile? body);

class CvEditor extends StatefulWidget {
  const CvEditor({super.key, required this.initial, required this.request});
  final Profile initial;
  final ProfileRequest request;

  @override
  State<CvEditor> createState() => _CvEditorState();
}

class _CvEditorState extends State<CvEditor> {
  static const labels = {
    'experience': 'Опыт работы',
    'projects': 'Проекты и личный вклад',
    'skills': 'Навыки',
    'education': 'Образование',
  };
  final raw = TextEditingController();
  late final fields = {
    for (final key in labels.keys)
      key: TextEditingController(text: widget.initial[key]),
  };
  Profile get current => fields.map((key, c) => MapEntry(key, c.text.trim()));
  bool busy = false;
  String? notice;

  @override
  void dispose() {
    raw.dispose();
    for (final c in fields.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> run(String action) async {
    if (busy) return;
    setState(() {
      busy = true;
      notice = null;
    });
    try {
      if (action == 'file') {
        final file = await openFile(
          acceptedTypeGroups: [
            const XTypeGroup(
              label: 'CV',
              extensions: ['pdf', 'docx', 'txt'],
              uniformTypeIdentifiers: [
                'com.adobe.pdf',
                'org.openxmlformats.wordprocessingml.document',
                'public.plain-text',
              ],
            ),
          ],
        );
        if (file == null || !mounted) return;
        if (await file.length() > 5 * 1024 * 1024) {
          throw const FormatException();
        }
        final text = (await extractCv(
          file.name,
          await file.readAsBytes(),
        )).trim();
        if (text.isEmpty) throw const FormatException();
        if (!mounted) return;
        raw.text = String.fromCharCodes(text.runes.take(8000));
        notice = text.length > 8000
            ? 'Показано начало документа. Сократите текст до 8000 символов.'
            : 'Проверьте текст и удалите контактные данные.';
        return;
      }
      if (action == 'POST' &&
          (raw.text.trim().isEmpty || raw.text.length > 8000)) {
        notice = 'Добавьте от 1 до 8000 символов.';
        return;
      }
      if (action == 'PUT' && current.values.every((s) => s.isEmpty)) {
        notice = 'Сначала заполните профиль.';
        return;
      }
      final data = await widget.request(
        action,
        action == 'POST'
            ? {'text': raw.text.trim()}
            : action == 'PUT'
            ? current
            : null,
      );
      if (!mounted) return;
      if (action == 'DELETE') {
        Navigator.pop(context, <String, String>{});
        return;
      }
      if (action == 'PUT') {
        notice = 'Профиль сохранён в вашем аккаунте.';
        return;
      }
      if (data.values.every((s) => s.isEmpty)) {
        notice = action == 'GET'
            ? 'Нет сохранённого профиля.'
            : 'Не удалось выделить факты. Заполните поля вручную.';
        return;
      }
      for (final key in fields.keys) {
        fields[key]!.text = data[key] ?? '';
      }
      notice = 'Проверьте и исправьте факты в полях ниже.';
    } on FormatException {
      notice = 'Нужен текстовый PDF до 20 страниц (Android 15+ или iOS), DOCX или TXT до 5 МБ. Можно вставить текст вручную.';
    } catch (e) {
      notice = action == 'file'
          ? 'Не удалось открыть файл. Вставьте текст вручную.'
          : e.toString();
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Резюме для практики')),
    body: SafeArea(
      child: ListView(
        padding: const EdgeInsets.all(18),
        children: [
          const Text(
            'Для демо используйте вымышленное резюме без контактов. Файл остаётся на устройстве. Кнопка «Разобрать» передаст текст локальной модели.',
          ),
          Wrap(
            spacing: 8,
            children: [
              OutlinedButton.icon(
                onPressed: busy ? null : () => run('file'),
                icon: const Icon(Icons.attach_file),
                label: const Text('PDF, DOCX, TXT'),
              ),
              TextButton(
                onPressed: busy ? null : () => run('GET'),
                child: const Text('Загрузить профиль'),
              ),
            ],
          ),
          TextField(
            controller: raw,
            enabled: !busy,
            minLines: 3,
            maxLines: 6,
            maxLength: 8000,
            decoration: const InputDecoration(labelText: 'Текст резюме'),
          ),
          FilledButton.tonal(
            onPressed: busy ? null : () => run('POST'),
            child: const Text('Разобрать'),
          ),
          if (busy) const LinearProgressIndicator(),
          if (notice != null)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Text(notice!),
            ),
          const SizedBox(height: 12),
          const Text(
            'Проверьте факты',
            style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
          ),
          const Text(
            'Можно заполнить вручную. В интервью попадут только эти четыре поля.',
          ),
          for (final key in fields.keys)
            TextField(
              controller: fields[key],
              enabled: !busy,
              maxLength: 600,
              maxLines: 4,
              minLines: 1,
              decoration: InputDecoration(labelText: labels[key]),
            ),
          FilledButton(
            onPressed: busy ? null : () => Navigator.pop(context, current),
            child: const Text('Использовать в интервью'),
          ),
          TextButton(
            onPressed: busy ? null : () => run('PUT'),
            child: const Text('Сохранить профиль в аккаунте'),
          ),
          TextButton(
            onPressed: busy
                ? null
                : () async {
                    final ok = await showDialog<bool>(
                      context: context,
                      builder: (c) => AlertDialog(
                        title: const Text('Удалить сохранённый профиль?'),
                        actions: [
                          TextButton(
                            onPressed: () => Navigator.pop(c, false),
                            child: const Text('Отмена'),
                          ),
                          TextButton(
                            onPressed: () => Navigator.pop(c, true),
                            child: const Text('Удалить'),
                          ),
                        ],
                      ),
                    );
                    if (ok == true && mounted) await run('DELETE');
                  },
            child: const Text('Удалить профиль из аккаунта'),
          ),
        ],
      ),
    ),
  );
}
