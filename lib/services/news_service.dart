import 'dart:convert';

import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:http/http.dart' as http;

class NewsArticle {
  final String title;
  final String description;
  final String source;
  final String url;
  final String? imageUrl;
  final DateTime? publishedAt;

  const NewsArticle({
    required this.title,
    required this.description,
    required this.source,
    required this.url,
    required this.imageUrl,
    required this.publishedAt,
  });

  factory NewsArticle.fromJson(Map<String, dynamic> json) {
    final source = json['source'];
    return NewsArticle(
      title: (json['title'] as String?)?.trim() ?? 'Tanpa judul',
      description: (json['description'] as String?)?.trim() ??
          (json['content'] as String?)?.trim() ??
          'Deskripsi belum tersedia.',
      source: source is Map<String, dynamic>
          ? (source['name'] as String?)?.trim() ?? 'Sumber berita'
          : 'Sumber berita',
      url: (json['url'] as String?)?.trim() ?? '',
      imageUrl: (json['urlToImage'] as String?)?.trim(),
      publishedAt: DateTime.tryParse((json['publishedAt'] as String?) ?? ''),
    );
  }
}

class NewsService {
  NewsService({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;

  static const _endpoint = 'https://newsapi.org/v2/everything';

  Future<List<NewsArticle>> fetchAgricultureNttNews() async {
    final apiKey = dotenv.env['NEWS_API'] ?? dotenv.env['NEWS_API_KEY'];
    if (apiKey == null || apiKey.trim().isEmpty) {
      throw const NewsServiceException(
        'NEWS_API belum ditemukan di api.env.',
      );
    }

    final uri = Uri.parse(_endpoint).replace(
      queryParameters: {
        'q':
            '(pertanian OR petani OR pangan OR padi OR sawah OR jagung) AND (NTT OR "Nusa Tenggara Timur" OR Kupang OR Flores OR Sumba OR Timor)',
        'searchIn': 'title,description,content',
        'sortBy': 'publishedAt',
        'pageSize': '12',
        'apiKey': apiKey.trim(),
      },
    );

    final response = await _client.get(uri);
    if (response.statusCode != 200) {
      throw NewsServiceException(
        'Gagal mengambil berita. Kode ${response.statusCode}.',
      );
    }

    final body = jsonDecode(response.body);
    if (body is! Map<String, dynamic>) {
      throw const NewsServiceException('Format berita tidak dikenali.');
    }

    if (body['status'] != 'ok') {
      throw NewsServiceException(
        (body['message'] as String?) ?? 'NewsAPI mengembalikan error.',
      );
    }

    final articles = body['articles'];
    if (articles is! List) return const [];

    return articles
        .whereType<Map<String, dynamic>>()
        .map(NewsArticle.fromJson)
        .where((article) => article.title.isNotEmpty && article.url.isNotEmpty)
        .toList();
  }
}

class NewsServiceException implements Exception {
  final String message;

  const NewsServiceException(this.message);

  @override
  String toString() => message;
}
