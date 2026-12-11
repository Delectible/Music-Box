import 'dart:async';

import 'package:flutter/material.dart';

import '../core/phone.dart';
import '../core/visualizer.dart';
import 'phone_screen.dart' show HeadUnitScanScreen;

void openBtLab(BuildContext context) =>
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const BtLabScreen()));

/// Everything car Bluetooth mode can try on this head unit, to find what
/// works: Roadie's powers, button methods, Bluetooth devices, the
/// Bluetooth app's own services, broadcasts, whether the phone's sound
/// passes through Android, and the scan.
class BtLabScreen extends StatelessWidget {
  const BtLabScreen({super.key});

  @override
  Widget build(BuildContext context) => DefaultTabController(
    length: 6,
    child: Scaffold(
      appBar: AppBar(
        title: const Text('Bluetooth lab'),
        toolbarHeight: 64,
        bottom: const TabBar(
          isScrollable: true,
          tabAlignment: TabAlignment.start,
          tabs: [
            Tab(height: 52, text: 'Powers'),
            Tab(height: 52, text: 'Buttons'),
            Tab(height: 52, text: 'Devices'),
            Tab(height: 52, text: 'Services'),
            Tab(height: 52, text: 'Signals'),
            Tab(height: 52, text: 'Sound'),
          ],
        ),
      ),
      body: const TabBarView(
        children: [_Powers(), _Buttons(), _Devices(), _Services(), _Signals(), _Sound()],
      ),
    ),
  );
}

TextStyle _note(BuildContext c) => TextStyle(color: Theme.of(c).colorScheme.onSurfaceVariant, fontSize: 14);
const _mono = TextStyle(fontFamily: 'monospace', fontSize: 13, height: 1.3);

Widget _card(BuildContext context, String title, List<Widget> children) => Card(
  margin: const EdgeInsets.only(bottom: 12),
  color: Theme.of(context).colorScheme.surfaceContainerHigh,
  child: Padding(
    padding: const EdgeInsets.fromLTRB(18, 14, 18, 14),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
        const SizedBox(height: 8),
        ...children,
      ],
    ),
  ),
);

Widget _tile(BuildContext context, String label, bool ok, [String? detail]) => Padding(
  padding: const EdgeInsets.symmetric(vertical: 4),
  child: Row(
    children: [
      Icon(
        ok ? Icons.check_circle_rounded : Icons.cancel_rounded,
        color: ok ? Theme.of(context).colorScheme.primary : Theme.of(context).colorScheme.error,
      ),
      const SizedBox(width: 10),
      Expanded(child: Text(label, style: const TextStyle(fontSize: 16))),
      if (detail != null)
        Flexible(
          child: Text(detail, style: _note(context), textAlign: TextAlign.end),
        ),
    ],
  ),
);

ButtonStyle get _big => FilledButton.styleFrom(minimumSize: const Size(0, 56));

// ---- Powers ----

class _Powers extends StatefulWidget {
  const _Powers();
  @override
  State<_Powers> createState() => _PowersState();
}

class _PowersState extends State<_Powers> {
  final _link = PhoneLink.instance;
  Map<String, Object?> _p = const {};
  String _grant = '';

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    final p = await _link.privileges();
    if (mounted) setState(() => _p = p);
  }

  @override
  Widget build(BuildContext context) {
    final granted = ((_p['granted'] as Map?) ?? const {}).cast<String, Object?>();
    const words = {
      'BLUETOOTH_PRIVILEGED': 'Connect and control Bluetooth devices',
      'MEDIA_CONTENT_CONTROL': 'See and control every app\'s playback',
      'INJECT_EVENTS': 'Press keys like the steering wheel',
      'WRITE_SECURE_SETTINGS': 'Change protected settings',
      'CAPTURE_AUDIO_OUTPUT': 'Hear the head unit\'s sound',
      'INTERACT_ACROSS_USERS': 'Reach system services',
    };
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        _card(context, 'What Roadie is allowed here', [
          _tile(
            context,
            'Treated as part of the system',
            _p['systemSigned'] == true,
            _p['systemSigned'] == true ? 'platform signature accepted' : 'needs the platform-signed APK',
          ),
          for (final e in words.entries) _tile(context, e.value, granted[e.key] == true, e.key),
          const SizedBox(height: 8),
          Text('Media sessions: ${_p['sessions'] ?? '…'}', style: _note(context)),
        ]),
        _card(context, 'Notification access', [
          Text(
            'Another way to see other apps\' playback. With the system powers Roadie can turn it on itself.',
            style: _note(context),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 12,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              FilledButton.tonal(
                style: _big,
                onPressed: () async {
                  final r = await _link.grantListener();
                  if (mounted) setState(() => _grant = r);
                  await _load();
                },
                child: const Text('Turn it on'),
              ),
              if (_grant.isNotEmpty) Text(_grant),
            ],
          ),
        ]),
        OutlinedButton.icon(
          style: OutlinedButton.styleFrom(minimumSize: const Size(0, 56)),
          onPressed: () =>
              Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const HeadUnitScanScreen())),
          icon: const Icon(Icons.manage_search_rounded),
          label: const Text('Scan the head unit'),
        ),
      ],
    );
  }
}

