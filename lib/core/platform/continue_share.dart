import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../content/watch_progress.dart';

/// "İzlemeye devam et" rafını TV ana ekranına verir (Lumina TV). Android'de
/// `ContinueProvider` saklar ve yalnız o uygulamaya okutur. Yayın adresi
/// verilmez: ana ekran kaydı [idOf] ile geri açar (`redoxtv://devam/<kimlik>`).
abstract final class ContinueShare {
  static const limit = 8;
  static const _channel = MethodChannel('redox/devam');

  /// Adresin kısa ve sabit kimliği (FNV-1a, 64 bit).
  static String idOf(String url) {
    var h = 0xcbf29ce484222325;
    for (final b in utf8.encode(url)) {
      h = (h ^ b) * 0x100000001b3;
    }
    return (h >>> 32).toRadixString(16).padLeft(8, '0') + (h & 0xffffffff).toRadixString(16).padLeft(8, '0');
  }

  /// Ana ekranın okuduğu JSON. [blocked]: kilitli kayıtlar verilmez.
  static String encode(Iterable<ProgressEntry> recent, {bool Function(ProgressEntry)? blocked}) => jsonEncode([
    for (final e in recent.where((e) => !(blocked?.call(e) ?? false)).take(limit))
      {
        'id': idOf(e.url),
        'ad': e.episode?.series ?? e.title,
        'alt': switch (e.episode) {
          final ep? when e.finished => 'S${ep.season} B${ep.episode} bitti, sıradaki bölüm',
          final ep? => 'S${ep.season} B${ep.episode} · ${e.remaining}',
          null => e.remaining,
        },
        'oran': e.finished ? 0 : (e.fraction * 1000).round() / 1000,
        'an': e.at.millisecondsSinceEpoch,
        'afis': ?e.poster,
      },
  ]);

  static Future<void> publish(String json) async {
    try {
      await _channel.invokeMethod<void>('yaz', json);
    } on MissingPluginException {
      // Masaüstü, testler.
    } on PlatformException catch (e) {
      debugPrint('devam rafı verilemedi: $e');
    }
  }
}
