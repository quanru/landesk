part of 'custom_key_overlay.dart';

// ignore_for_file: invalid_use_of_protected_member
extension _CustomKeyStorage on CustomKeyOverlayState {
  Future<File> _file() async {
    final filename = _filename;
    return File('${(await getApplicationSupportDirectory()).path}/$filename');
  }

  Future<void> _load() async {
    final generation = ++_loadGeneration;
    try {
      final windows = widget.profile == ShortcutProfile.windows;
      var file = await _file();
      if (!await file.exists()) {
        if (!windows) return;
        // Older versions used the Linux suffix for all non-Mac peers.
        file = File(file.path.replaceFirst(RegExp(r'_windows\.json$'), '_linux.json'));
        if (!await file.exists()) return;
      }
      final data =
          jsonDecode(await file.readAsString()) as Map<String, dynamic>;
      if (!mounted || generation != _loadGeneration) return;
      _readDocument(data);
    } catch (e) {
      debugPrint('CustomKeyOverlay using default layout: $e');
    } finally {
      if (mounted && generation == _loadGeneration) {
        setState(() => _loaded = true);
        _wake();
        widget.onEditingChanged?.call(false);
        widget.onVisibilityChanged?.call(_visible);
      }
    }
  }

  void _applyLayout(Map<String, dynamic> data) {
    final rows = (data['spots'] as List).cast<Map<String, dynamic>>();
    if (rows.length > 40) throw const FormatException('Too many keys');
    _fnKeys = _readFnKeys(data);
    _fnEnabled = data["fnEnabled"] != false;
    _portrait.clear();
    _landscape.clear();
    _spots = rows.map(_KeySpot.fromJson).toList();
    // Repair only the unedited inherited default T slot. Keep custom keys.
    if (!_spots.any((s) => s.config.steps.any((k) => k.key == 'VK_TAB'))) {
      for (final spot in _spots) {
        final steps = spot.config.steps;
        if (spot.config.title == 'T' &&
            spot.columnSlot == 0 &&
            steps.length == 1 &&
            steps.first.key == 'VK_T' &&
            !steps.first.ctrl &&
            !steps.first.alt &&
            !steps.first.shift &&
            !steps.first.command) {
          spot.config = VirtualKeyConfig(
              'Tab', [const RemoteShortcut('Tab', 'VK_TAB')],
              size: spot.config.size,
              opacity: spot.config.opacity,
              delayMs: spot.config.delayMs);
          break;
        }
      }
    }

    if (!data.containsKey('portrait')) {
      final defaults = _defaults();
      for (final spot in _spots) {
        for (final original in defaults) {
          if (spot.x == original.x &&
              spot.y == original.y &&
              spot.rightSlot == original.rightSlot &&
              spot.columnSlot == original.columnSlot &&
              spot.config.steps.first.key == original.config.steps.first.key) {
            spot.slot = original.slot;
            break;
          }
        }
      }
    }
    void restore(String name, Map<String, Offset> target) {
      final positions = data[name] ?? data['mousePositions'];
      if (positions is Map) {
        for (final id in [
          'Fn',
          'mouse',
          'wheel',
          'keyboard',
          ..._modifiers.keys,
          for (var i = 0; i < _spots.length; i++) 'key$i'
        ]) {
          final p = positions[id];
          if (p is List &&
              p.length == 2 &&
              p.every((v) => v is num && v.isFinite)) {
            target[id] = Offset(
              (p[0] as num).toDouble().clamp(0, 1),
              (p[1] as num).toDouble().clamp(0, 1),
            );
          }
        }
      }
    }

    restore('portrait', _portrait);
    restore('landscape', _landscape);
  }

  Map<String, dynamic> _layoutData() => {
        'fnEnabled': _fnEnabled,
        if (_fnKeys.isNotEmpty)
          'fnKeys': _fnKeys.map((id, key) => MapEntry(id, key.toJson())),
        'spots': _spots.map((s) => s.toJson()).toList(),
        'portrait': _portrait.map((id, p) => MapEntry(id, [p.dx, p.dy])),
        'landscape': _landscape.map((id, p) => MapEntry(id, [p.dx, p.dy])),
      };

  Map<String, dynamic> _document() => {
        ..._layoutData(),
        if (_linuxOverride != null) 'linuxProfile': _linuxOverride!.name,
        'visible': _visible,
        'leftHand': _leftHand,
        'guard': _guard,
        'sticky': _sticky,
        'fade': _fade,
        'preset': _preset,
        'layouts': _layouts,
      };

  void _readDocument(Map<String, dynamic> data) {
    _applyLayout(data);
    _layouts.clear();
    final bank = data['layouts'];
    if (bank is Map) {
      for (final name in _presetNames.keys) {
        if (bank[name] is Map<String, dynamic>) _layouts[name] = bank[name];
      }
    }
    _preset = _presetNames.containsKey(data['preset'])
        ? data['preset'] as String
        : 'general';
    _linuxOverride = switch (data['linuxProfile']) {
      'omarchy' => ShortcutProfile.omarchy,
      'linux' => ShortcutProfile.linux,
      _ => null,
    };
    _leftHand = data['leftHand'] == true;
    _guard = data['guard'] == true;
    _sticky = data['sticky'] == true;
    _fade = data['fade'] == true;
    _visible = data['visible'] != false;
  }

  Future<void> _save() {
    final destination = _file();
    final data = jsonEncode(_document());
    _pendingSave = _pendingSave.then((_) async {
      try {
        final file = await destination;
        await file.parent.create(recursive: true);
        final temporary = File('${file.path}.tmp');
        await temporary.writeAsString(data, flush: true);
        await temporary.rename(file.path);
      } catch (e) {
        debugPrint('CustomKeyOverlay layout save failed: $e');
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(widget.translate('Could not save key layout')),
            ),
          );
        }
      }
    });
    return _pendingSave;
  }
}
