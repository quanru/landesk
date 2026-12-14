part of 'custom_key_overlay.dart';

const _modifiers = {'Ctrl': 'VK_CONTROL', 'Opt': 'VK_MENU', 'Cmd': 'Meta'};

const _modifierCodes = {'VK_CONTROL', 'VK_MENU', 'Meta', 'VK_SHIFT'};

class _KeyLayout {
  _KeyLayout(
      this.bounds, this.phone, this.portrait, this.positions, this.sideInset,
      {required this.leftHand, required this.aspect});
  final bool leftHand;
  final double aspect;
  double get ratio => aspect.isFinite && aspect > 0 ? aspect : 16 / 9;

  final Size bounds;
  final double sideInset;
  final bool phone, portrait;
  final Map<String, Offset> positions;
  final frames = <String, Rect>{};
  double get edge {
    if (portrait) return 20;
    final gutter = (bounds.width - bounds.height * ratio) / 2;
    return gutter >= unit + 20 ? 6 : sideInset;
  }

  double get unit => phone ? 48 : 64;

  Rect get toolbar => Rect.fromCenter(
      center: Offset(bounds.width / 2, 30),
      width: math.min(342, bounds.width),
      height: 56);
  void place(String id, int slot,
      {double? size, Offset? legacy, bool auto = false}) {
    if (slot > 11) slot = -1;
    final h = math.min(size ?? unit, bounds.shortestSide);
    final w = slot < 0
        ? h
        : portrait
            ? math.min(
                math.max(h, unit + 2), (bounds.width - 40).clamp(1, 600) / 6)
            : math.min(math.max(h, unit + 8), bounds.width / 8);
    final dx = bounds.width - w;
    final dy = bounds.height - h;
    final saved = positions[id] ?? legacy;
    double x, y;
    if (saved != null || slot < 0) {
      x = (saved?.dx ?? .5) * dx;
      y = (saved?.dy ?? .5) * dy;
    } else if (portrait) {
      final cell = math.min(unit + 2, (bounds.width - 40).clamp(1, 600) / 6);
      final edge = math.min(20.0, (bounds.width - 6 * cell) / 3);
      final margin = (bounds.height - bounds.width / ratio) / 2;
      x = switch (slot) {
        0 || 4 => edge,
        1 || 2 || 3 => dx - edge - (3 - slot) * cell,
        8 || 9 || 10 => edge + (slot - 8) * cell,
        _ => dx - edge - const {5: 0, 6: 2, 11: 1, 7: 0}[slot]! * cell,
      };
      final bottom = dy - (margin >= 2 * unit + 96 ? 44.0 : 12.0);
      y = switch (slot) {
        0 || 1 || 2 || 3 => math.max(6.0, margin - unit - 32),
        4 || 5 => math.min(bounds.height - margin + 32, bottom - unit - 16),
        _ => bottom,
      };
    } else {
      final cell = math.min(unit + 8, bounds.width / 8);
      final inset = math.min(edge, (bounds.width - 7 * cell) / 2);
      x = switch (slot) {
        0 || 4 => inset,
        1 || 2 || 3 => dx - inset,
        8 || 9 || 10 => inset + (slot - 8) * cell,
        _ => dx - inset - const {5: 3, 6: 2, 11: 1, 7: 0}[slot]! * cell,
      };
      y = switch (slot) {
        0 => 16,
        4 => dy / 2,
        1 ||
        2 ||
        3 =>
          math.max(0, (bounds.height - 4 * unit - 16) / 2) + (slot - 1) * unit,
        _ => dy - 16,
      };
    }
    final rect = Rect.fromLTWH(
        (leftHand ? dx - x : x).clamp(0, dx), y.clamp(0, dy), w, h);
    if (auto && saved == null) {
      final placed = free(rect);
      frames[id] = placed;
      commit({id: placed});
    } else {
      frames[id] = rect;
    }
  }

  void placeFn() {
    if (positions.containsKey('Fn')) {
      place('Fn', 4);
      return;
    }
    final wheel = frames['wheel'];
    final width = wheel?.width ??
        (portrait
            ? math.min(unit + 2, (bounds.width - 40).clamp(1, 600) / 6)
            : math.min(unit + 8, bounds.width / 8));
    final x = portrait
        ? edge + width + 16
        : wheel == null
            ? edge + width + 12
            : edge;
    final y = portrait
        ? wheel?.top ?? bounds.height * .68
        : wheel == null
            ? 16.0
            : (16 + wheel.top) / 2;
    final candidate =
        Rect.fromLTWH(leftHand ? bounds.width - x - width : x, y, width, unit);
    frames['Fn'] = fits({'Fn': candidate}) ? candidate : free(candidate);
  }

  Rect free(Rect rect) {
    final center = bounds.center(Offset.zero);
    bool clear(Rect r) =>
        !toolbar.overlaps(r) &&
        !frames.values.any((other) => other.inflate(6).overlaps(r));
    final candidates = <Rect>[];
    for (double y = 8; y + rect.height <= bounds.height; y += 12) {
      for (double x = 8; x + rect.width <= bounds.width; x += 12) {
        final r = rect.shift(Offset(x, y) - rect.topLeft);
        if (clear(r)) candidates.add(r);
      }
    }
    if (candidates.isEmpty) return rect;
    double score(Rect r) =>
        (r.center - center).distance +
        (portrait &&
                (r.center.dy - center.dy).abs() <
                    bounds.width / ratio / 2 + r.height / 2
            ? bounds.height
            : 0);
    return candidates.reduce((a, b) => score(a) < score(b) ? a : b);
  }

