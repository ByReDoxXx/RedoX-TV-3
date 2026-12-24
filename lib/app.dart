import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'core/layout/form_factor.dart';
import 'core/layout/mouse_mode.dart';
import 'core/navigation/destinations.dart';
import 'core/theme/redox_theme.dart';
import 'core/content/app_settings.dart';
import 'core/content/content_locks.dart';
import 'core/content/profiles.dart';
import 'core/content/favorites.dart';
import 'core/content/user_sources.dart';
import 'core/content/watch_history.dart';
import 'core/content/watch_progress.dart';
import 'core/playback/frame_grabber.dart';
import 'core/playback/radio_controller.dart';
import 'core/playback/stream_probe.dart';
import 'core/platform/channel_link.dart';
import 'core/platform/system_text_input.dart';
import 'core/remote/remote_host.dart';
import 'features/home/home_content.dart';
import 'features/profiles/profile_picker_page.dart';
import 'features/remote/pairing_overlay.dart';
import 'features/remote/remote_text_dialog.dart';
import 'features/shell/root_shell.dart';
import 'features/tv/tv_content.dart';
import 'features/tv/tv_guide_controller.dart';

/// Açılış: "Kim izliyor?" (her açılışta). Profil seçilince kök kabuk o
/// profille kurulur; başlıktaki profil hapı seçim ekranına döner.
class RedoxApp extends StatefulWidget {
  const RedoxApp({
    super.key,
    required this.tv,
    this.profiles,
    this.history,
    this.progress,
    this.favorites,
    this.locks,
    this.sources,
    this.radio,
    this.frames,
    this.rank,
    this.remote,
    this.remoteHome,
  });

  /// Televizyon kanalları (gömülü M3U listesinden) ve yayın akışı; her
  /// dakika yenilenir (TvGuideController, main.dart).
  final ValueListenable<TvContent> tv;

  /// Profiller; null ise seçim ekranı yok, varsayılan profil (testler).
  final ProfileStore? profiles;

  /// Profilin izleme geçmişi (Anasayfa "Son izlenen kanallar").
  final WatchHistory Function(String profileId)? history;

  /// Profilin film/dizide kaldığı yerler.
  final WatchProgress Function(String profileId)? progress;

  /// Profilin favorileri (kanal ve radyo).
  final Favorites Function(String profileId)? favorites;

  /// Kilitli kanallar ve klasörler (cihaz başına, bütün profillerde).
  final ContentLocks? locks;

  /// Kullanıcının M3U listeleri (Kaynaklar; cihaz başına, profillerden bağımsız).
  final UserSources? sources;

  /// Radyo (uygulama boyunca tek).
  final RadioController? radio;

  /// Kanalların yayından alınan kareleri (Anasayfa kartları).
  final FrameStore? frames;

  /// Akış sıralayıcı (StreamProbe.rank).
  final StreamRanker? rank;

  /// TV: telefon kumandası sunucusu (eşleşme kodu her ekranın üstünde).
  final RemoteHost? remote;

  /// TV: kumandanın Ana sayfa tuşu.
  final Listenable? remoteHome;

  @override
  State<RedoxApp> createState() => _RedoxAppState();
}

class _RedoxAppState extends State<RedoxApp> {
  final _navigator = GlobalKey<NavigatorState>();

  /// İzleyen profil; null iken seçim ekranı. Ayarlar › Açılış'ta "Kim
  /// izliyor?" kapalıysa ya da uygulama kanal bağlantısıyla açıldıysa son
  /// profil doğrudan açılır.
  late Profile? _profile = AppSettings.instance.askProfile && ChannelLink.pending.value == null
      ? null
      : widget.profiles?.byId(widget.profiles?.lastId);

  /// Seçim ekranına profil hapından gelindiyse önceki profil (Geri ona döner).
  Profile? _previous;

  @override
  void initState() {
    super.initState();
    widget.tv.addListener(_prefetch);
    ChannelLink.pending.addListener(_onLink);
    // Telefon kumandası bağlıyken yazı telefondan (cihaz klavyesi açılmaz).
    if (widget.remote case final remote?) {
      SystemTextInput.phoneInput = (title, value, kind) {
        final context = _navigator.currentContext;
        if (remote.connected.value == 0 || context == null) return null;
        return RemoteTextDialog.show(context, title: title, value: value, secret: kind == TextKind.secret);
      };
    }
    WidgetsBinding.instance.addPostFrameCallback((_) => _prefetch());
  }

  @override
  void dispose() {
    widget.tv.removeListener(_prefetch);
    ChannelLink.pending.removeListener(_onLink);
    if (widget.remote != null) SystemTextInput.phoneInput = null;
    super.dispose();
  }

