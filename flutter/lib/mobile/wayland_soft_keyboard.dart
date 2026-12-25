import 'package:flutter/widgets.dart';

// Numeric padding causes iOS keyboards to insert a space before Chinese.
const _paddingChar = '\u200B';
final waylandKeyboardPadding = _paddingChar * 1024;

String sendWaylandKeyboardEdit(
  String previous,
  TextEditingValue edit, {
  bool terminalInput = false,
  required ValueChanged<String> sendKey,
  required ValueChanged<String> sendText,
}) {
  var text = edit.text;
  // Some IMEs commit a word and start composing the next in one update.
  if (!terminalInput &&
      edit.isComposingRangeValid &&
      !edit.composing.isCollapsed) {
    text = text.substring(0, edit.composing.start);
    if (!text.startsWith(previous)) return previous;
  }
  if (text == previous) return previous;

  var common = 0;
  if (text.startsWith(previous)) {
    common = previous.length;
  } else {
    if (previous.startsWith(waylandKeyboardPadding) &&
        text.startsWith(waylandKeyboardPadding)) {
      common = waylandKeyboardPadding.length;
    }
    final next = text.substring(common).characters.iterator;
    for (final character in previous.substring(common).characters) {
      if (!next.moveNext() || character != next.current) break;
      common += character.length;
    }
    // Preserve a real backspace, but never replay a whole replaced buffer.
    final removed = previous.substring(common);
    for (final character in removed.characters) {
      if (character == _paddingChar && removed.length > 1) continue;
      sendKey('VK_BACK');
    }
  }
  final added = text.substring(common);
  if (added.length == 1) {
    sendKey(added);
  } else if (added.isNotEmpty) {
    sendText(added);
  }
  return text;
}
