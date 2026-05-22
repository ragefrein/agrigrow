import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:http/http.dart' as http;

class OpenAiService {
  OpenAiService({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;

  static const _endpoint = 'https://api.openai.com/v1/responses';
  static const _defaultModel = 'gpt-5.4-mini';

  late final String _apiKey;
  late final String _model;
  bool _isInitialized = false;

  void initialize() {
    if (_isInitialized) return;

    final apiKey = dotenv.env['OPENAI_API_KEY'];
    if (apiKey == null || apiKey.trim().isEmpty) {
      throw Exception('OPENAI_API_KEY tidak ditemukan di api.env');
    }

    _apiKey = apiKey.trim();
    _model = dotenv.env['OPENAI_MODEL']?.trim().isNotEmpty == true
        ? dotenv.env['OPENAI_MODEL']!.trim()
        : _defaultModel;
    _isInitialized = true;
  }

  Future<Map<String, dynamic>?> analyzeImage(File imageFile) async {
    if (!_isInitialized) initialize();

    try {
      final imageBytes = await imageFile.readAsBytes();
      final base64Image = base64Encode(imageBytes);

      final response = await _client.post(
        Uri.parse(_endpoint),
        headers: {
          'Authorization': 'Bearer $_apiKey',
          'Content-Type': 'application/json',
        },
        body: jsonEncode({
          'model': _model,
          'instructions':
              'Kamu adalah API vision pertanian. Balas hanya JSON sesuai schema. Jangan balas markdown atau teks tambahan.',
          'input': [
            {
              'role': 'user',
              'content': [
                {
                  'type': 'input_text',
                  'text': _prompt,
                },
                {
                  'type': 'input_image',
                  'image_url': 'data:image/jpeg;base64,$base64Image',
                  'detail': 'low',
                },
              ],
            },
          ],
          'max_output_tokens': 700,
          'text': {
            'format': {
              'type': 'json_schema',
              'name': 'plant_diagnosis',
              'strict': true,
              'schema': {
                'type': 'object',
                'additionalProperties': false,
                'required': [
                  'nama_tumbuhan',
                  'kondisi',
                  'penanganan',
                  'zat_aktif',
                  'rekomendasi_obat',
                ],
                'properties': {
                  'nama_tumbuhan': {
                    'type': 'string',
                    'description': 'Nama tanaman yang terlihat pada gambar.',
                  },
                  'kondisi': {
                    'type': 'string',
                    'description':
                        'Sehat, nama penyakit, atau hama yang paling mungkin.',
                  },
                  'penanganan': {
                    'type': 'string',
                    'description':
                        'Langkah penanganan singkat dan praktis dalam bahasa Indonesia.',
                  },
                  'zat_aktif': {
                    'type': 'string',
                    'description':
                        'Zat aktif yang direkomendasikan, atau tanda minus jika tidak perlu.',
                  },
                  'rekomendasi_obat': {
                    'type': 'array',
                    'description': 'Daftar maksimal lima produk/zat/opsi toko.',
                    'items': {'type': 'string'},
                  },
                },
              },
            },
          },
        }),
      );

      if (response.statusCode < 200 || response.statusCode >= 300) {
        debugPrint(
          'OpenAI API Error: ${response.statusCode} - ${response.body}',
        );
        return null;
      }

      final body = jsonDecode(response.body);
      final text = _extractOutputText(body);
      if (text == null || text.trim().isEmpty) return null;

      return _normalizeResult(jsonDecode(text) as Map<String, dynamic>);
    } catch (e) {
      debugPrint('OpenAI Service Error: $e');
      return null;
    }
  }

  String? _extractOutputText(dynamic body) {
    if (body is! Map<String, dynamic>) return null;

    final outputText = body['output_text'];
    if (outputText is String) return outputText;

    final output = body['output'];
    if (output is! List) return null;

    final parts = <String>[];
    for (final item in output.whereType<Map<String, dynamic>>()) {
      final content = item['content'];
      if (content is! List) continue;

      for (final part in content.whereType<Map<String, dynamic>>()) {
        final text = part['text'];
        if (text is String && text.isNotEmpty) {
          parts.add(text);
        }
      }
    }

    if (parts.isEmpty) return null;
    return parts.join('\n');
  }

  Map<String, dynamic> _normalizeResult(Map<String, dynamic> result) {
    final rekomendasi = result['rekomendasi_obat'];

    return {
      'nama_tumbuhan': _asCleanString(result['nama_tumbuhan'], 'Tanaman'),
      'kondisi': _asCleanString(
        result['kondisi'],
        'Perlu pemeriksaan lebih lanjut',
      ),
      'penanganan': _asCleanString(
        result['penanganan'],
        'Ulangi analisis dengan foto daun yang lebih jelas.',
      ),
      'zat_aktif': _asCleanString(result['zat_aktif'], '-'),
      'rekomendasi_obat': rekomendasi is List
          ? rekomendasi
              .map((item) => _asCleanString(item, ''))
              .where((item) => item.isNotEmpty)
              .take(5)
              .toList()
          : const <String>[],
    };
  }

  String _asCleanString(Object? value, String fallback) {
    final text = value?.toString().trim();
    if (text == null || text.isEmpty) return fallback;
    return text.replaceAll(RegExp(r'\s+'), ' ');
  }

  static const _prompt = '''
Analisis gambar daun atau tanaman ini.

Berikan diagnosis singkat dalam bahasa Indonesia:
- nama tanaman jika bisa dikenali
- kondisi tanaman: sehat, penyakit, atau hama
- cara penanganan praktis
- zat aktif yang relevan
- maksimal 5 rekomendasi obat/produk/zat yang bisa dicari di toko pertanian

Jika gambar kurang jelas, tetap isi semua field dengan diagnosis paling hati-hati.
''';
}
