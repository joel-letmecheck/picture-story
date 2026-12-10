import 'dart:convert';
import 'package:http/http.dart' as http;

/// Thin REST client for the Picture Story API.
/// Base URL: --dart-define API_URL=... (defaults to the dev deployment).
class Api {
  static const String baseUrl = String.fromEnvironment(
    'API_URL',
    defaultValue:
        'https://qbq991b72c.execute-api.ap-south-1.amazonaws.com',
  );

  static Future<Map<String, dynamic>> _get(String path,
      [Map<String, String>? qs]) async {
    final uri = Uri.parse('$baseUrl$path').replace(queryParameters: qs);
    final res = await http.get(uri);
    if (res.statusCode != 200) {
      throw ApiException(res.statusCode, res.body);
    }
    return jsonDecode(res.body) as Map<String, dynamic>;
  }

  static Future<List<Category>> categories() async {
    final data = await _get('/categories');
    return (data['categories'] as List)
        .map((c) => Category.fromJson(c))
        .toList();
  }

  static Future<PaintingPage> paintings({String? category}) async {
    final data = await _get('/paintings', {
      if (category != null) 'category': category,
    });
    return PaintingPage.fromJson(data);
  }

  static Future<Painting> painting(String id) async {
    final data = await _get('/paintings/$id');
    return Painting.fromJson(data);
  }
}

class ApiException implements Exception {
  final int status;
  final String body;
  ApiException(this.status, this.body);
  @override
  String toString() => 'API $status: $body';
}

class Category {
  final String id;
  final Map<String, String> name;
  Category({required this.id, required this.name});
  factory Category.fromJson(Map<String, dynamic> j) => Category(
        id: j['id'] as String,
        name: Map<String, String>.from(j['name'] ?? {}),
      );
  String label(String lang) =>
      name[lang] ?? name.values.firstOrNull ?? id;
}

class PaintingCardData {
  final String id;
  final Map<String, String> title;
  final String thumbUrl;
  final String cardUrl;
  final String defaultLang;
  PaintingCardData({
    required this.id,
    required this.title,
    required this.thumbUrl,
    required this.cardUrl,
    required this.defaultLang,
  });
  factory PaintingCardData.fromJson(Map<String, dynamic> j) =>
      PaintingCardData(
        id: j['id'] as String,
        title: Map<String, String>.from(j['title'] ?? {}),
        thumbUrl: j['images']['thumb'] as String,
        cardUrl: j['images']['card'] as String,
        defaultLang: j['defaultLang'] as String? ?? 'en',
      );
}

class PaintingPage {
  final List<PaintingCardData> paintings;
  final String? nextCursor;
  PaintingPage({required this.paintings, this.nextCursor});
  factory PaintingPage.fromJson(Map<String, dynamic> j) => PaintingPage(
        paintings: (j['paintings'] as List)
            .map((p) => PaintingCardData.fromJson(p))
            .toList(),
        nextCursor: j['nextCursor'] as String?,
      );
}

class AudioTrack {
  final String lang;
  final String url;
  final int? durationSec;
  final String? narrator;
  AudioTrack({required this.lang, required this.url, this.durationSec, this.narrator});
  factory AudioTrack.fromJson(Map<String, dynamic> j) => AudioTrack(
        lang: j['lang'] as String,
        url: j['url'] as String,
        durationSec: j['durationSec'] as int?,
        narrator: j['narrator'] as String?,
      );
}

class Painting {
  final String id;
  final Map<String, String> title;
  final Map<String, String> description;
  final List<String> categories;
  final String defaultLang;
  final String largeUrl;
  final List<AudioTrack> audio;
  Painting({
    required this.id,
    required this.title,
    required this.description,
    required this.categories,
    required this.defaultLang,
    required this.largeUrl,
    required this.audio,
  });
  factory Painting.fromJson(Map<String, dynamic> j) => Painting(
        id: j['id'] as String,
        title: Map<String, String>.from(j['title'] ?? {}),
        description: Map<String, String>.from(j['description'] ?? {}),
        categories: List<String>.from(j['categories'] ?? []),
        defaultLang: j['defaultLang'] as String? ?? 'en',
        largeUrl: j['images']['large'] as String,
        audio: (j['audio'] as List)
            .map((a) => AudioTrack.fromJson(a))
            .toList(),
      );

  /// Fallback chain: requested lang -> default -> first available.
  String text(Map<String, String> map, String lang) =>
      map[lang] ?? map[defaultLang] ?? map.values.firstOrNull ?? '';
  AudioTrack? trackFor(String lang) => audio.firstWhere(
        (t) => t.lang == lang,
        orElse: () =>
            audio.firstWhere((t) => t.lang == defaultLang, orElse: () => audio.first),
      );
}
