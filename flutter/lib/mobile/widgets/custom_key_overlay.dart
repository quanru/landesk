import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/gestures.dart' show DragStartBehavior;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:file_picker/file_picker.dart';
import 'package:path_provider/path_provider.dart';

import 'remote_shortcut.dart';
import 'shortcut_profile.dart';
import 'virtual_key_editor.dart';
import 'virtual_mouse_controls.dart';
import 'virtual_right_mouse_button.dart';
import 'virtual_key_style.dart';

part 'custom_key_storage.dart';
part 'custom_key_layout.dart';
part 'key_layout_editor.dart';
part 'key_layout_transfer.dart';
part 'key_edit_actions.dart';
part 'fn_layer.dart';

class _KeySpot {
  _KeySpot(this.config, this.x, this.y, {this.rightSlot, this.columnSlot});
  int? rightSlot, columnSlot;
  int slot = -1;
  bool autoPlace = false;
  VirtualKeyConfig config;
  double x, y; // normalized coordinates, 0..1

  Map<String, dynamic> toJson() => {
        ...config.toJson(),
        'slot': slot,
        if (autoPlace) 'autoPlace': true,
        'x': x,
        'y': y,
        if (rightSlot != null) 'rightSlot': rightSlot,
        if (columnSlot != null) 'columnSlot': columnSlot
      };

  factory _KeySpot.fromJson(Map<String, dynamic> j) => _KeySpot(
        VirtualKeyConfig.fromJson(j),
        (j['x'] as num?)?.toDouble() ?? .5,
        (j['y'] as num?)?.toDouble() ?? .5,
        rightSlot: j['rightSlot'] as int?,
        columnSlot: j['columnSlot'] as int?,
      )
        ..slot = (j['slot'] as int? ?? -1)
        ..autoPlace = j['autoPlace'] == true;
}

/// Place outside the remote pointer/gesture listeners so key touches stay local.
/// Keys stay down while touched. Visibility and editing are controlled by Operations.
/// Each peer keeps separate presets and orientation-specific key positions.
class CustomKeyOverlay extends StatefulWidget {
  const CustomKeyOverlay({
    super.key,
    required this.send,
    this.active = true,
    this.write,
    this.mouseScroll,
    this.rightClick,
    this.onKeyboard,
    this.profile = ShortcutProfile.mac,
    this.remoteAspect = 16 / 9,
    this.profileId = 'default',
    this.translate = virtualKeyText,
    this.onVisibilityChanged,
    this.onEditingChanged,
  });
  final Future<void> Function(RemoteShortcut) send;
  final RemoteKeyWriter? write;
  final Future<void> Function(int)? mouseScroll;
  final Future<void> Function()? rightClick;
  final VoidCallback? onKeyboard;
  final ValueChanged<bool>? onVisibilityChanged;
  final ValueChanged<bool>? onEditingChanged;
  final bool active;
  final ShortcutProfile profile;
  final double remoteAspect;
  final String profileId;
  final String Function(String) translate;

  @override
  State<CustomKeyOverlay> createState() => CustomKeyOverlayState();
}

