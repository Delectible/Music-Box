import 'dart:async';

import 'package:flutter/material.dart';

import 'core/backup.dart';
import 'core/downloads.dart';
import 'core/phone.dart';
import 'core/native.dart';
import 'core/library.dart';
import 'core/player.dart';
import 'core/playlists.dart';
import 'core/preview.dart';
import 'core/scope.dart';
import 'core/settings.dart';
import 'core/tag_fixer.dart';
import 'core/updater.dart';
import 'core/theme.dart';
import 'screens/settings_screen.dart' show restoreBackup;
import 'screens/get_music_screen.dart';
import 'screens/home_screen.dart';
import 'screens/library_view.dart';
import 'screens/now_playing.dart';
import 'widgets/art.dart';

class RoadieApp extends StatefulWidget {
  final Settings settings;
  final Library library;
  final Player player;
  final Playlists playlists;

  const RoadieApp({
    super.key,
    required this.settings,
    required this.library,
    required this.player,
    required this.playlists,
  });

  @override
  State<RoadieApp> createState() => _RoadieAppState();
}

class _RoadieAppState extends State<RoadieApp> {
  late final _accent = Accent(widget.settings, widget.player, widget.library);
  final _nav = GlobalKey<NavigatorState>();
  final _messenger = GlobalKey<ScaffoldMessengerState>();

  /// When a run of downloads finishes, say how it went, wherever you are.
  DownloadReport? _told;
  bool _toldSlow = false;
  void _report() {
    if (_downloads.slowHint && !_toldSlow) {
      _toldSlow = true;
      _messenger.currentState?.showSnackBar(
        SnackBar(
          persist: false,
          duration: const Duration(seconds: 4),
          content: Text(
            'The connection looks slow. Download 2 at a time instead of ${widget.settings.downloadThreads}?',
          ),
          action: SnackBarAction(
            label: 'Use 2',
            onPressed: () {
              widget.settings.downloadThreads = 2;
              _downloads.dismissSlowHint();
            },
          ),
        ),
      );
    }
    final r = _downloads.report;
    if (r == null || identical(r, _told)) return;
    _told = r;
    final bad = r.failed.length;
    _messenger.currentState?.showSnackBar(
      SnackBar(
        persist: false,
        duration: const Duration(seconds: 4),
        content: Text(
          'Downloads finished: ${r.saved.length + r.already.length} of ${r.total} saved'
          '${r.close.isNotEmpty ? ' · ${r.close.length} close matches to check' : ''}'
          '${bad > 0 ? ' · $bad didn\'t work' : ''}',
        ),
        action: SnackBarAction(
          label: 'See list',
          onPressed: () {
            final ctx = _nav.currentContext;
            if (ctx != null) openDownloads(ctx);
          },
        ),
      ),
    );
  }

  late final _downloads = Downloads(widget.settings, widget.library, widget.playlists);
  late final _fixer = TagFixer(widget.library);
  late final _preview = Preview(widget.player);

  int _warmed = -1;
  void _warm() {
    final id = widget.player.current?.albumId;
    final ctx = _nav.currentContext;
    if (id == null || id == _warmed || ctx == null) return;
    _warmed = id;
    unawaited(warmCover(ctx, id));
  }

  Route<void>? _player;

  BarsMode? _barsNow;
  void _bars() {
    final b = widget.settings.bars;
    if (b == _barsNow) return;
    _barsNow = b;
    unawaited(Native.immersive(b.index));
  }

  // Day & night theme: look at the clock every minute.
  Timer? _clock;
  bool _night = false;

  @override
  void initState() {
    super.initState();
    _night = widget.settings.isNight();
    _clock = Timer.periodic(const Duration(minutes: 1), (_) {
      final n = widget.settings.isNight();
      if (n != _night && mounted) setState(() => _night = n);
    });
    widget.player.addListener(_warm);
    _downloads.addListener(_report);
    widget.settings.addListener(_bars);
    _bars();
    // The GitHub APK looks for a newer build (does nothing elsewhere).
    unawaited(Updater.instance.start());
    // A fresh install with a backup in main storage (e.g. reinstalled to
    // change the signature): offer to put it back.
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!await Backup.offerOnStart()) return;
      final c = _nav.currentContext;
      if (c != null && c.mounted) await restoreBackup(c);
    });
    if (widget.settings.carBluetooth) unawaited(PhoneLink.instance.start());
    // Car Bluetooth mode hands over between the phone and Roadie: the phone
    // starting pauses Roadie; Roadie starting pauses the phone.
    var phoneWas = false, roadieWas = widget.player.playing;
    PhoneLink.instance.addListener(() {
      if (!widget.settings.carBluetooth) return;
      final now = PhoneLink.instance.current?.playing ?? false;
      if (now && !phoneWas && widget.player.playing) unawaited(widget.player.pause());
      phoneWas = now;
    });
    widget.player.addListener(() {
      final now = widget.player.playing;
      if (now && !roadieWas) PhoneLink.instance.roadieStarted();
      if (now &&
          !roadieWas &&
          widget.settings.carBluetooth &&
          (PhoneLink.instance.current?.playing ?? false)) {
        unawaited(PhoneLink.instance.pause());
      }
      roadieWas = now;
    });
    widget.settings.addListener(() {
      if (widget.settings.carBluetooth) unawaited(PhoneLink.instance.start());
    });
    PlayerSheet.opener = (_) {
      final nav = _nav.currentState;
      if (nav == null || widget.player.current == null) return;
      // Only ever one player: a second open (e.g. "open the player on
      // start" landing after it was opened by hand on a slow head unit)
      // stacked an identical copy under the first.
      final open = _player;
      if (open != null && open.isActive) {
        if (!open.isCurrent) nav.popUntil((r) => r == open);
        return;
      }
      final route = _player = nowPlayingRoute(widget.settings);
      unawaited(
        nav.push(route).whenComplete(() {
          if (_player == route) _player = null;
        }),
      );
    };
  }

  @override
  void dispose() {
    _clock?.cancel();
    widget.player.removeListener(_warm);
    widget.settings.removeListener(_bars);
    _accent.dispose();
    _downloads.dispose();
    _fixer.dispose();
    _preview.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.settings;
    return AppScope(
      settings: s,
      library: widget.library,
      player: widget.player,
      playlists: widget.playlists,
      downloads: _downloads,
      fixer: _fixer,
      preview: _preview,
      child: ListenableBuilder(
        listenable: Listenable.merge([s, _accent]),
        builder: (context, _) {
          final accent = _accent.color;
          return MaterialApp(
            title: 'Roadie',
            navigatorKey: _nav,
            scaffoldMessengerKey: _messenger,
            debugShowCheckedModeBanner: false,
            themeMode: s.themeMode,
            theme: buildTheme(Brightness.light, accent),
            darkTheme: buildTheme(Brightness.dark, accent, black: s.blackNow),
            themeAnimationDuration: motion(s, 500),
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(s.textScale)),
              child: child!,
            ),
            home: const HomeScreen(),
          );
        },
      ),
    );
  }
}
