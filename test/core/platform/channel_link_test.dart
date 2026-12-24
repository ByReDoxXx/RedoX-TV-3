import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:redox_tv/core/content/live_channel.dart';
import 'package:redox_tv/core/content/watch_progress.dart';
import 'package:redox_tv/core/platform/channel_link.dart';
import 'package:redox_tv/core/platform/continue_share.dart';

void main() {
  const channels = [
    LiveChannel(name: 'TRT 1', number: 1, category: 'Ulusal'),
    LiveChannel(name: 'TV8', number: 12, category: 'Ulusal'),
  ];

  test('bağlantı okunur; başka şema ve boş bağlantı yok sayılır', () {
    final link = ChannelLink.parse('redoxtv://kanal/12?ad=Kanal%20D')!;
    expect(link.number, 12);
    expect(link.name, 'Kanal D');
    expect(ChannelLink.parse('redoxtv://kanal/'), isNull);
    expect(ChannelLink.parse('redoxtv://baska/12'), isNull);
    expect(ChannelLink.parse('https://kanal/12'), isNull);
    expect(ChannelLink.parse(null), isNull);
  });

  test('tek=1 yalnız o kanalı ister; yarım kalan kayıt kimliğiyle bulunur', () {
    expect(ChannelLink.parse('redoxtv://kanal/5?ad=TRT&tek=1')!.only, isTrue);
    expect(ChannelLink.parse('redoxtv://kanal/5?ad=TRT')!.only, isFalse);
    expect(ChannelLink.parse('redoxtv://devam/'), isNull);

    ProgressEntry entry(String url, String title, {bool series = false, int minutes = 30}) => ProgressEntry(
      url: url,
      title: title,
      series: series,
      position: Duration(minutes: minutes),
      duration: const Duration(minutes: 60),
      at: DateTime(2026, 12, 24),
    );
    final film = entry('http://x/film.mp4', 'Film');
    final episode = entry('http://x/dizi.mp4', 'Adanalı S02E03', series: true, minutes: 59);
    final link = ChannelLink.parse('redoxtv://devam/${ContinueShare.idOf(film.url)}')!;
    expect(link.findProgress([episode, film]), same(film));
    expect(link.findProgress([episode]), isNull);

    final json = ContinueShare.encode([film, episode, entry('http://x/kilitli', 'Kilitli')], blocked: (e) => e.title == 'Kilitli');
    final shared = jsonDecode(json) as List;
    expect(json, isNot(contains('http://')));
    expect(shared, hasLength(2));
    expect(shared.first, containsPair('alt', '30 dk kaldı'));
    expect(shared.first, containsPair('oran', 0.5));
    expect(shared.last, containsPair('ad', 'Adanalı'));
    expect(shared.last, containsPair('alt', 'S2 B3 bitti, sıradaki bölüm'));
  });

  test('önce ad, yoksa numara', () {
    expect(const ChannelLink(number: 1, name: 'tv8').find(channels)?.number, 12);
    expect(const ChannelLink(number: 1, name: 'Yok').find(channels)?.number, 1);
    expect(const ChannelLink(number: 99).find(channels), isNull);
  });
}