// ---- Buttons ----

class _Buttons extends StatefulWidget {
  const _Buttons();
  @override
  State<_Buttons> createState() => _ButtonsState();
}

class _ButtonsState extends State<_Buttons> {
  final _link = PhoneLink.instance;
  final _results = <String, String>{};
  String? _found;

  static const methods = {
    'mtc': ('Head unit service', 'The Bluetooth app\'s own play / next methods, found by Roadie'),
    'avrcp': ('Phone remote', 'What the car\'s own buttons send over Bluetooth'),
    'inject': ('Key press', 'A media key, as if from the steering wheel'),
    'keys': ('Media key', 'Sent to whatever app is playing'),
    'service': ('Bluetooth app service', 'Methods picked in the Services tab'),
  };
  static const actions = [
    ('previous', Icons.skip_previous_rounded),
    ('play', Icons.play_arrow_rounded),
    ('pause', Icons.pause_rounded),
    ('next', Icons.skip_next_rounded),
  ];

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return ListenableBuilder(
      listenable: _link,
      builder: (context, _) => ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Text(
            'Play something on the phone, then try each row. When one works, tap "Use this" and Roadie\'s '
            'buttons go that way. Automatic tries the head unit service, then the phone remote (key presses '
            'and media keys usually reach Roadie\'s own player instead).',
            style: _note(context),
          ),
          const SizedBox(height: 12),
          _card(context, 'In use', [
            Text(
              _link.controlMethod == 'auto'
                  ? 'Automatic'
                  : (methods[_link.controlMethod]?.$1 ?? _link.controlMethod),
              style: TextStyle(fontSize: 17, color: cs.primary, fontWeight: FontWeight.w600),
            ),
            if (_link.lastControl.isNotEmpty) Text('Last press: ${_link.lastControl}', style: _note(context)),
            if (_link.controlMethod != 'auto')
              TextButton(onPressed: () => _link.setControl('auto'), child: const Text('Back to automatic')),
          ]),
          for (final m in methods.entries)
            _card(context, m.value.$1, [
              Text(m.value.$2, style: _note(context)),
              const SizedBox(height: 6),
              Row(
                children: [
                  for (final a in actions)
                    IconButton(
                      iconSize: 32,
                      padding: const EdgeInsets.all(12),
                      tooltip: a.$1,
                      icon: Icon(a.$2),
                      onPressed: () async {
                        final r = await _link.sendControl(m.key, a.$1);
                        if (mounted) setState(() => _results[m.key] = '${a.$1}: $r');
                      },
                    ),
                  const Spacer(),
                  if (_link.controlMethod == m.key)
                    Chip(label: const Text('In use'), backgroundColor: cs.primaryContainer)
                  else
                    TextButton(onPressed: () => _link.setControl(m.key), child: const Text('Use this')),
                ],
              ),
              if (_results[m.key] != null) Text(_results[m.key]!, style: _mono),
              if (m.key == 'mtc') ...[
                Text('Found: ${_found ?? 'not looked yet'}', style: _note(context)),
                Wrap(
                  spacing: 8,
                  children: [
                    TextButton(
                      onPressed: () async {
                        setState(() => _found = 'looking...');
                        final r = await _link.findHeadUnitControls();
                        if (mounted) setState(() => _found = r);
                      },
                      child: const Text('Look again'),
                    ),
                    TextButton(
                      onPressed: () async {
                        final r = await _link.wake();
                        if (mounted) setState(() => _results[m.key] = 'wake: $r');
                      },
                      child: const Text('Open the Bluetooth player and come back'),
                    ),
                  ],
                ),
              ],
              if (m.key == 'service')
                Text(
                  _link.serviceControls.isEmpty
                      ? 'None picked yet.'
                      : _link.serviceControls.entries
                            .map((e) => '${e.key} → ${e.value.split('|').last}')
                            .join('\n'),
                  style: _note(context),
                ),
            ]),
        ],
      ),
    );
  }
}

