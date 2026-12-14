part of 'custom_key_overlay.dart';

// ignore_for_file: invalid_use_of_protected_member
const _presetNames = {
  'general': ('General', '通用'),
  'code': ('Coding', '编程'),
  'office': ('Office', '办公'),
  'terminal': ('Terminal', '终端'),
  'minimal': ('Minimal', '极简'),
  'custom': ('Custom', '自定义'),
};

extension _LayoutEditor on CustomKeyOverlayState {
  void _resetPreset() {
    _fnKeys.clear();
    _fnEnabled = true;
    _spots = _defaults();
    _portrait.clear();
    _landscape.clear();
    void bindKey(int i, String title, String code, {bool shortcut = false}) {
      _spots[i].config = VirtualKeyConfig(
          title,
          [
            shortcut ? _profile.primary(title, code) : RemoteShortcut(title, code)
          ],
          size: 64,
          opacity: .60);
    }

    switch (_preset) {
      case 'minimal':
        _spots.clear();
      case 'code':
        bindKey(2, 'Shift', 'VK_SHIFT');
        bindKey(3, 'F5', 'VK_F5');
        bindKey(4, '←', 'VK_LEFT');
        bindKey(5, '↑', 'VK_UP');
        bindKey(6, '→', 'VK_RIGHT');
        _spots.add(_KeySpot(
            VirtualKeyConfig('↓', [const RemoteShortcut('↓', 'VK_DOWN')],
                size: 64),
            .5,
            .5)
          ..autoPlace = true);
      case 'terminal':
        bindKey(2, '↑', 'VK_UP');
        bindKey(3, '↓', 'VK_DOWN');
        bindKey(4, 'Shift', 'VK_SHIFT');
      case 'office':
        final prefix = switch (_profile) {
          ShortcutProfile.mac => '⌘',
          ShortcutProfile.omarchy => 'Super+',
          _ => 'Ctrl+',
        };
        for (final pair
            in {1: 'A', 2: 'C', 3: 'V', 4: 'Z', 5: 'S', 6: 'X'}.entries) {
          bindKey(pair.key, '$prefix${pair.value}',
              'VK_${pair.value}',
              shortcut: true);
        }
    }
  }

  void _selectPreset(String id) {
    if (id == _preset) return;
    _layouts[_preset] = _layoutData();
    _editFn = false;
    _preset = id;
    final saved = _layouts.remove(id);
    if (saved != null) {
      _applyLayout(saved);
    } else {
      _resetPreset();
    }
  }

