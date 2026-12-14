import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'remote_shortcut.dart';
import 'shortcut_profile.dart';
import 'virtual_key_style.dart';

part 'key_shortcut_picker.dart';

String virtualKeyText(String text) => text;

class VirtualKeyConfig {
  VirtualKeyConfig(this.title, List<RemoteShortcut> steps,
      {this.icon, this.size = 49, this.opacity = .56, this.delayMs = 100})
      : steps = List.unmodifiable(steps);
  final String title;
  final List<RemoteShortcut> steps;
  final String? icon;
  final double size, opacity;
  final int delayMs;

  Map<String, dynamic> toJson() => {
        'title': title,
        if (icon != null) 'icon': icon,
        'steps': steps.map((s) => s.toJson()).toList(),
        'size': size,
        'opacity': opacity,
        'delayMs': delayMs,
      };

  factory VirtualKeyConfig.fromJson(Map<String, dynamic> json) {
    final steps = json['steps'] == null
        ? [RemoteShortcut.fromJson(json)]
        : (json['steps'] as List)
            .map((s) => RemoteShortcut.fromJson(s as Map<String, dynamic>))
            .toList();
    if (steps.isEmpty ||
        steps.length > 20 ||
        steps.any((s) => !remoteKeyLabels.containsKey(s.key))) {
      throw const FormatException('Invalid shortcut sequence');
    }
    double bounded(String name, double fallback, double min, double max) {
      final value = (json[name] as num?)?.toDouble() ?? fallback;
      return value.isFinite ? value.clamp(min, max).toDouble() : fallback;
    }

    return VirtualKeyConfig(json['title'] as String? ?? 'Key', steps,
        icon:
            keyIcons.containsKey(json['icon']) ? json['icon'] as String : null,
        size: bounded('size', 49, 44, 120),
        opacity: bounded('opacity', .56, .15, 1),
        delayMs: bounded('delayMs', 100, 0, 2000).round());
  }
}

class VirtualKeyEditResult {
  const VirtualKeyEditResult.save(this.config) : delete = false;
  const VirtualKeyEditResult.delete()
      : config = null,
        delete = true;
  final VirtualKeyConfig? config;
  final bool delete;
}

class VirtualKeyEditor extends StatefulWidget {
  const VirtualKeyEditor(
      {super.key,
      required this.initial,
      required this.canDelete,
      this.profile = ShortcutProfile.windows,
      this.terminal = false,
      this.fnLayer = false,
      this.onPreview,
      this.translate = virtualKeyText});
  final VirtualKeyConfig initial;
  final bool canDelete, terminal, fnLayer;
  final ShortcutProfile profile;
  final ValueChanged<VirtualKeyConfig>? onPreview;
  final String Function(String) translate;
  @override
  State<VirtualKeyEditor> createState() => _VirtualKeyEditorState();
}

class _VirtualKeyEditorState extends State<VirtualKeyEditor> {
  late final _title = TextEditingController(text: widget.initial.title);
  late final _steps = widget.initial.steps.toList();
  late double _size = widget.initial.size, _opacity = widget.initial.opacity;
  late int _delay = widget.initial.delayMs;
  int _selected = 0;
  late String? _icon = widget.initial.icon;
  bool _peek = false;
  VirtualKeyConfig get _config => VirtualKeyConfig(
      _title.text.trim().isEmpty ? 'Key' : _title.text.trim(), _steps,
      icon: _icon, size: _size, opacity: _opacity, delayMs: _delay);
  void _changeDraft(VoidCallback change) {
    setState(change);
    widget.onPreview?.call(_config);
  }

