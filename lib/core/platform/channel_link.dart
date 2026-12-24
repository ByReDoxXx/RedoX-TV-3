import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../content/live_channel.dart';
import '../content/watch_progress.dart';
import 'continue_share.dart';

/// Başka uygulamadan açma (TV ana ekranı): kanal `redoxtv://kanal/12?ad=TV8`,
/// yarım kalan film/dizi `redoxtv://devam/<kimlik>` ([ContinueShare.idOf]).
/// Android'de MainActivity'deki `redox/kanal` kanalı; olmadığı yerde (masaüstü,
/// testler) etkisizdir.
@immutable
class ChannelLink {
  const ChannelLink({this.number, this.name, this.resumeId, this.only = false});

  final int? number;
  final String? name;

  /// Yarım kalan kaydın kimliği; doluysa kanal değildir.
  final String? resumeId;

  /// `tek=1` (ana ekranın çocuk modu): yalnız bu kanal oynar, oynatıcıdan
  /// çıkınca uygulama arka plana geçer.
  final bool only;

  /// Açılmayı bekleyen bağlantı; kabuk (RootShell) açar ve boşaltır.
  static final pending = ValueNotifier<ChannelLink?>(null);

  static const _channel = MethodChannel('redox/kanal');

  static ChannelLink? parse(String? url) {
    final uri = url == null ? null : Uri.tryParse(url);
    if (uri == null || uri.scheme != 'redoxtv') return null;
    if (uri.host == 'devam') {
      final id = uri.pathSegments.firstOrNull ?? '';
      return id.isEmpty ? null : ChannelLink(resumeId: id);
    }
    if (uri.host != 'kanal') return null;
    final number = int.tryParse(uri.pathSegments.firstOrNull ?? '');
    final name = uri.queryParameters['ad']?.trim() ?? '';
    if (number == null && name.isEmpty) return null;
    return ChannelLink(number: number, name: name.isEmpty ? null : name, only: uri.queryParameters['tek'] == '1');
  }

  /// Uygulamayı açan bağlantıyı alır, sonra gelenleri dinler.
  static Future<void> listen() async {
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'ac') pending.value = parse(call.arguments as String?);
    });
    try {
      pending.value = parse(await _channel.invokeMethod<String>('al'));
    } on MissingPluginException {
      // Masaüstü, testler.
    } on PlatformException {
      // Bağlantısız açılış.
    }
  }

  /// Ana ekrana döner. `SystemNavigator.pop` gibi kapatmaz: motor yıkılırken
  /// hâlâ yayın açmaya çalışan mpv uygulamayı çökertiyordu.
  static Future<void> leave() async {
    try {
      await _channel.invokeMethod<bool>('arka');
    } on MissingPluginException {
      // Masaüstü, testler.
    }
  }

  /// Yarım kalan kayıt; artık yoksa null.
  ProgressEntry? findProgress(Iterable<ProgressEntry> recent) =>
      recent.where((e) => ContinueShare.idOf(e.url) == resumeId).firstOrNull;

  /// Önce ad (numaralar liste güncellenince kayabilir), sonra numara.
  LiveChannel? find(Iterable<LiveChannel> channels) {
    final wanted = name?.toLowerCase();
    return channels.where((c) => c.name.toLowerCase() == wanted).firstOrNull ??
        channels.where((c) => c.number == number).firstOrNull;
  }
}