  Widget _layoutSheet(BuildContext sheet) {
    final colors = Theme.of(sheet).colorScheme;
    final accent = colors.brightness == Brightness.dark
        ? const Color(0xff75b6ff)
        : const Color(0xff0065cf);
    final radius = BorderRadius.circular(16);
    const icons = {
      'general': Icons.keyboard_alt_outlined,
      'code': Icons.code_rounded,
      'office': Icons.description_outlined,
      'terminal': Icons.terminal_rounded,
      'minimal': Icons.crop_free_rounded,
      'custom': Icons.tune_rounded,
    };
    Widget preset(String id) {
      final selected = id == _preset;
      final name = _presetNames[id]!;
      return Expanded(
          child: Semantics(
              selected: selected,
              button: true,
              child: Material(
                  color: selected
                      ? accent.withValues(alpha: .14)
                      : colors.surfaceContainerHighest,
                  shape: RoundedRectangleBorder(
                      borderRadius: radius,
                      side: BorderSide(
                          color: selected ? accent : Colors.transparent)),
                  child: InkWell(
                      borderRadius: radius,
                      onTap: () => Navigator.pop(sheet, id),
                      child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          child: Column(children: [
                            Icon(icons[id],
                                color:
                                    selected ? accent : colors.onSurfaceVariant,
                                size: 23),
                            const SizedBox(height: 6),
                            Text(_zh ? name.$2 : name.$1,
                                style: TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w500,
                                    color:
                                        selected ? accent : colors.onSurface)),
                          ]))))));
    }

    Widget group(List<Widget> rows) => Material(
        color: colors.surfaceContainerHighest,
        borderRadius: radius,
        clipBehavior: Clip.antiAlias,
        child: ListTileTheme(
            data: ListTileThemeData(
                tileColor: Colors.transparent,
                iconColor: colors.onSurfaceVariant,
                contentPadding: const EdgeInsets.symmetric(horizontal: 16),
                titleTextStyle: TextStyle(
                    color: colors.onSurface,
                    fontSize: 15,
                    fontWeight: FontWeight.w500)),
            child: Column(
                children: ListTile.divideTiles(context: sheet, tiles: rows)
                    .toList())));
    return SafeArea(
        top: false,
        child: SingleChildScrollView(
            child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(children: [
                        Expanded(
                            child: Text(_t('Key layouts', '按键布局'),
                                style: const TextStyle(
                                    fontSize: 21,
                                    fontWeight: FontWeight.w600))),
                        TextButton.icon(
                            onPressed: () => Navigator.pop(sheet, 'reset'),
                            icon: const Icon(Icons.restore_rounded, size: 18),
                            label: Text(widget.translate('Reset'))),
                      ]),
                      const SizedBox(height: 12),
                      for (final row in [
                        ['general', 'code', 'office'],
                        ['terminal', 'minimal', 'custom']
                      ])
                        Padding(
                            padding: const EdgeInsets.only(bottom: 10),
                            child: Row(
                                spacing: 10,
                                children: row.map(preset).toList())),
                      const SizedBox(height: 10),
                      group([
                        ListTile(
                          title: Text(_t('Shortcut profile', '快捷键方案')),
                          trailing: widget.profile.isLinux
                              ? DropdownButtonHideUnderline(
                                  child: DropdownButton<String>(
                                    value: _linuxOverride?.name ?? 'auto',
                                    items: [
                                      DropdownMenuItem(value: 'auto', child: Text(
                                        '${_t("Auto", "自动")} · ${widget.profile.label}')),
                                      for (final option in [ShortcutProfile.linux, ShortcutProfile.omarchy])
                                        DropdownMenuItem(value: option.name, child: Text(option.label)),
                                    ],
                                    onChanged: (name) {
                                      if (name != null) Navigator.pop(sheet, 'profile-$name');
                                    },
                                  ))
                              : Text(_profile.label),
                        ),
                        SwitchListTile.adaptive(
                            title: Text(_t('Sticky modifiers', '粘滞修饰键')),
                            subtitle: Text(
                                _t('Tap once for the next key, twice to lock, again to clear.',
                                    '轻点生效一次，双击锁定，再点解除'),
                                style: TextStyle(
                                    fontSize: 12,
                                    color: colors.onSurfaceVariant)),
                            value: _sticky,
                            onChanged: (_) => Navigator.pop(sheet, 'sticky')),
                        SwitchListTile.adaptive(
                            title:
                                Text(_t('Fade after 3 seconds', '闲置 3 秒后淡化')),
                            value: _fade,
                            onChanged: (_) => Navigator.pop(sheet, 'fade')),
                      ]),
                      const SizedBox(height: 18),
                      group([
                        if (!_minimal)
                          SwitchListTile.adaptive(
                              title: Text(_t('Fn layer', 'Fn 功能层')),
                              subtitle: Text(_t(
                                  'Hold to switch, tap once or double-tap to lock. Tap Fn while editing to customize.',
                                  '按住切层，轻点用一次，双击锁定。编辑时点 Fn 改键。')),
                              value: _fnEnabled,
                              onChanged: (_) => Navigator.pop(sheet, 'fn')),
                        SwitchListTile.adaptive(
                            title: Text(_t('Left-handed layout', '左手布局')),
                            value: _leftHand,
                            onChanged: (_) => Navigator.pop(sheet, 'left')),
                        SwitchListTile.adaptive(
                            title: Text(_t('Lock key input', '防误触锁定')),
                            subtitle: Text(_t('Hold the lock to resume input',
                                '长按锁图标恢复按键输入')),
                            value: _guard,
                            onChanged: (_) => Navigator.pop(sheet, 'guard')),
                      ]),
                      const SizedBox(height: 18),
                      group([
                        for (final item in [
                          (
                            'copyCode',
                            Icons.ios_share_rounded,
                            _t('Copy layout code', '复制布局分享码')
                          ),
                          (
                            'pasteCode',
                            Icons.content_paste_rounded,
                            _t('Paste layout code', '粘贴分享码')
                          ),
                          (
                            'import',
                            Icons.file_open_outlined,
                            _t('Import layout', '导入布局')
                          ),
                          (
                            'export',
                            Icons.file_download_outlined,
                            _t('Export current layout', '导出当前布局')
                          ),
                          (
                            'sync',
                            Icons.cloud_sync_outlined,
                            _t('Sync via WebDAV', '通过 WebDAV 同步')
                          ),
                        ])
                          ListTile(
                              leading: Icon(item.$2, size: 21),
                              title: Text(item.$3),
                              trailing: const Icon(Icons.chevron_right_rounded,
                                  size: 20),
                              onTap: () => Navigator.pop(sheet, item.$1)),
                      ]),
                      const SizedBox(height: 14),
                      Text(
                          _t('Drag a key to detach it. Drop between keys to insert. Hold the sidebar grip to hide or show keys.',
                              '拖出单键可拆分，放在两键之间可插入。长按侧栏把手可隐藏或显示按键。'),
                          style: TextStyle(
                              color: colors.onSurfaceVariant,
                              fontSize: 13,
                              height: 1.5)),
                    ]))));
  }

  Future<void> _options() async {
    final generation = _loadGeneration;
    final action = MediaQuery.orientationOf(context) == Orientation.landscape
        ? await showGeneralDialog<String>(
            context: context,
            barrierDismissible: true,
            barrierLabel:
                MaterialLocalizations.of(context).modalBarrierDismissLabel,
            transitionDuration: const Duration(milliseconds: 220),
            transitionBuilder: (_, animation, __, child) => SlideTransition(
                position: Tween(begin: const Offset(1, 0), end: Offset.zero)
                    .animate(CurvedAnimation(
                        parent: animation, curve: Curves.easeOutCubic)),
                child: child),
            pageBuilder: (sheet, _, __) => Align(
                alignment: Alignment.centerRight,
                child: Material(
                    child: SafeArea(
                        child: SizedBox(
                            width: math.min(380, MediaQuery.sizeOf(sheet).width * .64),
                            child: _layoutSheet(sheet))))))
        : await showModalBottomSheet<String>(context: context, useSafeArea: true, isScrollControlled: true, constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * .74), shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(26))), builder: _layoutSheet);
    if (action == null || !mounted || !_edit || generation != _loadGeneration) {
      return;
    }
    if (['copyCode', 'pasteCode', 'sync', 'import', 'export']
        .contains(action)) {
      await _transfer(action);
      return;
    }
    _checkpoint();
    setState(() {
      switch (action) {
        case 'profile-auto':
        case 'profile-linux':
        case 'profile-omarchy':
          _linuxOverride = switch (action) {
            'profile-linux' => ShortcutProfile.linux,
            'profile-omarchy' => ShortcutProfile.omarchy,
            _ => null,
          };
        case 'fn':
          _fnEnabled = !_fnEnabled;
          _editFn = false;
        case 'left':
          _leftHand = !_leftHand;
        case 'guard':
          _guard = !_guard;
        case 'reset':
          _resetPreset();
        case 'sticky':
          _sticky = !_sticky;
        case 'fade':
          _fade = !_fade;
        default:
          _selectPreset(action);
      }
    });
    _save();
  }

  Widget _outline(Rect rect, {bool valid = true}) => Positioned.fromRect(
      rect: rect.inflate(4),
      child: IgnorePointer(
          child: CustomPaint(
              painter: _KeyOutline(
                  valid ? const Color(0xff48a4ff) : Colors.redAccent))));

  Widget _grip(
      Map<String, Rect> members,
      void Function(String, Offset, bool) start,
      ValueChanged<Offset> update,
      void Function({bool cancel}) finish) {
    final box = members.values.reduce((a, b) => a.expandToInclude(b));
    final id = members.keys.first;
    final top = box.top >= 32 ? box.top - 35 : box.bottom - 3;
    return Positioned(
        key: ValueKey("grip-$id"),
        left: box.center.dx - 25,
        top: top,
        child: GestureDetector(
            key: ValueKey('group-$id'),
            behavior: HitTestBehavior.opaque,
            dragStartBehavior: DragStartBehavior.down,
            onPanStart: (e) => start(id, e.globalPosition, true),
            onPanUpdate: (e) => update(e.globalPosition),
            onPanEnd: (_) => finish(),
            onPanCancel: () => finish(cancel: true),
            child: SizedBox(
                width: 50,
                height: 36,
                child: Center(
                    child: Opacity(
                        opacity: _preview == null ? 1 : 0,
                        child: Container(
                            width: 36,
                            height: 18,
                            decoration: BoxDecoration(
                                color: const Color(0xff1679ee),
                                borderRadius: BorderRadius.circular(9)),
                            child: const RotatedBox(
                                quarterTurns: 1,
                                child: Icon(Icons.drag_indicator_rounded,
                                    color: Colors.white, size: 18))))))));
  }

  Widget _toolbar(_KeyLayout layout) {
    return Positioned(
        top: 6,
        left: 0,
        right: 0,
        child: Center(
            child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Material(
                    color: const Color(0xf524262a),
                    borderRadius: BorderRadius.circular(24),
                    child: IconTheme(
                        data:
                            const IconThemeData(color: Colors.white, size: 21),
                        child: Row(mainAxisSize: MainAxisSize.min, children: [
                          IconButton(
                              tooltip: widget.translate('Cancel'),
                              icon: const Icon(Icons.close),
                              onPressed: _cancelEdit),
                          IconButton(
                              tooltip: _t('Undo', '撤销'),
                              icon: const Icon(Icons.undo),
                              disabledColor: Colors.white30,
                              onPressed: _undo.isEmpty
                                  ? null
                                  : () => _history(_undo, _redo)),
                          IconButton(
                              tooltip: _t('Redo', '重做'),
                              icon: const Icon(Icons.redo),
                              disabledColor: Colors.white30,
                              onPressed: _redo.isEmpty
                                  ? null
                                  : () => _history(_redo, _undo)),
                          IconButton(
                              tooltip: _t('Select keys', '多选按键'),
                              icon: Icon(Icons.select_all,
                                  color: _selecting
                                      ? Colors.lightBlueAccent
                                      : Colors.white),
                              onPressed: () => setState(() {
                                    if (_selecting) {
                                      _clearSelection();
                                    } else {
                                      _selecting = true;
                                    }
                                  })),
                          if (_selecting) ...[
                            for (final horizontal in [true, false])
                              IconButton(
                                  tooltip: horizontal
                                      ? _t('Distribute horizontally', '水平等距')
                                      : _t('Distribute vertically', '垂直等距'),
                                  icon: Icon(horizontal
                                      ? Icons.horizontal_distribute
                                      : Icons.vertical_distribute),
                                  disabledColor: Colors.white30,
                                  onPressed: _selection.length < 2
                                      ? null
                                      : () => _distribute(layout, horizontal))
                          ] else ...[
                            IconButton(
                                tooltip: widget.translate('Add key'),
                                icon: const Icon(Icons.add),
                                onPressed: !_alternate && _spots.length < 40
                                    ? () => _editShortcut(null)
                                    : null),
                            IconButton(
                                tooltip: _t('Layouts and settings', '布局与设置'),
                                icon: const Icon(Icons.tune),
                                onPressed: _options),
                          ],
                          Padding(
                              padding: const EdgeInsets.only(right: 6),
                              child: IconButton.filled(
                                  style: IconButton.styleFrom(
                                      backgroundColor: const Color(0xff1679ee),
                                      foregroundColor: Colors.white),
                                  icon: Icon(Icons.check,
                                      semanticLabel: widget
                                          .translate('Finish editing keys')),
                                  onPressed: () => setVisible(true))),
                        ]))))));
  }
}

class _KeyOutline extends CustomPainter {
  const _KeyOutline(this.color);
  final Color color;
  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..addRRect(RRect.fromRectAndRadius(
          Offset.zero & size, const Radius.circular(18)));
    final pen = Paint()
      ..color = color
      ..strokeWidth = 1.5
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;
    for (final metric in path.computeMetrics()) {
      for (double i = 0; i < metric.length; i += 8) {
        canvas.drawPath(metric.extractPath(i, i + 4), pen);
      }
    }
  }

  @override
  bool shouldRepaint(_KeyOutline old) => old.color != color;
}
