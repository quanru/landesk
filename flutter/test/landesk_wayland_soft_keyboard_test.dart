import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_hbb/mobile/wayland_soft_keyboard.dart';

void main() {
  final padding = waylandKeyboardPadding;
  late String previous;
  final events = <String>[];

  setUp(() {
    previous = padding;
    events.clear();
  });

  void edit(String text,
      {int? composingFrom, bool replaceAll = false, bool terminal = false}) {
    previous = sendWaylandKeyboardEdit(
      previous,
      TextEditingValue(
        text: replaceAll ? text : padding + text,
        composing: composingFrom != null
            ? TextRange(
                start: padding.length + composingFrom,
                end: padding.length + text.length)
            : TextRange.empty,
      ),
      terminalInput: terminal,
      sendKey: events.add,
      sendText: events.add,
    );
  }

  test('only committed words reach Wayland, including composition-only commits',
      () {
    edit('n', composingFrom: 0);
    edit('ni', composingFrom: 0);
    expect(events, isEmpty);
    edit('你h', composingFrom: 1);
    expect(events, ['你']);
    edit('你好', composingFrom: 1);
    edit('你好');
    edit('你好');
    edit('你好 ');
    edit('你好 hello');
    edit('你好 hello\n');
    expect(events, ['你', '好', ' ', 'hello', '\n']);
  });

  test('terminal sends each pending key immediately and only once', () {
    edit('q', composingFrom: 0, terminal: true);
    expect(events, ['q']);
    edit('qw', composingFrom: 0, terminal: true);
    edit('qwe', composingFrom: 0, terminal: true);
    expect(events, ['q', 'w', 'e']);
    edit('qwe ', terminal: true);
    expect(events, ['q', 'w', 'e', ' ']);
  });

  test('same-length replacements and emoji deletion preserve preceding text',
      () {
    edit('1a');
    edit('1b');
    edit('1b😀');
    edit('1b');
    expect(events, ['1a', 'VK_BACK', 'b', '😀', 'VK_BACK']);
  });

  test('cancelling composition and pasting never delete the padding', () {
    edit('pin', composingFrom: 0);
    edit('');
    edit(padding.substring(1), replaceAll: true);
    edit('123你好', replaceAll: true);
    expect(events, ['VK_BACK', '123你好']);
  });
}