  Future<void> _dismiss() async {
    final zh = Localizations.localeOf(context).languageCode == 'zh';
    if (jsonEncode(_config.toJson()) != jsonEncode(widget.initial.toJson())) {
      final discard = await showDialog<bool>(
          context: context,
          builder: (c) => AlertDialog(
                  title: Text(zh ? '放弃未保存的修改？' : 'Discard unsaved changes?'),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(c, false),
                        child: Text(zh ? '继续编辑' : 'Keep editing')),
                    TextButton(
                        onPressed: () => Navigator.pop(c, true),
                        child: Text(zh ? '放弃' : 'Discard')),
                  ]));
      if (discard != true) return;
    }
    if (mounted) Navigator.pop(context);
  }

  Future<void> _choose(bool zh) async {
    FocusScope.of(context).unfocus();
    final result = await showModalBottomSheet<RemoteShortcut>(
        context: context,
        useSafeArea: true,
        isScrollControlled: true,
        showDragHandle: true,
        builder: (_) => _ShortcutPicker(zh, widget.profile, widget.terminal));
    if (!mounted || result == null) return;
    _changeDraft(() {
      if (_title.text == 'Key' || _title.text == _steps[_selected].title) {
        _title.text = result.title;
      }
      _steps[_selected] = result;
    });
  }

  Future<void> _chooseIcon(bool zh) async {
    final result = await showModalBottomSheet<String>(
        context: context,
        useSafeArea: true,
        showDragHandle: true,
        builder: (c) => SafeArea(
            child: SingleChildScrollView(
                child: Padding(
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                      TextButton.icon(
                          icon: const Icon(Icons.text_fields),
                          label: Text(zh ? '使用文字' : 'Use text'),
                          onPressed: () => Navigator.pop(c, '')),
                      Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          alignment: WrapAlignment.center,
                          children: [
                            for (final e in keyIcons.entries)
                              IconButton.filledTonal(
                                  tooltip: e.key,
                                  icon: Icon(e.value),
                                  onPressed: () => Navigator.pop(c, e.key))
                          ])
                    ])))));
    if (mounted && result != null) {
      _changeDraft(() => _icon = result.isEmpty ? null : result);
    }
  }

  @override
  void dispose() {
    _title.dispose();
    super.dispose();
  }

  void _change(
      {String? key, bool? ctrl, bool? alt, bool? shift, bool? command}) {
    final s = _steps[_selected];
    _changeDraft(() => _steps[_selected] = RemoteShortcut('', key ?? s.key,
        ctrl: ctrl ?? s.ctrl,
        alt: alt ?? s.alt,
        shift: shift ?? s.shift,
        command: command ?? s.command));
  }

  String _label(RemoteShortcut s) => [
        if (s.ctrl) 'Ctrl',
        if (s.alt) 'Alt',
        if (s.shift) 'Shift',
        if (s.command) widget.profile.meta,
        remoteKeyLabels[s.key] ?? s.key,
      ].join(' + ');

  void _move(int delta) {
    _changeDraft(() {
      final step = _steps.removeAt(_selected);
      _selected += delta;
      _steps.insert(_selected, step);
    });
  }

  @override
  Widget build(BuildContext context) {
    final step = _steps[_selected];
    final chinese = Localizations.localeOf(context).languageCode == 'zh';
    String t(String key) {
      final label = widget.translate(key);
      if (!chinese || label != key) return label;
      return const {
            'Edit key / macro': '编辑按键或宏',
            'Add key / macro': '添加按键或宏',
            'Key settings': '按键设置',
            'Key appearance': '按键外观',
            'Macro steps': '宏步骤',
            'Button label': '按键名称',
            'Key for step': '按键步骤',
            'Size': '大小',
            'Background opacity': '背景不透明度',
            'Steps run once, from top to bottom. Each step releases all its keys.':
                '从上到下执行一次，每步结束后松开所有按键。',
            'Add step': '添加步骤',
            'Move step up': '上移步骤',
            'Move step down': '下移步骤',
            'Delete step': '删除步骤',
            'Wait between steps': '步骤间隔',
            'Delete key': '删除按键',
            'Cancel': '取消',
            'Save': '保存',
          }[key] ??
          label;
    }

    Widget tab(String key) =>
        Tab(child: Text(t(key), textAlign: TextAlign.center, maxLines: 2));

    final colors = Theme.of(context).colorScheme;
    final dark = colors.brightness == Brightness.dark;
    final accent = dark ? const Color(0xff75b6ff) : const Color(0xff0065cf);
    final inset = colors.surfaceContainerHighest;
    final radius = BorderRadius.circular(14);
    final available = MediaQuery.sizeOf(context).height -
        MediaQuery.viewInsetsOf(context).bottom -
        MediaQuery.paddingOf(context).vertical;
    final compact = available < 460;
    Widget pane(List<Widget> children) => SingleChildScrollView(
        padding: EdgeInsets.symmetric(vertical: compact ? 6 : 16),
        child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: children));
    Widget caption(String text, [String? value]) => Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Row(children: [
          Expanded(
              child: Text(text,
                  style:
                      TextStyle(fontSize: 13, color: colors.onSurfaceVariant))),
          if (value != null)
            Text(value,
                style: TextStyle(color: accent, fontWeight: FontWeight.w600)),
        ]));
    InputDecoration field(IconData icon) => InputDecoration(
        prefixIcon: Icon(icon, size: 20, color: colors.onSurfaceVariant),
        filled: true,
        fillColor: inset,
        counterText: '',
        contentPadding:
            const EdgeInsets.symmetric(vertical: 14, horizontal: 12),
        enabledBorder: OutlineInputBorder(
            borderSide: BorderSide.none, borderRadius: radius),
        focusedBorder: OutlineInputBorder(
            borderSide: BorderSide(color: accent), borderRadius: radius));
    Widget modifier(String label, bool selected, VoidCallback toggle) =>
        Expanded(
            child: Semantics(
                selected: selected,
                button: true,
                child: Material(
                    color: selected ? accent.withValues(alpha: .16) : inset,
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                        side: BorderSide(
                            color: selected ? accent : Colors.transparent)),
                    child: InkWell(
                        onTap: toggle,
                        borderRadius: BorderRadius.circular(12),
                        child: SizedBox(
                            height: 46,
                            child: Center(
                                child: Text(label,
                                    style: TextStyle(
                                        color: selected
                                            ? accent
                                            : colors.onSurface,
                                        fontWeight: FontWeight.w600))))))));
    Widget keyControls() =>
        Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          caption(_steps.length == 1
              ? (chinese ? '触发按键' : 'Key')
              : "${t('Key for step')} ${_selected + 1}"),
          DropdownButtonFormField<String>(
              key: ValueKey('step-$_selected-${step.key}'),
              initialValue: step.key,
              isExpanded: true,
              menuMaxHeight: 360,
              borderRadius: radius,
              icon: const Icon(Icons.unfold_more_rounded, size: 20),
              decoration: field(Icons.keyboard_outlined).copyWith(
                  prefixIcon: IconButton(
                      tooltip: chinese ? '快捷键与录制' : 'Shortcuts and recording',
                      onPressed: () => _choose(chinese),
                      icon: Icon(Icons.bolt_rounded, color: accent))),
              items: remoteKeyLabels.entries
                  .map((e) =>
                      DropdownMenuItem(value: e.key, child: Text(e.value)))
                  .toList(),
              onChanged: (v) => _change(key: v)),
          SizedBox(height: compact ? 8 : 16),
          if (!compact) caption(chinese ? '组合键' : 'Modifiers'),
          Row(spacing: 8, children: [
            modifier('Ctrl', step.ctrl, () => _change(ctrl: !step.ctrl)),
            modifier('Alt', step.alt, () => _change(alt: !step.alt)),
            modifier('Shift', step.shift, () => _change(shift: !step.shift)),
            modifier(
                widget.profile.meta, step.command, () => _change(command: !step.command)),
          ]),
        ]);
    final pages = TabBarView(children: [
      pane([
        caption(t('Button label')),
        TextField(
            controller: _title,
            onChanged: (_) => widget.onPreview?.call(_config),
            maxLength: 16,
            decoration: field(Icons.short_text_rounded).copyWith(
                suffixIcon: IconButton(
                    tooltip: chinese ? '按键图标' : 'Key icon',
                    icon: Icon(keyIcons[_icon] ?? Icons.grid_view_rounded),
                    onPressed: () => _chooseIcon(chinese)))),
        SizedBox(height: compact ? 8 : 16),
        keyControls(),
        if (!compact)
          Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                  icon: const Icon(Icons.bolt_rounded, size: 18),
                  onPressed: () => _choose(chinese),
                  label:
                      Text(chinese ? '常用快捷键与录制' : 'Shortcuts and recording'))),
      ]),
      pane([
        Container(
            height: 132,
            alignment: Alignment.center,
            decoration: BoxDecoration(
                borderRadius: radius,
                gradient: const LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      Color(0xff264774),
                      Color(0xff639bd3),
                      Color(0xff9ccdc8)
                    ])),
            child: Container(
                width: _size,
                height: _size,
                alignment: Alignment.center,
                decoration: virtualKeyStyle(false, opacity: _opacity),
                child: _icon != null
                    ? Icon(keyIcons[_icon], color: Colors.white)
                    : ValueListenableBuilder<TextEditingValue>(
                        valueListenable: _title,
                        builder: (_, value, __) => Text(
                            value.text.trim().isEmpty
                                ? 'Key'
                                : value.text.trim(),
                            style: virtualKeyLabel,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis)))),
        const SizedBox(height: 14),
        if (!widget.fnLayer) ...[
          caption(t('Size'), '${_size.round()} pt'),
          Slider(
              activeColor: accent,
              key: const ValueKey('key-size'),
              value: _size,
              min: 44,
              max: 120,
              divisions: 76,
              label: '${_size.round()} pt',
              onChanged: (v) => _changeDraft(() => _size = v)),
        ] else
          Padding(
              padding: const EdgeInsets.only(bottom: 16),
              child: Text(chinese
                  ? '位置和大小与默认层共用'
                  : 'Position and size follow the base layer')),
        caption(t('Background opacity'), '${(_opacity * 100).round()}%'),
        Slider(
            activeColor: accent,
            key: const ValueKey('key-opacity'),
            value: _opacity,
            min: .15,
            max: 1,
            divisions: 85,
            label: '${(_opacity * 100).round()}%',
            onChanged: (v) => _changeDraft(() => _opacity = v)),
      ]),
      pane([
        Text(
            t('Steps run once, from top to bottom. Each step releases all its keys.'),
            style: TextStyle(fontSize: 13, color: colors.onSurfaceVariant)),
        const SizedBox(height: 12),
        for (var i = 0; i < _steps.length; i++)
          ListTile(
              dense: true,
              shape: RoundedRectangleBorder(borderRadius: radius),
              selectedColor: accent,
              selectedTileColor: accent.withValues(alpha: .12),
              selected: i == _selected,
              title: Text('${i + 1}. ${_label(_steps[i])}'),
              onTap: () => _changeDraft(() => _selected = i)),
        Wrap(spacing: 8, children: [
          TextButton.icon(
              onPressed: _steps.length < 20
                  ? () => _changeDraft(() {
                        _steps.add(const RemoteShortcut('', 'VK_ENTER'));
                        _selected = _steps.length - 1;
                      })
                  : null,
              icon: const Icon(Icons.add),
              label: Text(t('Add step'))),
          IconButton(
              tooltip: t('Move step up'),
              onPressed: _selected > 0 ? () => _move(-1) : null,
              icon: const Icon(Icons.arrow_upward)),
          IconButton(
              tooltip: t('Move step down'),
              onPressed: _selected + 1 < _steps.length ? () => _move(1) : null,
              icon: const Icon(Icons.arrow_downward)),
          IconButton(
              tooltip: t('Delete step'),
              onPressed: _steps.length > 1
                  ? () => _changeDraft(() {
                        _steps.removeAt(_selected);
                        _selected = 0;
                      })
                  : null,
              icon: const Icon(Icons.delete_outline)),
        ]),
        keyControls(),
        if (_steps.length > 1) ...[
          const SizedBox(height: 16),
          caption(t('Wait between steps'), '$_delay ms'),
          Slider(
              activeColor: accent,
              value: _delay.toDouble(),
              min: 0,
              max: 2000,
              divisions: 40,
              label: '$_delay ms',
              onChanged: (v) => _changeDraft(() => _delay = v.round())),
        ],
      ]),
    ]);
    void preview() {
      FocusScope.of(context).unfocus();
      widget.onPreview?.call(_config);
      setState(() => _peek = true);
    }

    final actions = Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: OverflowBar(
            alignment: widget.canDelete
                ? MainAxisAlignment.spaceBetween
                : MainAxisAlignment.end,
            spacing: 8,
            children: [
              if (widget.canDelete)
                TextButton(
                    onPressed: () => Navigator.pop(
                        context, const VirtualKeyEditResult.delete()),
                    style: TextButton.styleFrom(
                        foregroundColor: Theme.of(context).colorScheme.error),
                    child: Text(widget.fnLayer
                        ? (chinese ? '恢复默认' : 'Reset')
                        : t('Delete key'))),
              if (compact &&
                  widget.onPreview != null &&
                  MediaQuery.sizeOf(context).width >= 740)
                IconButton(
                    tooltip: chinese ? '在桌面预览' : 'Preview on desktop',
                    onPressed: preview,
                    icon: const Icon(Icons.visibility_outlined)),
              Wrap(spacing: 8, alignment: WrapAlignment.end, children: [
                TextButton(onPressed: _dismiss, child: Text(t('Cancel'))),
                FilledButton(
                    style: FilledButton.styleFrom(
                        backgroundColor: const Color(0xff086bd8),
                        foregroundColor: Colors.white,
                        minimumSize: const Size(92, 44),
                        shape: RoundedRectangleBorder(borderRadius: radius)),
                    onPressed: () => Navigator.pop(
                        context, VirtualKeyEditResult.save(_config)),
                    child: Text(t('Save'))),
              ]),
            ]));
    final wide = MediaQuery.orientationOf(context) == Orientation.landscape;
    if (_peek) {
      return PopScope(
          canPop: false,
          onPopInvokedWithResult: (popped, _) {
            if (!popped) setState(() => _peek = false);
          },
          child: Material(
              color: Colors.transparent,
              child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => setState(() => _peek = false),
                  child: Align(
                      alignment: Alignment.topCenter,
                      child: FilledButton.icon(
                          onPressed: () => setState(() => _peek = false),
                          icon: const Icon(Icons.edit_outlined),
                          label: Text(chinese ? '返回编辑' : 'Back to editor'))))));
    }
    return PopScope(
        canPop: false,
        onPopInvokedWithResult: (popped, _) {
          if (!popped) _dismiss();
        },
        child: DefaultTabController(
            length: 3,
            child: Dialog(
                alignment:
                    wide ? Alignment.centerRight : Alignment.bottomCenter,
                insetPadding:
                    const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(26)),
                clipBehavior: Clip.antiAlias,
                child: LayoutBuilder(
                    builder: (_, constraints) => SingleChildScrollView(
                        child: SizedBox(
                            width: wide
                                ? (MediaQuery.sizeOf(context).width * .53)
                                    .clamp(340.0, 456.0)
                                : 480,
                            height: constraints.maxHeight.clamp(320.0, 544.0),
                            child: Padding(
                                padding:
                                    const EdgeInsets.symmetric(horizontal: 18),
                                child: Column(children: [
                                  if (!compact)
                                    GestureDetector(
                                        behavior: HitTestBehavior.opaque,
                                        onVerticalDragEnd: (d) {
                                          if ((d.primaryVelocity ?? 0) > 120) {
                                            _dismiss();
                                          }
                                        },
                                        child: Padding(
                                            padding: const EdgeInsets.symmetric(
                                                vertical: 12),
                                            child: Row(children: [
                                              DecoratedBox(
                                                  decoration: BoxDecoration(
                                                      color: accent.withValues(
                                                          alpha: .14),
                                                      borderRadius: radius),
                                                  child: SizedBox.square(
                                                      dimension: 48,
                                                      child: Icon(
                                                          Icons
                                                              .keyboard_alt_outlined,
                                                          color: accent))),
                                              const SizedBox(width: 12),
                                              Expanded(
                                                  child: Column(
                                                      crossAxisAlignment:
                                                          CrossAxisAlignment
                                                              .start,
                                                      children: [
                                                    Text(
                                                        widget.fnLayer
                                                            ? (chinese
                                                                ? '编辑 Fn 按键'
                                                                : 'Edit Fn key')
                                                            : t(widget.canDelete
                                                                ? 'Edit key / macro'
                                                                : 'Add key / macro'),
                                                        style: const TextStyle(
                                                            fontWeight:
                                                                FontWeight.w600,
                                                            fontSize: 19)),
                                                    Text(
                                                        _steps
                                                            .map(_label)
                                                            .join('  →  '),
                                                        maxLines: 1,
                                                        overflow: TextOverflow
                                                            .ellipsis,
                                                        style: TextStyle(
                                                            fontSize: 13,
                                                            color: accent)),
                                                  ])),
                                              if (widget.onPreview != null)
                                                IconButton(
                                                    tooltip: chinese
                                                        ? '在桌面预览'
                                                        : 'Preview on desktop',
                                                    icon: const Icon(Icons
                                                        .visibility_outlined),
                                                    onPressed: preview),
                                            ]))),
                                  const SizedBox(height: 4),
                                  DecoratedBox(
                                      decoration: BoxDecoration(
                                          color: inset, borderRadius: radius),
                                      child: Padding(
                                          padding: const EdgeInsets.all(3),
                                          child: TabBar(
                                              indicator: BoxDecoration(
                                                  color: dark
                                                      ? const Color(0xff48484e)
                                                      : Colors.white,
                                                  borderRadius:
                                                      BorderRadius.circular(11),
                                                  boxShadow: const [
                                                    BoxShadow(
                                                        color: Colors.black12,
                                                        blurRadius: 3)
                                                  ]),
                                              indicatorSize:
                                                  TabBarIndicatorSize.tab,
                                              dividerColor: Colors.transparent,
                                              labelPadding:
                                                  const EdgeInsets.symmetric(
                                                      horizontal: 2),
                                              labelColor: colors.onSurface,
                                              unselectedLabelColor:
                                                  colors.onSurfaceVariant,
                                              labelStyle: const TextStyle(
                                                  fontSize: 13,
                                                  fontWeight: FontWeight.w600),
                                              onTap: (_) =>
                                                  FocusScope.of(context)
                                                      .unfocus(),
                                              tabs: [
                                                tab('Key settings'),
                                                tab('Key appearance'),
                                                tab('Macro steps')
                                              ]))),
                                  Expanded(child: pages),
                                  Divider(
                                      height: 1, color: colors.outlineVariant),
                                  actions,
                                ]))))))));
  }
}