class CustomKeyOverlayState extends State<CustomKeyOverlay>
    with WidgetsBindingObserver {
  bool get visible => _visible;
  int _loadGeneration = 0;
  bool _sticky = false, _fade = false, _dim = false;
  Timer? _idle;
  final _latched = <String, DateTime>{};
  final _locked = <String>{};
  final _pendingModifiers = <int, Timer>{};
  final _undo = <String>[], _redo = <String>[];
  final _fn = _FnSwitch();
  Map<String, VirtualKeyConfig> _fnKeys = {};
  bool _editFn = false, _fnEnabled = true;
  String? _draftFn;
  final _selection = <String>{};
  bool _selecting = false, _leftHand = false, _guard = false;
  VirtualKeyConfig? _draft;
  int? _draftIndex;
  bool _longDrag = false;
  String? _beforeEdit, _highlight;
  String _preset = 'general';
  final _layouts = <String, Map<String, dynamic>>{};
  bool get _minimal => _preset == 'minimal';
  bool get _zh => Localizations.localeOf(context).languageCode == 'zh';
  String _t(String en, String zh) => _zh ? zh : en;

  void _wake() {
    _idle?.cancel();
    if (_dim) setState(() => _dim = false);
    if (!_fade || _edit || !_visible || !widget.active) return;
    _idle = Timer(const Duration(seconds: 3), () {
      if (mounted && _touches.isEmpty) setState(() => _dim = true);
    });
  }

  void _clearSticky() {
    for (final timer in _pendingModifiers.values) {
      timer.cancel();
    }
    _pendingModifiers.clear();
    _latched.clear();
    _locked.clear();
  }

  void _checkpoint() {
    _redo.clear();
    if (_undo.length == 24) _undo.removeAt(0);
    _undo.add(jsonEncode(_document()));
    _highlight = null;
  }

  void _restore(String snapshot) {
    _preview = null;
    _moving = null;
    _highlight = null;
    _clearSelection();
    _readDocument(jsonDecode(snapshot) as Map<String, dynamic>);
  }

  void _cancelEdit() {
    final original = _beforeEdit;
    if (original != null) _restore(original);
    setVisible(_visible);
  }

  void setVisible(bool value) {
    if (!_loaded) return;
    _cancelled = true;
    _releaseKeys();
    setState(() {
      _visible = value;
      _edit = false;
      _editFn = false;
    });
    _undo.clear();
    _redo.clear();
    _clearSelection();
    _beforeEdit = null;
    _highlight = null;
    _wake();
    widget.onEditingChanged?.call(false);
    widget.onVisibilityChanged?.call(_visible);
    _save();
  }

  void editLayout() {
    if (!_loaded || _edit || _sending) return;
    _beforeEdit = jsonEncode(_document());
    _idle?.cancel();
    _dim = false;
    _releaseKeys();
    widget.onEditingChanged?.call(true);
    setState(() {
      _visible = true;
      _edit = true;
    });
    widget.onVisibilityChanged?.call(_visible);
  }

  @override
  void didUpdateWidget(covariant CustomKeyOverlay oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.active && !oldWidget.active) _wake();
    if (!widget.active && oldWidget.active) {
      _idle?.cancel();
      _cancelled = true;
      _releaseKeys();
    }
    if (oldWidget.profile != widget.profile ||
        oldWidget.profileId != widget.profileId) {
      _releaseKeys();
      _draft = null;
      _editFn = false;
      _fnEnabled = true;
      _fnKeys.clear();
      _undo.clear();
      _redo.clear();
      _clearSelection();
      _layouts.clear();
      _linuxOverride = null;
      _preset = 'general';
      _beforeEdit = null;
      _leftHand = _guard = false;
      _edit = _sticky = _fade = _dim = false;
      _idle?.cancel();
      _spots = _defaults();
      _portrait.clear();
      _landscape.clear();
      _visible = true;
      _loaded = false;
      _load();
    }
  }

  bool _cancelled = false;
  RemoteHeldKeys? _heldKeys;
  final Map<int, String> _touches = {};

  Future<void> _releaseKeys({bool keepFn = false}) async {
    if (!keepFn) _fn.clear();
    _preview = null;
    _moving = null;
    _clearSticky();
    _touches.clear();
    await _heldKeys?.releaseAll();
    if (mounted) setState(() {});
  }

  void _pressKey(int pointer, RemoteShortcut key) {
    if (_guard || _edit || _sending || _heldKeys == null) return;
    if (_sticky) {
      if (_modifierCodes.contains(key.key)) {
        setState(() => _touches[pointer] = key.key);
        // A tap must not send a bare Meta key and open the remote Start menu.
        _pendingModifiers[pointer] =
            Timer(const Duration(milliseconds: 350), () {
          _pendingModifiers.remove(pointer);
          _heldKeys!.press(pointer, key);
        });
        return;
      } else {
        for (final entry in _pendingModifiers.entries) {
          entry.value.cancel();
          final code = _touches[entry.key]!;
          _heldKeys!.press(entry.key, RemoteShortcut(code, code));
        }
        _pendingModifiers.clear();
        key = RemoteShortcut(key.title, key.key,
            ctrl: key.ctrl || _latched.containsKey('VK_CONTROL'),
            command: key.command || _latched.containsKey('Meta'),
            alt: key.alt || _latched.containsKey('VK_MENU'),
            shift: key.shift || _latched.containsKey('VK_SHIFT'));
        _latched.removeWhere((code, _) => !_locked.contains(code));
      }
    }
    setState(() => _touches[pointer] = key.key);
    _heldKeys!.press(pointer, key);
  }

  void _releaseKey(int pointer, {bool cancelled = false}) {
    final pending = _pendingModifiers.remove(pointer);
    pending?.cancel();
    final code = _touches[pointer];
    final now = DateTime.now();
    if (!cancelled && pending != null && code != null) {
      final previous = _latched[code];
      if (previous == null) {
        _latched[code] = now;
      } else if (!_locked.contains(code) &&
          now.difference(previous).inMilliseconds < 350) {
        _locked.add(code);
      } else {
        _locked.remove(code);
        _latched.remove(code);
      }
      HapticFeedback.selectionClick();
    }
    if (_touches.containsKey(pointer)) {
      setState(() => _touches.remove(pointer));
    }
    // An earlier bridge error may clear visual state while this pointer's down
    // is still queued. Always enqueue its up to avoid leaving that key held.
    _heldKeys?.release(pointer);
  }

  ShortcutProfile? _linuxOverride;
  ShortcutProfile get _profile => widget.profile.isLinux
      ? _linuxOverride ?? widget.profile
      : widget.profile;

  String get _filename =>
      'landesk_native/virtual_keys/${base64Url.encode(utf8.encode(widget.profileId))}_${widget.profile.isLinux ? 'linux' : widget.profile.name}.json';
  final _portrait = <String, Offset>{};
  final _landscape = <String, Offset>{};
  Map<String, Rect>? _moving;
  Offset? _origin;
  Map<String, Rect>? _preview;
  bool _validDrop = true;
  bool _sending = false;
  bool _sendingMacro = false;
  bool _loaded = false;
  Future<void> _pendingSave = Future.value();
  late List<_KeySpot> _spots = _defaults();
  bool _edit = false;
  bool _visible = true;

  List<_KeySpot> _defaults() {
    _KeySpot key(
      String title,
      String code,
      double x,
      double y, {
      int? rightSlot,
      int? columnSlot,
      bool command = false,
      bool ctrl = false,
      bool alt = false,
    }) =>
        _KeySpot(
          VirtualKeyConfig(
            title,
            [
              RemoteShortcut(title, code,
                  command: command, ctrl: ctrl, alt: alt)
            ],
            size: 64,
            opacity: .60,
          ),
          x,
          y,
          rightSlot: rightSlot,
          columnSlot: columnSlot,
        );
    final defaults = [
      key('Esc', 'VK_ESCAPE', .0, .0),
      key('Tab', 'VK_TAB', .98, .26, columnSlot: 0),
      key('C', 'VK_C', .98, .26, columnSlot: 1),
      key('V', 'VK_V', .98, .26, columnSlot: 2),
      key('Space', 'VK_SPACE', .98, .83, rightSlot: 2),
      key('Enter', 'VK_ENTER', .98, .83, rightSlot: 1),
      key('Back', 'VK_BACK', .98, .83, rightSlot: 0),
    ];
    // Preserve the original slot IDs across edits and preset switches.
    for (var i = 0; i < defaults.length; i++) {
      defaults[i].slot = const [0, 1, 2, 3, 6, 11, 7][i];
    }
    return defaults;
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (widget.write != null) {
      _heldKeys = RemoteHeldKeys(
        widget.write!,
        onError: (error) {
          debugPrint('Remote held key failed: $error');
          if (mounted) {
            setState(() {
              _clearSticky();
              _touches.clear();
            });
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(
                  widget.translate('Could not send remote shortcut'),
                ),
              ),
            );
          }
        },
      );
    }
    _load();
  }

  @override
  void didChangeMetrics() {
    // Rotation, window resizing and the software keyboard must never leave a
    // modifier held at its previous screen position.
    _cancelled = true;
    _releaseKeys();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) {
      _cancelled = true;
      _releaseKeys();
    }
  }

  @override
  void dispose() {
    _cancelled = true;
    _releaseKeys();
    _idle?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  Future<void> _send(VirtualKeyConfig config, {bool fromFn = false}) async {
    if (_guard || _sending || _touches.isNotEmpty) return;
    _cancelled = false;
    setState(() {
      _sending = true;
      _sendingMacro = config.steps.length > 1;
    });
    try {
      await _releaseKeys(keepFn: fromFn);
      await sendRemoteMacro(
        config.steps,
        config.delayMs,
        widget.send,
        cancelled: () => !mounted || _cancelled,
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(widget.translate('Could not send remote shortcut')),
          ),
        );
      }
      debugPrint('Remote shortcut failed: $e');
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _editShortcut(int? index, {String? fnId}) async {
    final generation = _loadGeneration;
    await _releaseKeys();
    if (!mounted || !_edit) return;
    _draftIndex = index;
    _draftFn = fnId;
    final result = await showDialog<VirtualKeyEditResult>(
      barrierDismissible: false,
      barrierColor: Colors.black26,
      context: context,
      builder: (_) => VirtualKeyEditor(
        fnLayer: fnId != null,
        initial: fnId != null
            ? _binding(fnId)
            : index == null
                ? VirtualKeyConfig('Key', [
                    const RemoteShortcut('Key', 'VK_ESCAPE'),
                  ])
                : _spots[index].config,
        canDelete: fnId != null ? _fnKeys.containsKey(fnId) : index != null,
        profile: _profile,
        terminal: _preset == 'terminal',
        onPreview: (draft) {
          if (mounted && _edit && generation == _loadGeneration) {
            setState(() => _draft = draft);
          }
        },
        translate: widget.translate,
      ),
    );
    if (mounted) {
      setState(() {
        _draft = null;
        _draftFn = null;
      });
    }
    if (result == null || !mounted || !_edit || generation != _loadGeneration) {
      return;
    }
    if (fnId != null) {
      _checkpoint();
      setState(() {
        if (result.delete) {
          _fnKeys.remove(fnId);
        } else {
          _fnKeys[fnId] = result.config!;
        }
      });
      await _save();
      return;
    }
    await _applyKey(index, result);
  }

  Future<void> _applyKey(int? index, VirtualKeyEditResult result) async {
    _checkpoint();
    setState(() {
      if (result.delete) {
        _spots.removeAt(index!);
        for (final positions in <Map<String, dynamic>>[
          _portrait,
          _landscape,
          _fnKeys
        ]) {
          for (var i = index; i < _spots.length; i++) {
            final next = positions.remove('key${i + 1}');
            positions.remove('key$i');
            if (next != null) positions['key$i'] = next;
          }
          positions.remove('key${_spots.length}');
        }
      } else if (index == null) {
        _highlight = 'key${_spots.length}';
        _spots.add(_KeySpot(result.config!, .5, .5)..autoPlace = true);
      } else {
        _spots[index].config = result.config!;
      }
    });
    await _save();
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, bounds) {
          if (!_loaded || !widget.active) return const SizedBox.expand();
          final phone = MediaQuery.sizeOf(context).shortestSide < 600;
          final portrait =
              MediaQuery.orientationOf(context) == Orientation.portrait;
          final view = View.of(context);
          final safeSide = math.min(view.padding.left, view.padding.right) /
              view.devicePixelRatio;
          final layout = _KeyLayout(bounds.biggest, phone, portrait,
              portrait ? _portrait : _landscape, math.max(28.0, 44 - safeSide),
              leftHand: _leftHand, aspect: widget.remoteAspect);
          if (widget.mouseScroll != null) layout.place('wheel', 4);
          if (widget.rightClick != null) layout.place('mouse', 5);
          if (_minimal && widget.onKeyboard != null) {
            layout.place('keyboard', -1, legacy: const Offset(.5, .94));
          }
          var slot = 8;
          for (final name in _minimal ? const <String>[] : _modifiers.keys) {
            layout.place(name, slot++);
          }
          for (var i = 0; i < _spots.length; i++) {
            final spot = _spots[i];
            final config =
                _draftIndex == i ? _draft ?? spot.config : spot.config;
            layout.place('key$i', spot.slot,
                size: phone ? math.max(44.0, config.size * .75) : config.size,
                auto: spot.autoPlace,
                legacy: spot.slot < 0 && !spot.autoPlace
                    ? Offset(spot.x, spot.y)
                    : null);
          }

          if (_showFn) layout.placeFn();
          final display = {...layout.frames, ...?_preview};
          void start(String id, Offset point, bool group) {
            _origin = point;
            if (_selecting && !_selection.contains(id)) {
              setState(() => _selection.add(id));
            }
            _moving = _selecting
                ? {
                    for (final key in _selection)
                      if (layout.frames.containsKey(key))
                        key: layout.frames[key]!
                  }
                : group
                    ? layout.group(id)
                    : {id: layout.frames[id]!};
            HapticFeedback.selectionClick();
          }

          void update(Offset point) {
            if (_moving == null || _origin == null) return;
            final delta = point - _origin!;
            if (_preview == null && delta.distance < 4) return;
            final next = layout.drop(_moving!, delta);
            setState(() {
              _validDrop = layout.fits(next);
              _preview = next;
            });
          }

          void finish({bool cancel = false}) {
            final moved = _preview;
            final commit =
                !cancel && moved != null && _validDrop && _moving != null;
            setState(() {
              if (commit) {
                _checkpoint();
                layout.commit(moved);
                HapticFeedback.lightImpact();
              }
              _preview = null;
              _moving = null;
            });
            if (commit) _save();
          }

          BorderRadius corners(String id) {
            final rect = display[id]!;
            bool joins(Offset p) => display.values.any((r) => r.contains(p));
            final left = joins(rect.centerLeft - const Offset(1, 0));
            final right = joins(rect.centerRight + const Offset(1, 0));
            final top = joins(rect.topCenter - const Offset(0, 1));
            final bottom = joins(rect.bottomCenter + const Offset(0, 1));
            const radius = Radius.circular(14);
            return BorderRadius.only(
              topLeft: left || top ? Radius.zero : radius,
              topRight: right || top ? Radius.zero : radius,
              bottomLeft: left || bottom ? Radius.zero : radius,
              bottomRight: right || bottom ? Radius.zero : radius,
            );
          }

          Widget control(String id, Widget child,
              {VoidCallback? tap, Key? key}) {
            final rect = display[id]!;
            if (_alternate && id != 'Fn') {
              child = _fnFace(id, corners(id));
              tap = _edit ? () => _editShortcut(null, fnId: id) : null;
            }
            return Positioned.fromRect(
                rect: rect,
                child: GestureDetector(
                  key: key,
                  dragStartBehavior: DragStartBehavior.down,
                  behavior: HitTestBehavior.opaque,
                  onTap: _guard && !_edit
                      ? null
                      : _edit && _selecting
                          ? () => _toggleSelection(id)
                          : tap,
                  onLongPress: !_guard &&
                          !_edit &&
                          !_sending &&
                          widget.write == null &&
                          key != null
                      ? editLayout
                      : null,
                  onPanStart:
                      _edit ? (e) => start(id, e.globalPosition, false) : null,
                  onPanUpdate: _edit ? (e) => update(e.globalPosition) : null,
                  onPanEnd: _edit ? (_) => finish() : null,
                  onPanCancel: _edit
                      ? () {
                          if (_preview != null) finish(cancel: true);
                        }
                      : null,
                  onLongPressStart: _edit
                      ? (e) {
                          _longDrag = false;
                          start(id, e.globalPosition, true);
                        }
                      : null,
                  onLongPressMoveUpdate: _edit
                      ? (e) {
                          if (e.offsetFromOrigin.distance > 5) _longDrag = true;
                          update(e.globalPosition);
                        }
                      : null,
                  onLongPressEnd: _edit
                      ? (_) {
                          final menu =
                              !_longDrag && _preview == null && !_selecting;
                          finish();
                          if (menu) {
                            if (_alternate && id != 'Fn') {
                              _editShortcut(null, fnId: id);
                            } else {
                              _quickMenu(id);
                            }
                          }
                        }
                      : null,
                  child: AbsorbPointer(
                      absorbing: _guard && !_edit,
                      child: IgnorePointer(
                          ignoring: _edit && (id == "wheel" || id == "mouse"),
                          child: child)),
                ));
          }

          Widget face(String id, String label, String code,
              {double opacity = .68, IconData? icon}) {
            final held =
                _touches.containsValue(code) || _latched.containsKey(code);
            return AnimatedContainer(
              duration: const Duration(milliseconds: 80),
              alignment: Alignment.center,
              decoration: virtualKeyStyle(held,
                  opacity: _edit && _draft == null
                      ? .90
                      : _dim
                          ? .30
                          : opacity,
                  corners: id == "draft" ? null : corners(id)),
              child: _locked.contains(code)
                  ? FittedBox(
                      child: Row(mainAxisSize: MainAxisSize.min, children: [
                      const Icon(Icons.lock, size: 12, color: Colors.white),
                      Text(label, style: virtualKeyLabel)
                    ]))
                  : icon == null
                      ? FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(label, style: virtualKeyLabel))
                      : Icon(icon,
                          color: Colors.white, size: 21, semanticLabel: label),
            );
          }

          return Listener(
              onPointerDown: (_) {
                if (!_edit) _wake();
              },
              onPointerUp: (_) {
                if (!_edit) _wake();
              },
              child: Stack(children: [
                if (_edit)
                  Positioned.fill(
                      child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: () => setState(() {
                                _highlight = null;
                                _clearSelection();
                              }))),
                if (_visible) ...[
                  if (_showFn)
                    control('Fn', _fnButton(corners('Fn')),
                        tap: _edit
                            ? () => setState(() => _editFn = !_editFn)
                            : null),
                  if (widget.mouseScroll != null)
                    control(
                        'wheel',
                        VirtualMouseControls(
                          scroll: widget.mouseScroll!,
                          translate: widget.translate,
                          editing: _edit,
                          opacity: _edit
                              ? .90
                              : _dim
                                  ? .30
                                  : .68,
                          embeddedCorners: corners('wheel'),
                        )),
                  if (widget.rightClick != null)
                    control(
                        'mouse',
                        VirtualRightMouseButton(
                          onTap: widget.rightClick!,
                          editing: _edit,
                          opacity: _edit
                              ? .90
                              : _dim
                                  ? .30
                                  : .68,
                          embeddedCorners: corners('mouse'),
                        )),
                  if (_minimal && widget.onKeyboard != null)
                    control(
                        'keyboard',
                        face('keyboard', widget.translate('Keyboard'),
                            'keyboard',
                            icon: Icons.keyboard_outlined),
                        tap: _edit ? null : widget.onKeyboard),
                  if (!_minimal)
                    for (final entry in _modifiers.entries)
                      control(
                          entry.key,
                          Semantics(
                              button: true,
                              selected: _touches.containsValue(entry.value) ||
                                  _latched.containsKey(entry.value),
                              child: Listener(
                                onPointerDown: (event) => _pressKey(
                                    event.pointer,
                                    RemoteShortcut(entry.key, entry.value)),
                                onPointerUp: (event) =>
                                    _releaseKey(event.pointer),
                                onPointerCancel: (event) =>
                                    _releaseKey(event.pointer, cancelled: true),
                                child: face(
                                    entry.key,
                                    switch (entry.key) {
                                      'Cmd' => _profile.meta,
                                      'Opt' when _profile != ShortcutProfile.mac => 'Alt',
                                      _ => entry.key,
                                    },
                                    entry.value),
                              ))),
                  ...List.generate(_spots.length, (i) {
                    final spot = _spots[i];
                    final config =
                        _draftIndex == i ? _draft ?? spot.config : spot.config;
                    return control(
                        'key$i',
                        Listener(
                          onPointerDown: (event) {
                            if (spot.config.steps.length == 1) {
                              _pressKey(event.pointer, spot.config.steps.first);
                            }
                          },
                          onPointerUp: (event) => _releaseKey(event.pointer),
                          onPointerCancel: (event) =>
                              _releaseKey(event.pointer, cancelled: true),
                          child: face('key$i', widget.translate(config.title),
                              spot.config.steps.first.key,
                              opacity: config.opacity,
                              icon: keyIcons[config.icon] ??
                                  switch ((spot.slot, config.title)) {
                                    (11, 'Enter') => Icons.keyboard_return,
                                    (7, 'Back') => Icons.backspace_outlined,
                                    _ => null,
                                  }),
                        ),
                        key: ValueKey('virtual-key-$i'), tap: () {
                      if (_edit) {
                        _editShortcut(i);
                      } else if (widget.write == null ||
                          spot.config.steps.length > 1) {
                        _send(spot.config);
                      }
                    });
                  }),
                ],
                if (_visible && _guard && !_edit)
                  Align(
                      alignment: Alignment.topCenter,
                      child: Material(
                          color: const Color(0xee242428),
                          borderRadius: BorderRadius.circular(24),
                          child: TextButton.icon(
                              onPressed: () => HapticFeedback.selectionClick(),
                              onLongPress: () {
                                HapticFeedback.selectionClick();
                                setState(() => _guard = false);
                                _save();
                              },
                              icon: const Icon(Icons.lock_outline, size: 18),
                              label: Text(_t('Hold to unlock', '长按解锁'))))),
                if (_draft != null && _draftIndex == null && _draftFn == null)
                  Positioned.fromRect(
                      rect: layout.free(
                          Rect.fromLTWH(0, 0, _draft!.size, _draft!.size)),
                      child: face('draft', _draft!.title, '',
                          opacity: _draft!.opacity,
                          icon: keyIcons[_draft!.icon])),
                if (_edit && !_sending && _draft == null) ...[
                  if (_preview != null && _validDrop) ..._guides(layout),
                  for (final id in _selection)
                    if (display.containsKey(id)) _outline(display[id]!),
                  if (!_selecting)
                    for (final members in layout.groups) ...[
                      if (_preview == null)
                        _outline(members.values
                            .reduce((a, b) => a.expandToInclude(b))),
                      _grip(members, start, update, finish),
                    ],
                  if (_preview != null)
                    for (final r in _preview!.values)
                      _outline(r, valid: _validDrop)
                  else if (_highlight != null &&
                      display.containsKey(_highlight))
                    _outline(display[_highlight]!),
                  if (portrait && bounds.maxHeight > 640)
                    Positioned(
                        top: 64,
                        left: 0,
                        right: 0,
                        child: IgnorePointer(
                            child: Text(
                                _selecting
                                    ? _t(
                                        'Selected: ${_selection.length} · Drag to move',
                                        '已选 ${_selection.length} 个 · 拖动任一选中键移动')
                                    : _alternate
                                        ? _t(
                                            'Fn layer · Tap a key to customize',
                                            'Fn 层 · 点按改键 · 再点 Fn 返回')
                                        : _t(
                                            'Tap to edit · Hold for more · Drag to move',
                                            '轻点改键 · 长按更多 · 拖蓝色把手移动整组'),
                                textAlign: TextAlign.center,
                                style: const TextStyle(
                                    fontSize: 12, color: Colors.white70)))),
                  _toolbar(layout),
                ],
                if (_sending && _sendingMacro)
                  Positioned(
                    top: 6,
                    left: 60,
                    child: ElevatedButton.icon(
                      onPressed: () => setState(() => _cancelled = true),
                      icon: const Icon(Icons.stop),
                      label: Text(
                        widget
                            .translate(_cancelled ? 'Stopping…' : 'Stop macro'),
                      ),
                    ),
                  ),
              ]));
        },
      );
}