// ---- Devices ----

class _Devices extends StatefulWidget {
  const _Devices();
  @override
  State<_Devices> createState() => _DevicesState();
}

class _DevicesState extends State<_Devices> {
  final _link = PhoneLink.instance;
  Map<String, Object?> _d = const {};
  List<Map<String, Object?>> _screens = const [];
  final _result = <String, String>{};
  Timer? _poll;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
    unawaited(_link.screens().then((s) => mounted ? setState(() => _screens = s) : null));
    _poll = Timer.periodic(const Duration(seconds: 3), (_) => _load());
  }

  @override
  void dispose() {
    _poll?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    final d = await _link.devices();
    if (mounted) setState(() => _d = d);
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final devices = ((_d['devices'] as List?) ?? const []).whereType<Map<Object?, Object?>>().toList();
    return ListenableBuilder(
      listenable: _link,
      builder: (context, _) {
        final hu = _link.headUnitPhone;
        return ListView(
          padding: const EdgeInsets.all(20),
          children: [
            _card(context, 'The head unit\'s Bluetooth says', [
              if (hu == null)
                Text('Nothing heard yet. Connect the phone, or play something.', style: _note(context))
              else ...[
                _tile(context, 'Phone connected', hu.connected, hu.mac.isEmpty ? null : hu.mac),
                _tile(context, 'Phone audio connected', hu.audio),
              ],
            ]),
            _card(context, 'Android\'s Bluetooth', [
              if (_d['adapter'] == false)
                Text(
                  'Not visible to apps here (the head unit uses its own Bluetooth chip).',
                  style: _note(context),
                )
              else ...[
                Row(
                  children: [
                    Expanded(
                      child: Text('${_d['name'] ?? 'Bluetooth'}', style: const TextStyle(fontSize: 16)),
                    ),
                    Switch(
                      value: _d['on'] == true,
                      onChanged: (v) async {
                        final r = await _link.setAdapter(v);
                        if (mounted) setState(() => _result['adapter'] = r);
                        await _load();
                      },
                    ),
                  ],
                ),
                if (_result['adapter'] != null) Text(_result['adapter']!, style: _note(context)),
                Text(
                  'Profiles: ${((_d['profiles'] as List?) ?? const []).join(', ')}',
                  style: _note(context),
                ),
                const SizedBox(height: 8),
                if (devices.isEmpty) Text('No paired devices here.', style: _note(context)),
                for (final d in devices)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(
                              (d['states'] as List?)?.isNotEmpty == true
                                  ? Icons.bluetooth_connected_rounded
                                  : Icons.bluetooth_rounded,
                              color: (d['states'] as List?)?.isNotEmpty == true ? cs.primary : null,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                '${d['name']}',
                                style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
                              ),
                            ),
                            FilledButton.tonal(
                              style: _big,
                              onPressed: () async {
                                final r = await _link.connectDevice('${d['address']}', true);
                                if (mounted) setState(() => _result['${d['address']}'] = r);
                              },
                              child: const Text('Connect'),
                            ),
                            const SizedBox(width: 8),
                            OutlinedButton(
                              style: OutlinedButton.styleFrom(minimumSize: const Size(0, 56)),
                              onPressed: () async {
                                final r = await _link.connectDevice('${d['address']}', false);
                                if (mounted) setState(() => _result['${d['address']}'] = r);
                              },
                              child: const Text('Disconnect'),
                            ),
                          ],
                        ),
                        Text(
                          '${d['address']} · ${((d['states'] as List?) ?? const []).isEmpty ? 'not connected' : (d['states'] as List).join(', ')}',
                          style: _note(context),
                        ),
                        if (_result['${d['address']}'] != null)
                          Text(_result['${d['address']}']!, style: _mono),
                      ],
                    ),
                  ),
              ],
            ]),
            _card(context, 'The Bluetooth app\'s screens', [
              Text(
                'Open one directly (pairing, devices) instead of going through its launcher.',
                style: _note(context),
              ),
              const SizedBox(height: 8),
              if (_screens.isEmpty) Text('None found.', style: _note(context)),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final s in _screens.take(16))
                    ActionChip(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
                      label: Text('${s['label']}'.split('.').last),
                      tooltip: '${s['activity']}',
                      onPressed: () => _link.openScreen('${s['app']}', '${s['activity']}'),
                    ),
                ],
              ),
            ]),
          ],
        );
      },
    );
  }
}

// ---- Services ----

class _Services extends StatefulWidget {
  const _Services();
  @override
  State<_Services> createState() => _ServicesState();
}