  /// Seçim ekranı dururken Anasayfa kanallarının kareleri alınır (kullanıcı
  /// isteği: profil seçilene kadar yüklenmiş olsun). Önce son profilin rafı,
  /// sonra diğer profillerinki.
  void _prefetch() {
    final store = widget.profiles, frames = widget.frames;
    if (store == null || frames == null || _profile != null) return;
    final tv = widget.tv.value;
    final last = store.byId(store.lastId);
    final order = [?last, ...store.profiles.where((p) => p != last)];
    final channels = {
      for (final p in order)
        ...HomeContent.from(
          channels: (p.kids ? tv.only(Profile.kidsCategory) : tv).channels,
          recent: widget.history?.call(p.id).value ?? const [],
          clock: RootShell.previewClock,
          kids: p.kids,
        ).channels,
    };
    frames.request(channels.toList());
  }

  void _select(Profile p) => setState(() {
    _profile = p;
    _previous = null;
  });

  /// Seçim ekranı dururken kanal bağlantısı geldi: son profille sürer.
  void _onLink() {
    final last = widget.profiles?.byId(widget.profiles?.lastId);
    if (ChannelLink.pending.value != null && _profile == null && last != null) _select(last);
  }

  void _switchProfile() {
    widget.frames?.pause();
    setState(() {
      _previous = _profile;
      _profile = null;
    });
    _prefetch();
  }

  Widget _home(BuildContext context) {
    final store = widget.profiles;
    final profile = _profile;
    if (store != null && profile == null) {
      return PopScope(
        canPop: _previous == null,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop && _previous != null) _select(_previous!);
        },
        child: ProfilePickerPage(store: store, onSelected: _select),
      );
    }
    return ValueListenableBuilder(
      valueListenable: widget.tv,
      builder: (context, tv, _) => RootShell(
        // Profil değişince kabuk baştan kurulur (bölüm, geçmiş dinleyicisi).
        key: ValueKey(profile?.id),
        tv: tv,
        profile: profile,
        history: widget.history?.call(profile?.id ?? ProfileStore.defaults.first.id),
        progress: widget.progress?.call(profile?.id ?? ProfileStore.defaults.first.id),
        favorites: widget.favorites?.call(profile?.id ?? ProfileStore.defaults.first.id),
        radio: widget.radio,
        locks: widget.locks,
        sources: widget.sources,
        frames: widget.frames,
        rank: widget.rank,
        profiles: store,
        onSwitchProfile: store == null ? null : _switchProfile,
        homeRequests: widget.remoteHome,
        remote: widget.remote,
        guide: switch (widget.tv) {
          final TvGuideController g => g,
          _ => null,
        },
        // Ayarlar › Açılış: profil seçilince açılan sayfa.
        initial: AppSettings.instance.startPage == StartPage.tv ? AppSection.tv : AppSection.home,
        openLastChannel: AppSettings.instance.startPage == StartPage.lastChannel,
      ),
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    // Yazı boyutu değişince bütün uygulama yeniden çizilir.
    listenable: Listenable.merge([AppSettings.instance, MouseMode.instance]),
    builder: (context, _) => _app(context),
  );

  Widget _app(BuildContext context) {
    return MaterialApp(
      title: 'RedoX TV',
      debugShowCheckedModeBanner: false,
      // Katlanabilir telefon açılıp kapanınca düzen değişir (FormFactor.forWindow).
      // Geçiş animasyonsuz: ara karede tablet düzeni telefon genişliğinde
      // çizilip taşıyordu (renkler değişmez, yalnız ölçüler).
      themeAnimationDuration: Duration.zero,
      theme: RedoxTheme.dark(
        formFactor: MouseMode.instance.apply(FormFactor.forWindow(FormFactor.current, MediaQuery.sizeOf(context))),
        oled: AppSettings.instance.oled,
      ),
      themeMode: ThemeMode.dark,
      builder: (context, child) {
        // Ayarlar › Görünüm › Yazı boyutu: bütün uygulamada.
        final scaled = MediaQuery(
          data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(AppSettings.instance.textSize.scale)),
          child: child!,
        );
        final remote = widget.remote;
        // Esc ve farenin geri tuşu Geri demektir (Windows/Linux'ta sistem Geri'si
        // yok). Oynatıcı ve arama kutusu Esc'i önce kendileri alır.
        return Focus(
          canRequestFocus: false,
          skipTraversal: true,
          onKeyEvent: (_, e) {
            if (e is! KeyDownEvent || e.logicalKey != LogicalKeyboardKey.escape) return KeyEventResult.ignored;
            unawaited(_navigator.currentState?.maybePop());
            return KeyEventResult.handled;
          },
          child: Listener(
            onPointerHover: MouseMode.instance.pointer,
            onPointerDown: (e) {
              MouseMode.instance.pointer(e);
              // TV'de sağ tık da Geri: fareyle gelen kullanıcının kumandası elinde olmayabilir.
              final right = FormFactor.current == FormFactor.tv && e.buttons & kSecondaryMouseButton != 0;
              if (right || e.buttons & kBackMouseButton != 0) unawaited(_navigator.currentState?.maybePop());
            },
            child: remote == null ? scaled : PairingOverlay(host: remote, child: scaled),
          ),
        );
      },
      navigatorKey: _navigator,
      home: Builder(builder: _home),
    );
  }
}
