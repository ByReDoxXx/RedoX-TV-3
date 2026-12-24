import 'package:flutter/material.dart';

import '../theme/redox_colors.dart';
import '../theme/redox_shapes.dart';
import 'artwork_fallback.dart';

/// Kanal logosu alanı: sade zeminde ortalanmış logo karosu. Logo adresi yoksa
/// veya yüklenemezse baş harfli yer tutucu (ArtworkFallback) çizilir. Program
/// görseli değildir: kartlarda kanal kimliği öne çıksın diye.
class ChannelLogo extends StatelessWidget {
  const ChannelLogo({super.key, required this.name, this.logoUrl, this.size = 0.5, this.alignment = Alignment.center});

  final String name;
  final String? logoUrl;

  /// Karonun kenarı, alanın kısa kenarına oranla. 1: karo alanı doldurur;
  /// logo yine [_inset] kadar içeride durur.
  final double size;

  /// Karonun alandaki yeri.
  final Alignment alignment;

  /// Alanı dolduran karoda logonun kenar payı. Bu alanlar yuvarlak köşeli
  /// kırpılır: pay yokken geniş logolar sağdan soldan kesik görünüyordu.
  static const _inset = 0.1;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(RedoxRadius.md);
    Widget fallback() => ClipRRect(
      borderRadius: radius,
      child: ArtworkFallback(name: name, initialsScale: 0.4),
    );
    return ColoredBox(
      color: RedoxRoles.surfaceContainerLow,
      child: LayoutBuilder(
        builder: (context, box) {
          final side = box.biggest.shortestSide * size;
          final inset = size < 1 ? 0.0 : side * _inset;
          final url = logoUrl;
          return Align(
            alignment: alignment,
            child: SizedBox.square(
              dimension: side,
              child: url == null
                  ? fallback()
                  : Image.network(
                      url,
                      fit: BoxFit.contain,
                      // Logo görünen boya küçültülerek çözülür: kaynak logolar
                      // 512–1024 px olabiliyor, onlarca kart zayıf TV belleğini
                      // ve işlemcisini yoruyordu.
                      cacheWidth: ((side - 2 * inset) * MediaQuery.devicePixelRatioOf(context)).ceil().clamp(1, 1024),
                      // Pay yalnız logoya: baş harfli yer tutucu karoyu doldurur.
                      // Zemini dolu logolar karonun içinde sert köşeli durmasın.
                      frameBuilder: (_, child, _, _) => inset == 0
                          ? child
                          : Padding(
                              padding: EdgeInsets.all(inset),
                              child: ClipRRect(borderRadius: BorderRadius.circular(RedoxRadius.xs), child: child),
                            ),
                      errorBuilder: (_, _, _) => fallback(),
                    ),
            ),
          );
        },
      ),
    );
  }
}