class _ServicesState extends State<_Services> {
  final _link = PhoneLink.instance;
  List<Map<String, Object?>>? _s;
  final _out = <String, String>{};

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    final s = await _link.services();
    if (mounted) setState(() => _s = s);
  }

  Future<void> _callMethod(Map<String, Object?> svc, String sig) async {
    final name = sig.substring(0, sig.indexOf('('));
    final params = sig.substring(sig.indexOf('(') + 1, sig.indexOf(')'));
    final count = params.trim().isEmpty ? 0 : params.split(',').length;
    var args = <String>[];
    if (count > 0) {
      final c = TextEditingController();
      final text = await showDialog<String>(
        context: context,
        builder: (d) => AlertDialog(
          title: Text(name),
          content: TextField(
            controller: c,
            autofocus: true,
            decoration: InputDecoration(labelText: '$count values, comma separated ($params)'),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(d), child: const Text('Cancel')),
            FilledButton(onPressed: () => Navigator.pop(d, c.text), child: const Text('Call')),
          ],
        ),
      );
      if (text == null) return;
      args = text.split(',').map((e) => e.trim()).toList();
    }
    final r = await _link.callService('${svc['key']}', name, args);
    if (mounted) setState(() => _out['${svc['key']}'] = '$name → $r');
  }

  Future<void> _assign(Map<String, Object?> svc, String iface, String sig) async {
    final name = sig.substring(0, sig.indexOf('('));
    final action = await showDialog<String>(
      context: context,
      builder: (d) => SimpleDialog(
        title: Text('Use $name for'),
        children: [
          for (final a in ['play', 'pause', 'next', 'previous'])
            SimpleDialogOption(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
              onPressed: () => Navigator.pop(d, a),
              child: Text(a, style: const TextStyle(fontSize: 17)),
            ),
        ],
      ),
    );
    if (action == null) return;
    final map = {..._link.serviceControls, action: '${svc['app']}|${svc['service']}|$iface|$name'};
    await _link.setControl('service', map);
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$action now calls $name')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = _s;
    if (s == null) return const Center(child: CircularProgressIndicator());
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Text(
          'The Bluetooth and car apps\' own services. Connect one, then tap a method to call it; long-press '
          'a method that should be a button (play, next…) to use it for that button.',
          style: _note(context),
        ),
        const SizedBox(height: 12),
        if (s.isEmpty) Text('No services found.', style: _note(context)),
        for (final svc in s) _service(context, svc),
      ],
    );
  }

  Widget _service(BuildContext context, Map<String, Object?> svc) {
    final ifaces = ((svc['interfaces'] as List?) ?? const []).cast<String>();
    final methods = ((svc['methods'] as List?) ?? const []).cast<String>();
    final iface = ifaces.isEmpty ? '' : ifaces.first;
    return _card(context, '${svc['service']}'.split('.').last, [
      Text(
        '${svc['app']} · ${svc['exported'] == true ? 'open' : 'private'}'
        '${svc['permission'] != null ? ' · needs ${'${svc['permission']}'.split('.').last}' : ''}',
        style: _note(context),
      ),
      Text('State: ${svc['state']}', style: _note(context)),
      const SizedBox(height: 6),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          if (ifaces.isEmpty)
            FilledButton.tonal(
              style: _big,
              onPressed: () async {
                await _link.bindService('${svc['app']}', '${svc['service']}', null);
                await _load();
              },
              child: const Text('Connect'),
            ),
          for (final i in ifaces.take(6))
            FilledButton.tonal(
              style: _big,
              onPressed: () async {
                final r = await _link.bindService('${svc['app']}', '${svc['service']}', i);
                if (mounted) setState(() => _out['${svc['key']}'] = r);
                await _load();
              },
              child: Text('Connect as ${i.split('.').last}'),
            ),
        ],
      ),
      if (_out['${svc['key']}'] != null) ...[
        const SizedBox(height: 6),
        SelectableText(_out['${svc['key']}']!, style: _mono),
      ],
      if (methods.isNotEmpty) ...[
        const SizedBox(height: 8),
        for (final m in methods)
          InkWell(
            onTap: () => _callMethod(svc, m),
            onLongPress: () => _assign(svc, iface, m),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Text(m, style: _mono),
            ),
          ),
      ],
    ]);
  }
}

// ---- Signals ----

class _Signals extends StatefulWidget {
  const _Signals();
  @override
  State<_Signals> createState() => _SignalsState();
}

class _SignalsState extends State<_Signals> {
  final _link = PhoneLink.instance;
  final _action = TextEditingController(text: 'com.microntek.');
  final _extras = TextEditingController();
  String _sent = '';

