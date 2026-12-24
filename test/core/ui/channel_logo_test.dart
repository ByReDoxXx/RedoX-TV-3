import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:redox_tv/core/theme/redox_shapes.dart';
import 'package:redox_tv/core/theme/redox_theme.dart';
import 'package:redox_tv/core/ui/artwork_fallback.dart';
import 'package:redox_tv/core/ui/channel_logo.dart';

import '../../support/render.dart';

/// Ağ yerine diskteki dosyayı veren istemci; `yok` adresi 404 döner.
class _Files extends Fake implements HttpClient {
  @override
  set autoUncompress(bool value) {}

  @override
  Future<HttpClientRequest> getUrl(Uri url) async => _Request(url);
}

class _Request extends Fake implements HttpClientRequest {
  _Request(this.url);
  final Uri url;

  @override
  HttpHeaders get headers => _Headers();

  @override
  Future<HttpClientResponse> close() async => _Response(url);
}

class _Headers extends Fake implements HttpHeaders {
  @override
  void add(String name, Object value, {bool preserveHeaderCase = false}) {}
}

class _Response extends Stream<List<int>> with Fake implements HttpClientResponse {
  _Response(this.url);
  final Uri url;
  late final List<int> _bytes = url.host == 'yok' ? const [] : File(url.queryParameters['f']!).readAsBytesSync();

  @override
  int get statusCode => url.host == 'yok' ? HttpStatus.notFound : HttpStatus.ok;

  @override
  int get contentLength => _bytes.length;

  @override
  HttpClientResponseCompressionState get compressionState => HttpClientResponseCompressionState.notCompressed;

  @override
  Future<E> drain<E>([E? futureValue]) async => futureValue as E;

  @override
  StreamSubscription<List<int>> listen(
    void Function(List<int> event)? onData, {
    Function? onError,
    void Function()? onDone,
    bool? cancelOnError,
  }) => Stream<List<int>>.value(_bytes).listen(onData, onError: onError, onDone: onDone, cancelOnError: cancelOnError);
}

Widget _tile(String url, double side, double radius) => ClipRRect(
  borderRadius: BorderRadius.circular(radius),
  child: SizedBox.square(
    dimension: side,
    child: ChannelLogo(name: 'Deneme', logoUrl: url, size: 1),
  ),
);

Future<void> _load(WidgetTester tester) async {
  for (var i = 0; i < 5; i++) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 60)));
    await tester.pump();
  }
}

/// REDOX_SNAPSHOT=1 ve REDOX_LOGOS=<klasör>: gerçek logolar karoda,
/// build/logo/karolar.png.
void main() {
  setUp(() {
    imageCache.clear();
    debugNetworkImageHttpClientProvider = _Files.new;
  });
  tearDown(() => debugNetworkImageHttpClientProvider = null);

  // Uygulamadaki karolar: kanal kartı, çizelge, oynatıcı, dokunmatik, radyo.
  for (final (side, radius) in [
    (40.0, RedoxRadius.md),
    (28.0, RedoxRadius.sm),
    (56.0, RedoxRadius.md),
    (32.0, RedoxRadius.sm),
    (52.0, RedoxRadius.md),
  ]) {
    testWidgets('$side dp karoda logonun köşesi bile kırpılmaz', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: RedoxTheme.dark(),
          home: Center(child: _tile('http://logo/?f=assets/brand/redox-mark.png', side, radius)),
        ),
      );
      await _load(tester);
      expect(find.byType(ArtworkFallback), findsNothing);

      final tile = RRect.fromRectAndRadius(tester.getRect(find.byType(ChannelLogo)), Radius.circular(radius));
      final logo = tester.getRect(find.byType(RawImage));
      expect(logo.width, greaterThan(side * 0.7), reason: 'logo okunacak kadar büyük kalır');
      for (final p in [logo.topLeft, logo.topRight - const Offset(.01, 0), logo.bottomLeft - const Offset(0, .01)]) {
        expect(tile.contains(p), isTrue, reason: '$p karonun dışında');
      }
      expect(logo.left - tile.left, greaterThan(side * 0.09));
      expect(tile.right - logo.right, greaterThan(side * 0.09));
      debugNetworkImageHttpClientProvider = null;
    });
  }

  testWidgets('logo açılmazsa yer tutucu karoyu doldurur', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: RedoxTheme.dark(),
        home: Center(child: _tile('http://yok/', 40, RedoxRadius.md)),
      ),
    );
    await _load(tester);
    expect(tester.getSize(find.byType(ArtworkFallback)), const Size.square(40));
    debugNetworkImageHttpClientProvider = null;
  });

  final logos = Platform.environment['REDOX_LOGOS'];
  testWidgets('gerçek logolar karoda', skip: logos == null, (tester) async {
    final files = Directory(logos!).listSync().whereType<File>().take(60).toList();
    tester.view.physicalSize = const Size(1240, 760);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    final key = GlobalKey();
    await tester.pumpWidget(
      MaterialApp(
        theme: RedoxTheme.dark(),
        home: RepaintBoundary(
          key: key,
          child: Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final f in files) _tile(Uri.http('logo', '/', {'f': f.path}).toString(), 56, RedoxRadius.md),
            ],
          ),
        ),
      ),
    );
    await _load(tester);
    await maybeSnapshot(tester, key, 'build/logo/karolar.png', pixelRatio: 3);
    debugNetworkImageHttpClientProvider = null;
  });
}