  Iterable<Map<String, Rect>> get groups sync* {
    final seen = <String>{};
    for (final id in frames.keys) {
      if (seen.contains(id)) continue;
      final members = group(id);
      seen.addAll(members.keys);
      if (members.length > 1) yield members;
    }
  }

  // Adjacency defines a group, so detaching a key needs no membership records.
  Map<String, Rect> group(String id) {
    final result = {id: frames[id]!};
    final queue = [frames[id]!];
    while (queue.isNotEmpty) {
      final a = queue.removeLast();
      frames.forEach((key, b) {
        if (result.containsKey(key)) return;
        final horizontal = (a.center.dy - b.center.dy).abs() < 1 &&
            ((a.center.dx - b.center.dx).abs() - (a.width + b.width) / 2)
                    .abs() <=
                8.1;
        final vertical = (a.center.dx - b.center.dx).abs() < 1 &&
            ((a.center.dy - b.center.dy).abs() - (a.height + b.height) / 2)
                    .abs() <=
                8.1;
        if (horizontal || vertical) {
          result[key] = b;
          queue.add(b);
        }
      });
    }
    return result;
  }

  bool fits(Map<String, Rect> moved) {
    final canvas = (Offset.zero & bounds).inflate(.01);
    return moved.values.every((r) =>
        canvas.contains(r.topLeft) &&
        canvas.contains(r.bottomRight) &&
        !toolbar.overlaps(r.deflate(2)) &&
        !frames.entries.any((e) =>
            !moved.containsKey(e.key) && r.deflate(.1).overlaps(e.value)));
  }

  // Drop on a seam to insert a single key. Try both ends before refusing the drop.
  Map<String, Rect>? _insert(String id, Rect key) {
    for (final entry in frames.entries) {
      if (entry.key == id) continue;
      for (final horizontal in [true, false]) {
        final r = entry.value;
        final seam = horizontal ? r.centerRight : r.bottomCenter;
        if ((key.center - seam).distance > 16) continue;
        final chain = group(entry.key)..remove(id);
        final tail = chain.entries
            .where((e) => horizontal
                ? e.value.left >= r.right - .1
                : e.value.top >= r.bottom - .1)
            .toList();
        if (tail.isEmpty) continue;
        final delta = horizontal ? Offset(key.width, 0) : Offset(0, key.height);
        for (final forward in [true, false]) {
          final result = <String, Rect>{
            id: Rect.fromCenter(
                center: seam + delta * (forward ? .5 : -.5),
                width: key.width,
                height: key.height),
            for (final e in chain.entries)
              if (tail.any((t) => t.key == e.key) == forward)
                e.key: e.value.shift(forward ? delta : -delta),
          };
          if (fits(result)) return result;
        }
      }
    }
    return null;
  }

  Map<String, Rect> drop(Map<String, Rect> moving, Offset delta) {
    final box = moving.values.reduce((a, b) => a.expandToInclude(b));

    double snapEdge(
        double start, double end, double d, double max, double inset) {
      if (start + d < inset + 8 && max - (end - start) >= inset * 2) {
        return inset - start;
      }
      if (end + d > max - inset - 8 && max - (end - start) >= inset * 2) {
        return max - inset - end;
      }
      return d.clamp(-start, math.max(-start, max - end));
    }

    delta = Offset(snapEdge(box.left, box.right, delta.dx, bounds.width, edge),
        snapEdge(box.top, box.bottom, delta.dy, bounds.height, 12));
    Map<String, Rect> shift(Offset d) =>
        moving.map((id, r) => MapEntry(id, r.shift(d)));
    if (moving.length == 1) {
      final insert = _insert(moving.keys.single, box.shift(delta));
      if (insert != null) return insert;
    }
    var result = shift(delta);
    var distance = 14.0;
    for (final a in moving.values) {
      for (final entry in frames.entries) {
        if (moving.containsKey(entry.key)) continue;
        final b = entry.value;
        final dx = Offset((a.width + b.width) / 2, 0);
        final dy = Offset(0, (a.height + b.height) / 2);
        for (final offset in [dx, -dx, dy, -dy]) {
          final target = b.center + offset - a.center;
          final error = (target - delta).distance;
          if (error >= distance) continue;
          final snapped = shift(target);
          if (fits(snapped)) {
            result = snapped;
            distance = error;
          }
        }
      }
    }
    if (distance < 14) return result;
    double x = 7, y = 7;
    for (final a in result.values) {
      for (final entry in frames.entries) {
        if (moving.containsKey(entry.key)) continue;
        final diff = entry.value.center - a.center;
        if (diff.dx.abs() < x.abs()) x = diff.dx;
        if (diff.dy.abs() < y.abs()) y = diff.dy;
      }
    }
    final aligned = shift(delta + Offset(x == 7 ? 0 : x, y == 7 ? 0 : y));
    return fits(aligned) ? aligned : result;
  }

  void commit(Map<String, Rect> moved) {
    moved.forEach((id, r) {
      positions[id] = Offset(
          (leftHand ? bounds.width - r.right : r.left) /
              math.max(1, bounds.width - r.width),
          r.top / math.max(1, bounds.height - r.height));
    });
  }
}
