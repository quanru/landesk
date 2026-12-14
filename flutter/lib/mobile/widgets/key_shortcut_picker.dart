part of 'virtual_key_editor.dart';

const keyIcons = <String, IconData>{
  'copy': Icons.copy_rounded,
  'paste': Icons.content_paste_rounded,
  'cut': Icons.content_cut_rounded,
  'save': Icons.save_outlined,
  'undo': Icons.undo_rounded,
  'redo': Icons.redo_rounded,
  'capture': Icons.screenshot_monitor_rounded,
  'window': Icons.filter_none_rounded,
  'search': Icons.search_rounded,
  'home': Icons.home_outlined,
  'star': Icons.star_outline_rounded,
  'play': Icons.play_arrow_rounded,
  'enter': Icons.keyboard_return_rounded,
  'back': Icons.backspace_outlined,
  'close': Icons.close_rounded,
  'terminal': Icons.terminal_rounded,
};

class _ShortcutPicker extends StatefulWidget {
  const _ShortcutPicker(this.zh, this.profile, this.terminal);
  final bool zh, terminal;
  final ShortcutProfile profile;
  @override
  State<_ShortcutPicker> createState() => _ShortcutPickerState();
}

class _ShortcutPickerState extends State<_ShortcutPicker> {
  final held = <String>{};
  bool recording = false;
  String t(String en, String zh) => widget.zh ? zh : en;
  RemoteShortcut chord(String key, String title) => RemoteShortcut(title, key,
      ctrl: held.contains('Ctrl'),
      alt: held.contains('Alt'),
      shift: held.contains('Shift'),
      command: held.contains('Cmd'));

  KeyEventResult _record(FocusNode node, KeyEvent event) {
    if (!recording) return KeyEventResult.ignored;
    if (event is KeyDownEvent) {
      final keyboard = HardwareKeyboard.instance;
      final code = event.logicalKey;
      final name = code.keyLabel.toUpperCase();
      final key = {
            LogicalKeyboardKey.printScreen: 'VK_SNAPSHOT',
            LogicalKeyboardKey.tab: 'VK_TAB',
            LogicalKeyboardKey.enter: 'VK_ENTER',
            LogicalKeyboardKey.backspace: 'VK_BACK',
            LogicalKeyboardKey.delete: 'VK_DELETE',
            LogicalKeyboardKey.arrowUp: 'VK_UP',
            LogicalKeyboardKey.arrowDown: 'VK_DOWN',
            LogicalKeyboardKey.arrowLeft: 'VK_LEFT',
            LogicalKeyboardKey.arrowRight: 'VK_RIGHT',
            LogicalKeyboardKey.space: 'VK_SPACE',
            LogicalKeyboardKey.escape: 'VK_ESCAPE',
            LogicalKeyboardKey.home: 'VK_HOME',
            LogicalKeyboardKey.end: 'VK_END'
          }[code] ??
          'VK_$name';
      if (remoteKeyLabels.containsKey(key) &&
          !const {'VK_CONTROL', 'VK_SHIFT', 'VK_MENU'}.contains(key)) {
        Navigator.pop(
            context,
            RemoteShortcut(remoteKeyLabels[key]!, key,
                ctrl: keyboard.isControlPressed,
                command: keyboard.isMetaPressed,
                shift: keyboard.isShiftPressed,
                alt: keyboard.isAltPressed));
      }
    }
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final profile = widget.profile;
    RemoteShortcut common(String title, String code) =>
        profile.primary(title, code, terminal: widget.terminal);
    final shortcuts = [
      common(t('Copy', '复制'), 'VK_C'),
      common(t('Paste', '粘贴'), 'VK_V'),
      common(t('Cut', '剪切'), 'VK_X'),
      common(t('Undo', '撤销'), 'VK_Z'),
      common(t('Save', '保存'), 'VK_S'),
      common(t('Select all', '全选'), 'VK_A'),
      common(t('Find', '查找'), 'VK_F'),
      profile.redo(t('Redo', '重做')),
      profile.switchApp(t('Switch windows', '切换窗口')),
      profile.screenshot(t('Screenshot', '截图')),
      profile.workspace(t('Previous desktop', '上一个桌面'), 'VK_LEFT'),
      profile.workspace(t('Next desktop', '下一个桌面'), 'VK_RIGHT'),
      if (profile == ShortcutProfile.mac)
        const RemoteShortcut('Mission Control', 'VK_UP', ctrl: true),
    ];
    return Focus(
        autofocus: true,
        onKeyEvent: _record,
        child: SafeArea(
            child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(children: [
                        Expanded(
                            child: Text(
                                recording
                                    ? t('Record shortcut', '录制组合键')
                                    : t('Shortcuts', '常用快捷键'),
                                style: Theme.of(context).textTheme.titleLarge)),
                        TextButton.icon(
                            icon: Icon(
                                recording
                                    ? Icons.list_rounded
                                    : Icons.fiber_manual_record,
                                size: 16),
                            onPressed: () =>
                                setState(() => recording = !recording),
                            label: Text(recording
                                ? t('Presets', '预设')
                                : t('Record', '录制'))),
                      ]),
                      if (recording) ...[
                        Text(t(
                            'Press a shortcut on your keyboard, or choose modifiers and tap a key below.',
                            '用外接键盘按下组合键，或先选修饰键，再点下方按键。')),
                        const SizedBox(height: 12),
                        Wrap(spacing: 6, children: [
                          for (final mod in ['Ctrl', 'Alt', 'Shift', 'Cmd'])
                            FilterChip(
                                showCheckmark: false,
                                label: Text(mod == 'Cmd' ? profile.meta : mod),
                                selected: held.contains(mod),
                                onSelected: (on) => setState(() {
                                      if (on) {
                                        held.add(mod);
                                      } else {
                                        held.remove(mod);
                                      }
                                    }))
                        ]),
                        const Divider(),
                        Wrap(spacing: 6, runSpacing: 6, children: [
                          for (final e in remoteKeyLabels.entries.skip(4))
                            OutlinedButton(
                                onPressed: () => Navigator.pop(
                                    context, chord(e.key, e.value)),
                                child: Text(e.value))
                        ])
                      ] else
                        for (final k in shortcuts)
                          ListTile(
                              contentPadding: EdgeInsets.zero,
                              title: Text(k.title),
                              trailing: Text([
                                if (k.ctrl) 'Ctrl',
                                if (k.alt) 'Alt',
                                if (k.command) profile.meta,
                                if (k.shift) 'Shift',
                                remoteKeyLabels[k.key]
                              ].join(' + ')),
                              onTap: () => Navigator.pop(context, k)),
                    ]))));
  }
}
