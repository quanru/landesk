import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_hbb/mobile/widgets/remote_session_sidebar.dart';

void main() {
  testWidgets('holding overview edits the binding without sending it', (tester) async {
    final events = <String>[];
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: RemoteRailButton(
      icon: Icons.window_outlined, label: 'All windows',
      onPressed: () => events.add('send'),
      onLongPress: () => events.add('edit'),
    ))));
    await tester.longPress(find.text('All windows'));
    await tester.tap(find.text('All windows'));
    expect(events, ['edit', 'send']);
  });

  Widget rail() => RemoteActionRail(
    collapseLabel: 'Hide',
    onCollapse: () {},
    children: [
      for (final label in ['Operations', 'Keyboard', 'Display', 'Chat'])
        RemoteRailButton(icon: Icons.tune, label: label, onPressed: () {}),
    ],
  );

  testWidgets('collapsed control stays compact within the phone safe area', (tester) async {
    await tester.binding.setSurfaceSize(const Size(852, 393));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    var taps = 0;
    await tester.pumpWidget(MaterialApp(home: MediaQuery(
      data: const MediaQueryData(size: Size(852, 393),
        padding: EdgeInsets.only(right: 59, bottom: 21)),
      child: Scaffold(body: RemoteSessionLayout(
      child: const SizedBox.expand(key: ValueKey('desktop')),
      rail: RemoteEdgeControl(label: 'Hide keyboard', icon: Icons.keyboard_hide,
        onPressed: () { taps++; }),
    )))));
    expect(tester.getRect(find.byKey(const ValueKey('desktop'))).right, 852);
    final background = find.descendant(of: find.byType(RemoteEdgeControl),
      matching: find.byType(Material)).first;
    expect(tester.getRect(background).right, 852 - 59);
    expect(tester.getSize(background), const Size(48, 48));
    expect(tester.getSize(find.byType(IconButton)), const Size(48, 48));
    expect(find.byType(IconButton), findsOneWidget);
    await tester.tap(find.byTooltip('Hide keyboard'));
    expect(taps, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('right rail preserves body height across sizes and themes', (
    tester,
  ) async {
    for (final size in [
      const Size(393, 852),
      const Size(852, 393),
      const Size(320, 568),
      const Size(1024, 768),
      const Size(852, 140),
    ]) {
      await tester.binding.setSurfaceSize(size);
      for (final brightness in Brightness.values) {
        await tester.pumpWidget(
          MaterialApp(
            theme: ThemeData(brightness: brightness),
            home: MediaQuery(
              data: MediaQueryData(
                size: size,
                textScaler: const TextScaler.linear(2),
              ),
              child: Scaffold(
                body: RemoteSessionLayout(
                  rail: rail(),
                  child: const SizedBox.expand(key: ValueKey('desktop')),
                ),
              ),
            ),
          ),
        );
        final desktop = tester.getRect(find.byKey(const ValueKey('desktop')));
        final backdrop = tester.widget<ColoredBox>(find.descendant(
          of: find.byType(RemoteSessionLayout), matching: find.byType(ColoredBox)).first);
        expect(backdrop.color, Colors.black);
        expect(desktop.height, size.height);
        final railContext = tester.element(find.byType(RemoteActionRail));
        expect(Theme.of(railContext).brightness, Brightness.dark);
        expect(desktop.right, size.width - RemoteActionRail.width);
        expect(desktop.left, size.width > size.height ? RemoteActionRail.width : 0);
        if (size.width > size.height) expect(desktop.center.dx, size.width / 2);
        expect(tester.getRect(find.byType(RemoteActionRail)).right, size.width);
        expect(tester.takeException(), isNull);
      }
    }
    await tester.binding.setSurfaceSize(null);
  });

  testWidgets('restore control has a draggable grip and a 44 by 64 tap target', (
    tester,
  ) async {
    const size = Size(852, 393);
    await tester.binding.setSurfaceSize(size);
    addTearDown(() => tester.binding.setSurfaceSize(null));
    var taps = 0;
    var holds = 0;
    await tester.pumpWidget(MaterialApp(
      home: MediaQuery(
        data: const MediaQueryData(
          size: size,
          padding: EdgeInsets.only(right: 59),
        ),
        child: Scaffold(
          body: RemoteSessionLayout(
            child: const SizedBox.expand(),
            rail: RemoteEdgeControl(
              label: 'Control Actions',
              icon: Icons.chevron_left,
              compact: true,
              onHold: () => holds++,
              onPressed: () => taps++,
            ),
          ),
        ),
      ),
    ));

    final grip = find.byKey(const ValueKey('sidebar-grip'));
    final tab = tester.getRect(grip);
    final target = tester.getRect(find.byType(RemoteEdgeControl));
    expect(tab.size, const Size(4, 40));
    expect(target.size, const Size(44, 64));
    await tester.tapAt(Offset(target.left + 4, target.center.dy));
    expect(taps, 1);
    await tester.longPress(grip);
    expect(holds, 1);
    expect(taps, 1);
    await tester.drag(grip, const Offset(-80, 0));
    await tester.pumpAndSettle();
    expect(taps, 2);
    await tester.drag(grip, const Offset(-600, 80));
    await tester.pumpAndSettle();
    expect(tester.getCenter(grip).dx, lessThan(48));
    expect(tester.getCenter(grip).dy, greaterThan(tab.center.dy));
  });

  testWidgets(
    'app mode canvas uses the whole width while the right rail is expanded',
    (tester) async {
      const size = Size(852, 393);
      await tester.binding.setSurfaceSize(size);
      addTearDown(() => tester.binding.setSurfaceSize(null));
      const canvas = ValueKey('app canvas');
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: RemoteSessionLayout(
            overlayRail: true,
            rail: rail(),
            child: const SizedBox.expand(key: canvas),
          ),
        ),
      ));
      expect(tester.getRect(find.byKey(canvas)), Offset.zero & size);
      expect(tester.getRect(find.byType(RemoteActionRail)).right, size.width);
    },
  );

  testWidgets(
    'side panel consumes its own taps and leaves the desktop interactive',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(852, 393));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      var desktopTaps = 0;
      var panelTaps = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: RemoteSessionLayout(
              rail: rail(),
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => desktopTaps++,
                child: const SizedBox.expand(),
              ),
              panel: RemoteSessionPanel(
                title: 'Operations',
                onClose: () {},
                child: TextButton(
                  onPressed: () => panelTaps++,
                  child: const Text('Action'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Action'));
      expect(panelTaps, 1);
      expect(desktopTaps, 0);
      await tester.tapAt(const Offset(100, 100));
      expect(desktopTaps, 1);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('hiding the rail for the keyboard retains focused input', (
    tester,
  ) async {
    final focus = FocusNode();
    final controller = TextEditingController();
    addTearDown(focus.dispose);
    addTearDown(controller.dispose);
    Widget app(bool showRail) => MaterialApp(
      home: Scaffold(
        body: RemoteSessionLayout(
          rail: showRail ? rail() : null,
          child: TextField(focusNode: focus, controller: controller),
        ),
      ),
    );
    await tester.pumpWidget(app(true));
    await tester.showKeyboard(find.byType(TextField));
    final state = tester.state(find.byType(EditableText));
    await tester.pumpWidget(app(false));
    expect(tester.state(find.byType(EditableText)), same(state));
    expect(focus.hasFocus, isTrue);
    expect(tester.testTextInput.isVisible, isTrue);
    await tester.pumpWidget(app(true));
    expect(tester.state(find.byType(EditableText)), same(state));
  });
}
