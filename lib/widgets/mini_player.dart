import 'package:flutter/material.dart';

import '../core/phone.dart';
import '../core/scope.dart';
import '../core/theme.dart';
import '../screens/library_view.dart';
import '../screens/phone_screen.dart';
import 'art.dart';
import 'controls.dart';

/// The bar along the bottom while something is queued. Tap or swipe up for
/// the full screen player; swipe sideways to skip.
class MiniPlayer extends StatelessWidget {
  const MiniPlayer({super.key});

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    final p = scope.player;
    final cs = Theme.of(context).colorScheme;
    return ListenableBuilder(
      listenable: Listenable.merge([p, PhoneLink.instance]),
      builder: (context, _) {
        final song = p.current;
        // Car Bluetooth mode: the phone's song takes the bar while it plays
        // and Roadie doesn't, with the same look and buttons.
        final link = PhoneLink.instance;
        final phone = scope.settings.carBluetooth ? link.current : null;
        if (phone != null && phone.hasInfo && (song == null || (link.phoneActive && !p.playing))) {
          return _PhoneBar(track: phone);
        }
        return AnimatedSize(
          duration: motion(scope.settings, 300),
          curve: Curves.easeOutCubic,
          child: song == null
              ? const SizedBox(width: double.infinity)
              : GestureDetector(
                  onTap: () => PlayerSheet.open(context),
                  onVerticalDragEnd: (d) {
                    if ((d.primaryVelocity ?? 0) < -200) PlayerSheet.open(context);
                  },
                  child: SkipSwipe(
                    enabled: scope.settings.swipeToSkip,
                    onNext: p.next,
                    onPrevious: p.previous,
                    child: Container(
                      margin: const EdgeInsets.fromLTRB(8, 0, 8, 8),
                      decoration: BoxDecoration(
                        color: cs.surfaceContainerHigh,
                        borderRadius: BorderRadius.circular(20),
                        boxShadow: const [
                          BoxShadow(color: Colors.black26, blurRadius: 16, offset: Offset(0, 4)),
                        ],
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: SafeArea(
                        top: false,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Padding(
                              padding: const EdgeInsets.fromLTRB(10, 10, 6, 8),
                              child: Row(
                                children: [
                                  Hero(
                                    tag: NowArtTag.mini(context),
                                    flightShuttleBuilder: nowArtShuttle,
                                    createRectTween: nowArtRectTween,
                                    child: Art(albumId: song.albumId, size: 52),
                                  ),
                                  const SizedBox(width: 14),
                                  Expanded(
                                    child: AnimatedSwitcher(
                                      layoutBuilder: (current, previous) => Stack(
                                        alignment: Alignment.centerLeft,
                                        children: [...previous, ?current],
                                      ),
                                      duration: motion(scope.settings, 300),
                                      transitionBuilder: (child, a) => FadeTransition(
                                        opacity: a,
                                        child: SlideTransition(
                                          position: Tween(
                                            begin: const Offset(0, 0.3),
                                            end: Offset.zero,
                                          ).animate(a),
                                          child: child,
                                        ),
                                      ),
                                      child: Column(
                                        key: ValueKey(song.id),
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Text(
                                            song.title,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
                                          ),
                                          Text(
                                            song.artist,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(fontSize: 14, color: cs.onSurfaceVariant),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                  BigIconButton(
                                    icon: Icons.skip_previous_rounded,
                                    size: 52,
                                    onTap: p.previous,
                                  ),
                                  PlayPauseButton(size: 52, background: cs.primary, foreground: cs.onPrimary),
                                  BigIconButton(icon: Icons.skip_next_rounded, size: 52, onTap: p.next),
                                ],
                              ),
                            ),
                            ValueListenableBuilder(
                              valueListenable: p.position,
                              builder: (context, pos, _) => LinearProgressIndicator(
                                value: p.duration.inMilliseconds == 0
                                    ? 0
                                    : (pos.inMilliseconds / p.duration.inMilliseconds).clamp(0, 1),
                                minHeight: 3,
                                backgroundColor: Colors.transparent,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
        );
      },
    );
  }
}

/// The mini player for the phone over the car's Bluetooth: same bar, same
/// buttons; tap for the phone's full screen player.
class _PhoneBar extends StatelessWidget {
  final PhoneTrack track;
  const _PhoneBar({required this.track});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final link = PhoneLink.instance;
    final scope = AppScope.of(context);
    final t = track;
    return GestureDetector(
      onTap: () => openPhone(context),
      onVerticalDragEnd: (d) {
        if ((d.primaryVelocity ?? 0) < -200) openPhone(context);
      },
      child: SkipSwipe(
        enabled: scope.settings.swipeToSkip,
        onNext: link.next,
        onPrevious: link.previous,
        child: Container(
          margin: const EdgeInsets.fromLTRB(8, 0, 8, 8),
          decoration: BoxDecoration(
            color: cs.surfaceContainerHigh,
            borderRadius: BorderRadius.circular(20),
            boxShadow: const [BoxShadow(color: Colors.black26, blurRadius: 16, offset: Offset(0, 4))],
          ),
          clipBehavior: Clip.antiAlias,
          child: SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(10, 10, 6, 11),
              child: Row(
                children: [
                  Art(albumId: '${t.artist}|${t.album}'.hashCode, size: 52, file: link.artFor(t)),
                  const SizedBox(width: 14),
                  Expanded(
                    child: AnimatedSwitcher(
                      duration: motion(scope.settings, 300),
                      layoutBuilder: (current, previous) =>
                          Stack(alignment: Alignment.centerLeft, children: [...previous, ?current]),
                      child: Column(
                        key: ValueKey(t.title + t.artist),
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            t.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
                          ),
                          Row(
                            children: [
                              Icon(Icons.bluetooth_audio_rounded, size: 15, color: cs.primary),
                              const SizedBox(width: 4),
                              Expanded(
                                child: Text(
                                  t.artist,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(fontSize: 14, color: cs.onSurfaceVariant),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                  BigIconButton(icon: Icons.skip_previous_rounded, size: 52, onTap: link.previous),
                  Material(
                    color: cs.primary,
                    shape: const CircleBorder(),
                    child: InkWell(
                      customBorder: const CircleBorder(),
                      onTap: () {
                        if (!t.playing && scope.player.playing) scope.player.pause();
                        link.toggle();
                      },
                      child: SizedBox.square(
                        dimension: 52,
                        child: Icon(
                          t.playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
                          color: cs.onPrimary,
                          size: 30,
                        ),
                      ),
                    ),
                  ),
                  BigIconButton(icon: Icons.skip_next_rounded, size: 52, onTap: link.next),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
