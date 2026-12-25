import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../../common.dart';
import '../../common/landesk_text.dart';
import '../../consts.dart';
import '../../models/model.dart';
import '../../models/input_model.dart';
import '../../models/platform_model.dart';
import 'custom_key_overlay.dart';
import 'remote_input_stack.dart';
import 'remote_session_sidebar.dart';
import 'remote_shortcut.dart';
import 'shortcut_profile.dart';
import 'window_overview.dart';
import 'app_mode_picker.dart';

/// Product controls live outside the upstream remote pointer and key listeners.
/// Their widget position stays stable when the toolbar or soft keyboard changes.
class LandeskRemoteControls extends StatefulWidget {
  const LandeskRemoteControls({super.key, required this.ffi, required this.child,
    required this.onKeyboard, required this.onOptions, required this.onActions,
    required this.onChat, required this.onClose, required this.keyboardOpen,
    required this.onHideKeyboard});

  final FFI ffi;
  final bool keyboardOpen;
  final Widget child;
  final VoidCallback onKeyboard, onHideKeyboard, onOptions, onActions, onChat, onClose;

  @override
  State<LandeskRemoteControls> createState() => _LandeskRemoteControlsState();
}

class _LandeskRemoteControlsState extends State<LandeskRemoteControls> {
  final keys = GlobalKey<CustomKeyOverlayState>();
  bool expanded = true;
  bool keysVisible = true;
  bool editingKeys = false;
  final _editorFocus = FocusNode(skipTraversal: true);
  FocusNode? _priorFocus;

  void _editingChanged(bool editing) {
    if (editing == editingKeys) return;
    if (editing) {
      _priorFocus = FocusManager.instance.primaryFocus;
      _editorFocus.requestFocus();
    } else {
      if (_priorFocus?.context != null) _priorFocus?.requestFocus();
      _priorFocus = null;
    }
    setState(() => editingKeys = editing);
  }

  @override
  void initState() {
    super.initState();
    widget.ffi.appMode.addListener(appModeChanged);
  }

