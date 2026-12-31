import 'dart:convert';

import 'package:flutter/services.dart';

import '../domain/dictation/passage.dart';

class PassageRepository {
  const PassageRepository(this._bundle);

  final AssetBundle _bundle;

  Future<List<Passage>> load() async => parse(await _bundle.loadString('assets/passages/passages.json'));

  static List<Passage> parse(String source) =>
      [for (final json in jsonDecode(source) as List) Passage.fromJson(json as Map<String, dynamic>)];
}
