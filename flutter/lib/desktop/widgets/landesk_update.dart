import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../common/landesk_text.dart';
import '../../models/platform_model.dart';

final desktopUpdates = _DesktopUpdates();

class _DesktopUpdates extends ChangeNotifier {
  Timer? _timer;
  bool running = false;
  String status = '';
  Map<String, dynamic>? release;
  double? progress;
  bool downloaded = false;

  String get helper =>
      '${File(Platform.resolvedExecutable).parent.path}/landesk-update${Platform.isWindows ? '.exe' : ''}';
  bool get supported =>
      !kIsWeb &&
      (Platform.isMacOS || Platform.isLinux || Platform.isWindows) &&
      File(helper).existsSync();
  String option(String key) =>
      bind.mainGetLocalOption(key: 'landesk-updates-$key');
  String get channel => option('channel') == 'preview' ? 'preview' : 'stable';
  bool enabled(String key) => option(key) == 'Y';

  Future<void> set(String key, String value) async {
    await bind.mainSetLocalOption(key: 'landesk-updates-$key', value: value);
    if (key == 'channel') {
      release = null;
      downloaded = false;
      status = '';
    }
    if (key == 'check') schedule();
    notifyListeners();
  }

  void stop() => _timer?.cancel();
  void schedule() {
    stop();
    if (!supported || !enabled('check')) return;
    _timer = Timer(const Duration(seconds: 20), _background);
  }

  Future<void> _background() async {
    if (!enabled('check')) return;
    _timer = Timer(const Duration(hours: 6), _background);
    if (!running) await run('check', background: true);
  }

  Future<void> run(String action, {bool background = false}) async {
    if (running) return;
    running = true;
    progress = null;
    status = action == 'check'
        ? 'Checking for updates…'
        : 'Downloading and verifying…';
    notifyListeners();
    try {
      if (action == 'check') {
        final result = await Process.run(helper, ['check', channel]);
        if (result.exitCode != 0) throw const FormatException();
        final info = jsonDecode(result.stdout) as Map<String, dynamic>;
        if (info['tag'] != release?['tag']) downloaded = false;
        release = info['tag'] == '' ? null : info;
        if (release == null) {
          status = 'No newer signed release found';
          return;
        }
        status = downloaded ? 'Ready to install' : 'Update available';
        if (!background || !enabled('download')) return;
        action = enabled('install') ? 'automatic' : 'download';
      }
      final child = await Process.start(
          helper, [action, channel, release!['tag'] as String]);
      final errors = child.stderr.drain<void>();
      bool deferred = false;
      await for (final line in child.stdout
          .transform(utf8.decoder)
          .transform(const LineSplitter())) {
        if (line == 'restart') {
          await child.stdin.close();
          exit(0);
        }
        if (line == 'mismatch') {
          deferred = true;
          status = 'Install the app and service in the same directory first';
        }
        if (line == 'busy' || line == 'manual') {
          deferred = true;
          status = line == 'busy'
              ? 'Waiting for an idle session'
              : 'Administrator approval required';
          if (line == 'busy' && background && enabled('check')) {
            stop();
            _timer = Timer(const Duration(minutes: 5), _background);
          }
        }
        final percentage = int.tryParse(line);
        if (percentage != null) {
          progress = (percentage / 100).clamp(0.0, 1.0);
          if (percentage == 100) status = 'Verifying package…';
        }
        notifyListeners();
      }
      await errors;
      if (await child.exitCode != 0) throw const FormatException();
      if (!deferred) {
        downloaded = true;
        status = 'Ready to install';
      }
    } catch (_) {
      status = action == 'check'
          ? 'Cannot verify the update feed'
          : 'Update failed or was cancelled';
    } finally {
      running = false;
      progress = null;
      notifyListeners();
    }
  }
}

class LanDeskUpdatePanel extends StatelessWidget {
  const LanDeskUpdatePanel({super.key, this.compact = false});
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final u = desktopUpdates;
    if (!u.supported) return const SizedBox.shrink();
    String t(String key) => landeskText(context, key);
    return ListenableBuilder(
        listenable: u,
        builder: (context, _) {
          final info = u.release;
          if (compact && info == null) return const SizedBox.shrink();
          Widget option(String key, String label) => CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                dense: true,
                title: Text(t(label)),
                value: u.enabled(key),
                onChanged: u.running
                    ? null
                    : (value) => u.set(key, value == true ? 'Y' : 'N'),
              );
          return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (!compact) ...[
                  const Divider(),
                  DropdownButton<String>(
                    value: u.channel,
                    items: [
                      DropdownMenuItem(
                          value: 'stable', child: Text(t('Stable releases'))),
                      DropdownMenuItem(
                          value: 'preview', child: Text(t('Preview releases'))),
                    ],
                    onChanged:
                        u.running ? null : (value) => u.set('channel', value!),
                  ),
                  option('check', 'Check GitHub for updates automatically'),
                  if (u.enabled('check'))
                    option('download', 'Download updates in the background'),
                  if (u.enabled('check') && u.enabled('download'))
                    option('install', 'Install and restart when idle'),
                ],
                if (info != null) ...[
                  Text('LanDesk ${info['version']} (${info['build']})',
                      style: Theme.of(context).textTheme.titleMedium),
                  if (!compact && (info['notes'] as String).isNotEmpty)
                    Text(info['notes'] as String),
                ],
                if (u.running) LinearProgressIndicator(value: u.progress),
                if (u.status.isNotEmpty) Text(t(u.status)),
                Wrap(children: [
                  if (!compact)
                    TextButton(
                        onPressed: u.running ? null : () => u.run('check'),
                        child: Text(t('Check for updates'))),
                  if (info != null && !u.downloaded && !compact)
                    TextButton(
                        onPressed: u.running ? null : () => u.run('download'),
                        child: Text(t('Download update'))),
                  if (info != null)
                    TextButton(
                        onPressed: u.running ? null : () => u.run('install'),
                        child: Text(t('Update and restart'))),
                ]),
              ]);
        });
  }
}