  void appModeChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    widget.ffi.appMode.removeListener(appModeChanged);
    _editorFocus.dispose();
    super.dispose();
  }

  bool get canInput {
    final input = widget.ffi.inputModel;
    return !widget.ffi.closed && input.keyboardPerm && !input.isViewOnly &&
        !input.isViewCamera && input.keyboardInputAllowed;
  }

  Future<void> write(String name, bool down, {required bool ctrl,
    required bool alt, required bool shift, required bool command}) async {
    final input = widget.ffi.inputModel;
    if (down && (!canInput || input.ctrl || input.alt || input.shift || input.command)) {
      throw StateError('Remote keyboard is unavailable');
    }
    await bind.sessionInputKey(sessionId: widget.ffi.sessionId, name: name,
      down: down, press: false, ctrl: ctrl, alt: alt, shift: shift, command: command);
  }

  Future<void> shortcut(RemoteShortcut shortcut) => sendRemoteShortcut(shortcut, write);

  void apps() async {
    final appMode = widget.ffi.appMode;
    final wasExpanded = expanded;
    var opened = false;
    // The host should fit the window to the canvas with its toolbar collapsed.
    setState(() => expanded = false);
    await showModalBottomSheet<void>(context: context, isScrollControlled: true,
      constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.85),
      builder: (context) => AppModePicker(load: appMode.windows,
        loadThumbnail: appMode.thumbnail,
        selectedId: appMode.selected?.id,
        select: (window, fit, scale) async {
          await appMode.focus(window, fit: fit, contentScale: scale);
          opened = true;
        },
        chinese: Localizations.localeOf(context).languageCode == 'zh'));
    if (mounted && !opened) setState(() => expanded = wasExpanded);
  }

  void desktop() async {
    try {
      await widget.ffi.appMode.desktop();
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
    }
    if (mounted) setState(() {});
  }

  void overview({bool edit = false}) async {
    final platform = widget.ffi.ffiModel.pi.platform;
    final action = platform == kPeerPlatformMacOS ? macWindowOverview
        : platform == kPeerPlatformWindows ? windowsWindowOverview
        : decodeWindowOverview(await bind.sessionGetFlutterOption(
            sessionId: widget.ffi.sessionId, k: windowOverviewOption));
    if (!mounted) return;
    if (action == null || edit) {
      await showDialog<void>(context: context, builder: (_) => WindowOverviewSettings(
        initial: action, onSave: saveOverview,
      ));
      return;
    }
    try {
      await shortcut(action);
    } catch (_) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(translate('Could not send remote shortcut'))));
    }
  }

  Future<void> saveOverview(RemoteShortcut action) async {
    await bind.sessionSetFlutterOption(sessionId: widget.ffi.sessionId,
      k: windowOverviewOption, v: jsonEncode(action.toJson()));
  }

  @override
  Widget build(BuildContext context) => Obx(() {
    final model = widget.ffi.ffiModel;
    final ready = model.pi.isSet.isTrue && model.waitForFirstImage.isFalse;
    final enabled = ready && canInput;
    final canOpenControls = ready && !widget.ffi.closed &&
        widget.ffi.inputModel.keyboardPerm && !widget.ffi.inputModel.isViewOnly &&
        !widget.ffi.inputModel.isViewCamera;
    final requestKeyboard = canOpenControls && !enabled && model.pi.isWayland
        ? widget.onKeyboard : null;
    final keyboardOpen = widget.keyboardOpen;
    final showKeys = enabled && !keyboardOpen;
    Widget button(IconData icon, String label, VoidCallback? action,
        {bool selected = false, VoidCallback? onLongPress}) => RemoteRailButton(icon: icon,
      onLongPress: onLongPress,
      label: landeskText(context, translate(label)), onPressed: action, selected: selected);
    return RemoteSessionLayout(
      overlayRail: widget.ffi.appMode.selected != null,
      rail: !ready || (editingKeys && showKeys) ? null : !expanded || keyboardOpen
        ? RemoteEdgeControl(label: translate(keyboardOpen ? 'Hide' : 'Control Actions'),
            compact: !keyboardOpen,
            onHold: showKeys ? () => keys.currentState?.setVisible(!keysVisible) : null,
            icon: keyboardOpen ? Icons.keyboard_hide_outlined : Icons.chevron_left,
            onPressed: keyboardOpen ? widget.onHideKeyboard
                : () => setState(() => expanded = true))
        : RemoteActionRail(collapseLabel: translate('Hide'),
            onCollapse: () => setState(() => expanded = false), children: [
          button(Icons.keyboard_outlined, 'Keyboard', canOpenControls ? widget.onKeyboard : null),
          button(Icons.keyboard_alt_outlined, 'Virtual keys', enabled ? () {
            keys.currentState?.setVisible(!keysVisible);
          } : requestKeyboard, selected: keysVisible),
          button(Icons.edit_outlined, 'Edit layout', enabled ? () {
            setState(() => expanded = false);
            keys.currentState?.editLayout();
          } : requestKeyboard),
          button(Icons.window_outlined, 'All windows',
              enabled ? overview : requestKeyboard,
              onLongPress: canOpenControls && model.pi.platform == kPeerPlatformLinux
                  ? () => overview(edit: true) : null),
          if (widget.ffi.appMode.supported) ...[
            button(Icons.apps, 'Apps', canOpenControls ? apps : null),
            if (widget.ffi.appMode.selected != null)
              button(Icons.desktop_windows_outlined, 'Show desktop', desktop),
          ],
          if (bind.mainGetBuildinOption(key: kOptionHideToolbarKeyboardSettings) != 'Y')
            button(model.touchMode ? Icons.touch_app : Icons.mouse_outlined,
            model.touchMode ? 'Touch mode' : 'Mouse mode', canOpenControls ? () async {
              model.toggleTouchMode();
              setState(() {});
              await bind.mainSetLocalOption(key: kOptionTouchMode,
                value: model.touchMode ? 'Y' : 'N');
            } : null),
          if (bind.mainGetBuildinOption(key: kOptionHideToolbarDisplaySettings) != 'Y')
            button(Icons.settings_outlined, 'Display', widget.onOptions),
          button(Icons.chat_bubble_outline, 'Chat', widget.onChat),
          button(Icons.more_horiz, 'Control Actions', widget.onActions),
          button(Icons.close, 'Disconnect', widget.onClose),
        ]),
      child: RemoteInputStack(
        child: AbsorbPointer(absorbing: editingKeys, child: widget.child),
        controls: Focus(focusNode: _editorFocus, child: Offstage(
        offstage: !showKeys,
        child: SafeArea(child: CustomKeyOverlay(key: keys, active: showKeys,
          onEditingChanged: _editingChanged,
          onKeyboard: widget.onKeyboard,
          onVisibilityChanged: (value) {
            if (mounted && value != keysVisible) setState(() => keysVisible = value);
          },
          remoteAspect: model.rect?.size.aspectRatio ?? 16 / 9,
          profile: switch (model.pi.platform) {
            kPeerPlatformMacOS => ShortcutProfile.mac,
            kPeerPlatformLinux => model.pi.platformAdditions['landesk_super_shortcuts'] == true
                ? ShortcutProfile.omarchy : ShortcutProfile.linux,
            _ => ShortcutProfile.windows,
          },
          profileId: widget.ffi.id, translate: (text) => translate(text),
          send: shortcut, write: write,
          rightClick: () async {
            if (canInput) await widget.ffi.inputModel.tap(MouseButtons.right);
          },
          mouseScroll: (steps) async {
            if (canInput) await widget.ffi.inputModel.scroll(steps);
          },
        )),
      ))),
    );
  });
}
