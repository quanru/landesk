part of 'custom_key_overlay.dart';

// ignore_for_file: invalid_use_of_protected_member
extension _KeyEditActions on CustomKeyOverlayState {
  void _clearSelection() {
    _selection.clear();
    _selecting = false;
  }

  void _toggleSelection(String id) {
    HapticFeedback.selectionClick();
    setState(() {
      if (!_selection.remove(id)) _selection.add(id);
    });
  }

  void _history(List<String> from, List<String> to) {
    to.add(jsonEncode(_document()));
    setState(() => _restore(from.removeLast()));
    _save();
  }

  Iterable<Widget> _guides(_KeyLayout layout) sync* {
    final xs = <double>{}, ys = <double>{};
    for (final moved in _preview!.values) {
      for (final e in layout.frames.entries) {
        if (_preview!.containsKey(e.key)) continue;
        final d = moved.center - e.value.center;
        if (d.dx.abs() < .1) xs.add(moved.center.dx);
        if (d.dy.abs() < .1) ys.add(moved.center.dy);
      }
    }
    const line = IgnorePointer(child: ColoredBox(color: Color(0xc06bcaff)));
    for (final x in xs) {
      yield Positioned(left: x, top: 0, bottom: 0, width: 1, child: line);
    }
    for (final y in ys) {
      yield Positioned(top: y, left: 0, right: 0, height: 1, child: line);
    }
  }

  void _distribute(_KeyLayout layout, bool horizontal) {
    final entries =
        layout.frames.entries.where((e) => _selection.contains(e.key)).toList();
    if (entries.length < 2) return;
    double start(Rect r) => horizontal ? r.left : r.top;
    double length(Rect r) => horizontal ? r.width : r.height;
    entries.sort((a, b) => start(a.value).compareTo(start(b.value)));
    final box =
        entries.map((e) => e.value).reduce((a, b) => a.expandToInclude(b));
    final total = entries.fold<double>(0, (v, e) => v + length(e.value));
    final span = math.max(total, length(box));
    final available = horizontal ? layout.bounds.width : layout.bounds.height;
    final gap = (span - total) / (entries.length - 1);
    var offset = math.min(start(box), available - span);
    final result = <String, Rect>{};
    for (final e in entries) {
      final r = e.value;
      result[e.key] = Rect.fromCenter(
          center: horizontal
              ? Offset(offset + r.width / 2, box.center.dy)
              : Offset(box.center.dx, offset + r.height / 2),
          width: r.width,
          height: r.height);
      offset += length(r) + gap;
    }
    if (!layout.fits(result)) {
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(
          content: Text(_t(
              'Move the selection to a clear area first', '空间不足，请先移到空白区域'))));
      return;
    }
    _checkpoint();
    setState(() => layout.commit(result));
    HapticFeedback.lightImpact();
    _save();
  }

  Future<void> _quickMenu(String id) async {
    final index = id.startsWith('key') ? int.tryParse(id.substring(3)) : null;
    final generation = _loadGeneration;
    final choice = await showModalBottomSheet<String>(
        context: context,
        useSafeArea: true,
        isScrollControlled: true,
        builder: (sheet) => SafeArea(
                child: SingleChildScrollView(
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
              for (final entry in [
                if (index != null)
                  ('edit', Icons.edit_outlined, _t('Edit key', '编辑按键')),
                if (index != null && _spots.length < 40)
                  ('copy', Icons.copy_rounded, _t('Duplicate', '复制按键')),
                ('move', Icons.open_with, _t('Move or select more', '移动或多选')),
                if (index != null)
                  ('delete', Icons.delete_outline, _t('Delete key', '删除按键')),
              ])
                ListTile(
                    leading: Icon(entry.$2),
                    title: Text(entry.$3),
                    onTap: () => Navigator.pop(sheet, entry.$1))
            ]))));
    if (!mounted || !_edit || generation != _loadGeneration || choice == null) {
      return;
    }
    switch (choice) {
      case 'edit':
        await _editShortcut(index);
      case 'move':
        setState(() {
          _selecting = true;
          _selection.add(id);
        });
      case 'copy':
        _checkpoint();
        setState(() {
          _highlight = 'key${_spots.length}';
          final binding = _fnKeys['key$index'];
          if (binding != null) _fnKeys[_highlight!] = binding;
          _spots.add(_KeySpot(_spots[index!].config, .5, .5)..autoPlace = true);
        });
        await _save();
      case 'delete':
        await _applyKey(index, const VirtualKeyEditResult.delete());
    }
  }
}