  @override
  void dispose() {
    _action.dispose();
    _extras.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _link,
    builder: (context, _) {
      final t = _link.broadcast;
      return ListView(
        padding: const EdgeInsets.all(20),
        children: [
          _card(context, 'Song reports from the head unit', [
            if (t == null)
              Text('None yet: play something on the phone.', style: _note(context))
            else ...[
              Text('${t.title} · ${t.artist} · ${t.album}', style: const TextStyle(fontSize: 16)),
              Text(
                t.playing ? 'Playing (reports coming in)' : 'Paused (reports stopped)',
                style: _note(context),
              ),
              Text(_link.broadcastRaw, style: _mono),
            ],
          ]),
          _card(context, 'Send a signal', [
            Text(
              'Try a name from the scan (for example a command for the Bluetooth app). Extras as key=value, '
              'comma separated; numbers and true/false are sent as such.',
              style: _note(context),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _action,
              decoration: const InputDecoration(labelText: 'Name (action)'),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _extras,
              decoration: const InputDecoration(labelText: 'Extras'),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                FilledButton.icon(
                  style: _big,
                  onPressed: () async {
                    final extras = <String, String>{};
                    for (final part in _extras.text.split(',')) {
                      final i = part.indexOf('=');
                      if (i > 0) extras[part.substring(0, i).trim()] = part.substring(i + 1).trim();
                    }
                    final r = await _link.sendBroadcast(_action.text.trim(), extras);
                    if (mounted) setState(() => _sent = r);
                  },
                  icon: const Icon(Icons.send_rounded),
                  label: const Text('Send'),
                ),
                const SizedBox(width: 12),
                Text(_sent),
              ],
            ),
          ]),
          _card(context, 'Media sessions', [
            if (_link.sessions.isEmpty)
              Text('None (or not allowed: see Powers).', style: _note(context))
            else
              for (final s in _link.sessions)
                Text('${s.label}: ${s.title} · ${s.artist}${s.playing ? ' (playing)' : ''}', style: _mono),
          ]),
        ],
      );
    },
  );
}

// ---- Sound ----

/// Whether the phone's sound passes through Android (then visualisers and
/// levels can follow it), by listening to the head unit's whole output.
class _Sound extends StatefulWidget {
  const _Sound();
  @override
  State<_Sound> createState() => _SoundState();
}

class _SoundState extends State<_Sound> {
  final _feed = VizFeed();
  Timer? _t;
  double _peak = 0;

  @override
  void dispose() {
    _t?.cancel();
    _feed.stop();
    super.dispose();
  }

  void _toggle() {
    if (_t != null) {
      _t?.cancel();
      _t = null;
      _feed.stop();
      setState(() {});
      return;
    }
    _feed.start(0);
    _feed.playing = false; // no made-up motion: only the real sound
    _t = Timer.periodic(const Duration(milliseconds: 50), (_) {
      _feed.tick(0.05);
      if (_feed.live) _peak = _feed.level > _peak ? _feed.level : _peak * 0.995;
      if (mounted) setState(() {});
    });
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final on = _t != null;
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        _card(context, 'Does the phone\'s sound pass through Android?', [
          Text(
            'Play music on the phone (pause Roadie), then start. If the bars move, the sound goes through '
            'Android and the visualisers can follow the phone too. If not, the Bluetooth chip sends it '
            'straight to the speakers.',
            style: _note(context),
          ),
          const SizedBox(height: 12),
          FilledButton.icon(
            style: _big,
            onPressed: _toggle,
            icon: Icon(on ? Icons.stop_rounded : Icons.hearing_rounded),
            label: Text(on ? 'Stop' : 'Start listening'),
          ),
          if (on) ...[
            const SizedBox(height: 16),
            Text(
              _feed.live
                  ? 'Hearing the output: level ${(_feed.level * 100).round()}%, peak ${(_peak * 100).round()}%'
                  : (_feed.problem ?? 'Waiting for sound…'),
              style: const TextStyle(fontSize: 16),
            ),
            const SizedBox(height: 10),
            SizedBox(
              height: 120,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  for (var i = 0; i < VizFeed.bandCount; i += 2)
                    Expanded(
                      child: Container(
                        margin: const EdgeInsets.symmetric(horizontal: 1),
                        height: 4 + 116 * (_feed.live ? _feed.bands[i] : 0),
                        color: cs.primary,
                      ),
                    ),
                ],
              ),
            ),
          ],
        ]),
      ],
    );
  }
}
