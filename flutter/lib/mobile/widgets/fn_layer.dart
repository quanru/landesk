part of 'custom_key_overlay.dart';

// ignore_for_file: invalid_use_of_protected_member
enum _FnMode { off, once, locked }

// The switch is local. Only a completed shortcut ever reaches the remote writer.
class _FnSwitch {
  _FnMode mode = _FnMode.off;
  int? pointer;
  Timer? _hold, _doubleTap;

  bool get active => pointer != null || mode != _FnMode.off;
  bool get locked => mode == _FnMode.locked;

  void down(int id) {
    if (pointer != null) return;
    pointer = id;
    _hold = Timer(const Duration(milliseconds: 300), () {
      if (!locked) mode = _FnMode.off;
    });
    if (_doubleTap?.isActive == true) {
      mode = _FnMode.locked;
    } else {
      mode = mode != _FnMode.off ? _FnMode.off : _FnMode.once;
    }
    _doubleTap?.cancel();
  }

  void up(int id) {
    if (id != pointer) return;
    pointer = null;
    _hold?.cancel();
    if (mode == _FnMode.once) {
      _doubleTap =
          Timer(const Duration(milliseconds: 320), () => _doubleTap = null);
    }
  }

  void consume() {
    if (!locked) mode = _FnMode.off;
    _doubleTap?.cancel();
  }

  void clear() {
    pointer = null;
    mode = _FnMode.off;
    _hold?.cancel();
    _doubleTap?.cancel();
  }
}

Map<String, VirtualKeyConfig> _readFnKeys(Map<String, dynamic> data) {
  final rows = data['fnKeys'];
  if (rows == null) return {};
  final keys = <String>{
    ..._modifiers.keys,
    'wheel',
    'mouse',
    for (var i = 0; i < (data['spots'] as List).length; i++) 'key$i'
  };
  if (rows is! Map<String, dynamic> || rows.length > keys.length) {
    throw const FormatException('Invalid Fn bindings');
  }
  return rows.map((id, value) {
    if (!keys.contains(id)) throw const FormatException('Unknown Fn key');
    final config = VirtualKeyConfig.fromJson(value as Map<String, dynamic>);
    if (config.title.length > 120) {
      throw const FormatException('Invalid Fn label');
    }
    return MapEntry(id, config);
  });
}

extension _FnLayer on CustomKeyOverlayState {
  bool get _showFn => _fnEnabled && !_minimal;
  bool get _alternate => _showFn && (_edit ? _editFn : _fn.active);

  VirtualKeyConfig _binding(String id) {
    final custom = _fnKeys[id];
    if (custom != null) return custom;
    VirtualKeyConfig face(RemoteShortcut shortcut) =>
        VirtualKeyConfig(shortcut.title, [shortcut], opacity: .84);
    VirtualKeyConfig primary(String name, String key) =>
        face(_profile.primary(name, key, terminal: _preset == 'terminal'));
    final spot =
        id.startsWith('key') ? _spots[int.parse(id.substring(3))] : null;
    final slot = spot?.slot;
    return switch (slot ?? id) {
      0 => face(_profile.screenshot(_t('Shot', '截图'))),
      1 => face(_profile.switchApp(_t('Switch', '切窗'))),
      2 => primary(_t('Copy', '复制'), 'VK_C'),
      3 => primary(_t('Paste', '粘贴'), 'VK_V'),
      6 => primary(_t('All', '全选'), 'VK_A'),
      11 => primary(_t('Save', '保存'), 'VK_S'),
      7 => face(RemoteShortcut(_t('Del', '删除'), 'VK_DELETE')),
      'Ctrl' => primary(_t('Undo', '撤销'), 'VK_Z'),
      'Opt' => face(_profile.redo(_t('Redo', '重做'))),
      'Cmd' => primary(_t('Find', '查找'), 'VK_F'),
      'wheel' => primary(_t('Zoom +', '放大'), 'VK_PLUS'),
      'mouse' => primary(_t('Zoom −', '缩小'), 'VK_MINUS'),
      _ => spot!.config,
    };
  }

  Widget _fnButton(BorderRadius corners) {
    final active = _alternate;
    final locked = !_edit && _fn.locked;
    return Semantics(
        button: true,
        selected: active,
        value: locked
            ? _t('Locked', '已锁定')
            : active
                ? _t('Active', '已启用')
                : '',
        hint: _t('Hold, tap once or double-tap to lock', '按住切层，轻点用一次，双击锁定'),
        child: Listener(
            behavior: HitTestBehavior.opaque,
            onPointerDown: (e) {
              if (_edit || _guard || _sending || _touches.isNotEmpty) return;
              _clearSticky();
              HapticFeedback.selectionClick();
              setState(() => _fn.down(e.pointer));
            },
            onPointerUp: (e) {
              if (e.pointer == _fn.pointer) setState(() => _fn.up(e.pointer));
            },
            onPointerCancel: (e) {
              if (e.pointer == _fn.pointer) setState(_fn.clear);
            },
            child: AnimatedContainer(
                duration: const Duration(milliseconds: 90),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                    borderRadius: corners,
                    color: active
                        ? const Color(0xff1478e6)
                        : Color.fromRGBO(23, 49, 76, _dim ? .35 : .88),
                    border:
                        Border.all(color: const Color(0x9969b4ff), width: .8)),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  if (locked)
                    const Icon(Icons.lock_rounded,
                        size: 13, color: Colors.white),
                  Text('Fn',
                      style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          color:
                              active ? Colors.white : const Color(0xff9ad1ff))),
                ]))));
  }

  Widget _fnFace(String id, BorderRadius corners) {
    final config = _draftFn == id ? _draft ?? _binding(id) : _binding(id);
    final icon = keyIcons[config.icon];
    return Listener(
        behavior: HitTestBehavior.opaque,
        onPointerDown: (event) {
          if (_edit || _guard || _sending || !_alternate) return;
          setState(_fn.consume);
          _send(config, fromFn: true);
        },
        child: Container(
            alignment: Alignment.center,
            padding: const EdgeInsets.symmetric(horizontal: 3),
            decoration: BoxDecoration(
                borderRadius: corners,
                color: Color.fromRGBO(17, 76, 138, _dim ? .38 : config.opacity),
                border: Border.all(color: const Color(0xaa8ac8ff), width: .8)),
            child: icon == null
                ? FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(config.title, style: virtualKeyLabel))
                : Icon(icon,
                    color: Colors.white,
                    size: 21,
                    semanticLabel: config.title)));
  }
}
