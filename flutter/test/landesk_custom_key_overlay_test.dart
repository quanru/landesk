import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_hbb/mobile/widgets/custom_key_overlay.dart';
import 'package:flutter_hbb/mobile/widgets/remote_shortcut.dart';
import 'package:flutter_hbb/mobile/widgets/shortcut_profile.dart';
import 'package:flutter_hbb/mobile/widgets/virtual_key_editor.dart';

class _TestPaths extends PathProviderPlatform {
  _TestPaths(this.path);
  final String path;
  @override
  Future<String?> getApplicationSupportPath() async => path;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory directory;
  setUp(() async {
    directory = await Directory.systemTemp.createTemp('virtual-keys-test');
    PathProviderPlatform.instance = _TestPaths(directory.path);
  });
  tearDown(() async {
    await directory.delete(recursive: true);
  });

  testWidgets('Chinese key editor previews shortcuts and keeps Save reachable', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(393, 852);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    await tester.pumpWidget(MaterialApp(
        locale: const Locale('zh'),
        supportedLocales: const [Locale('zh')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        home: SafeArea(
            child: VirtualKeyEditor(
                initial: VirtualKeyConfig('C', [const RemoteShortcut('C', 'VK_C')]),
                canDelete: true))));
    await tester.pumpAndSettle();
    expect(find.text('按键设置'), findsOneWidget);
    expect(find.text('按键外观'), findsOneWidget);
    await tester.tap(find.text('Ctrl'));
    await tester.pumpAndSettle();
    expect(find.text('Ctrl + C'), findsOneWidget);
    await tester.enterText(find.byType(TextField), '复制');
    await tester.tap(find.text('按键外观'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(Container, '复制'), findsWidgets);
    await tester.tap(find.text('宏步骤'));
    await tester.pumpAndSettle();
    expect(find.text('添加步骤'), findsOneWidget);

    tester.view.physicalSize = const Size(852, 393);
    tester.view.padding = const FakeViewPadding(bottom: 21, left: 59, right: 59);
    addTearDown(tester.view.resetPadding);
    await tester.pumpAndSettle();
    expect(tester.getBottomRight(find.byType(FilledButton)).dy, lessThan(372));
    tester.view.resetPadding();
    tester.view.viewInsets = const FakeViewPadding(bottom: 242);
    addTearDown(tester.view.resetViewInsets);
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('保存'));
    await tester.pumpAndSettle();
    expect(find.text('保存').hitTestable(), findsOneWidget);
  });

  testWidgets('record a chord and select an icon without sending input', (tester) async {
    await tester.pumpWidget(MaterialApp(home: VirtualKeyEditor(
        initial: VirtualKeyConfig('C', [const RemoteShortcut('C', 'VK_C')]),
        canDelete: true)));
    await tester.tap(find.text('Shortcuts and recording'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Record'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilterChip, 'Ctrl'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(OutlinedButton, 'V'));
    await tester.pumpAndSettle();
    expect(find.text('Ctrl + V'), findsOneWidget);
    await tester.tap(find.byTooltip('Key icon'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('paste'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Key appearance'));
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.content_paste_rounded), findsOneWidget);
  });

  testWidgets('multi-select moves separate keys together and redo restores the move', (tester) async {
    final overlay = GlobalKey<CustomKeyOverlayState>();
    await tester.runAsync(() async {
      await tester.pumpWidget(MaterialApp(home: Scaffold(body: CustomKeyOverlay(
          key: overlay, send: (_) async => fail('editing sent a key')))));
      await Future<void>.delayed(const Duration(milliseconds: 150));
    });
    overlay.currentState!.editLayout();
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Select keys'));
    await tester.pumpAndSettle();
    final a = find.text('Ctrl'), b = find.text('Space');
    final initial = tester.getCenter(b);
    await tester.tap(a);
    await tester.tap(b);
    await tester.pumpAndSettle();
    await tester.drag(a, const Offset(0, -80));
    await tester.pumpAndSettle();
    final moved = tester.getCenter(b);
    expect(moved.dy, lessThan(initial.dy - 60));
    await tester.tap(find.byTooltip('Undo'));
    await tester.pumpAndSettle();
    expect(tester.getCenter(b), initial);
    await tester.tap(find.byTooltip('Redo'));
    await tester.pumpAndSettle();
    expect(tester.getCenter(b), moved);
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 150)));
  });

  testWidgets('left hand mirrors positions and locked keys absorb taps until unlocked', (tester) async {
    final overlay = GlobalKey<CustomKeyOverlayState>();
    var sent = 0;
    await tester.runAsync(() async {
      await tester.pumpWidget(MaterialApp(home: Scaffold(body: CustomKeyOverlay(
          key: overlay, send: (_) async { sent++; }))));
      await Future<void>.delayed(const Duration(milliseconds: 150));
    });
    await tester.pumpAndSettle();
    final esc = find.text('Esc');
    final initial = tester.getCenter(esc);
    overlay.currentState!.editLayout();
    await tester.pumpAndSettle();
    for (final label in ['Left-handed layout', 'Lock key input']) {
      await tester.tap(find.byTooltip('Layouts and settings'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text(label));
      await tester.pumpAndSettle();
      await tester.tap(find.text(label));
      await tester.pumpAndSettle();
    }
    expect(tester.getCenter(esc).dx, closeTo(800 - initial.dx, .1));
    await tester.tap(find.bySemanticsLabel('Finish editing keys'));
    await tester.pumpAndSettle();
    await tester.tapAt(tester.getCenter(esc));
    await tester.pumpAndSettle();
    expect(sent, 0);
    await tester.longPress(find.text('Hold to unlock'));
    await tester.pumpAndSettle();
    await tester.tap(esc);
    await tester.pumpAndSettle();
    expect(sent, 1);
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 150)));
  });

  test('platform shortcuts use the remote desktop conventions', () {
    const linux = ShortcutProfile.linux;
    const windows = ShortcutProfile.windows;
    const mac = ShortcutProfile.mac;
    expect(linux.screenshot('').key, 'VK_SNAPSHOT');
    expect(linux.redo('').shift, isTrue);
    expect(linux.primary('', 'VK_C', terminal: true).shift, isTrue);
    expect(linux.primary('', 'VK_V', terminal: true).ctrl, isTrue);
    expect(linux.primary('', 'VK_C').shift, isFalse);
    expect(windows.redo('').key, 'VK_Y');
    expect(windows.screenshot('').command, isTrue);
    expect(windows.workspace('', 'VK_LEFT').command, isTrue);
    expect(mac.screenshot('').key, 'VK_4');
    expect(mac.primary('', 'VK_C', terminal: true).command, isTrue);
    expect(ShortcutProfile.omarchy.switchApp('').command, isTrue);
    expect(ShortcutProfile.omarchy.workspace('', 'VK_LEFT').alt, isTrue);
  });

  testWidgets('Linux profile override survives reconnect and stays with its peer', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 690);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    final overlay = GlobalKey<CustomKeyOverlayState>();
    final sent = <RemoteShortcut>[];
    Future<void> open(String id) async {
      await tester.runAsync(() async {
        await tester.pumpWidget(MaterialApp(home: Scaffold(body: CustomKeyOverlay(
            key: overlay, profile: ShortcutProfile.linux, profileId: id,
            send: (key) async { sent.add(key); }))));
        await Future<void>.delayed(const Duration(milliseconds: 150));
      });
      await tester.pumpAndSettle();
    }

    Future<void> tap(Finder target) async {
      await tester.tap(target);
      await tester.pumpAndSettle();
    }

    await open('first');
    overlay.currentState!.editLayout();
    await tester.pumpAndSettle();
    await tester.runAsync(() => tester.tap(find.byTooltip('Layouts and settings')));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Auto · Linux'));
    await tester.pumpAndSettle();
    await tap(find.text('Auto · Linux'));
    await tester.runAsync(() => tester.tap(find.text('Omarchy').last));
    await tester.pumpAndSettle();
    await tester.runAsync(() async {
      await tester.tap(find.bySemanticsLabel('Finish editing keys'));
      await Future<void>.delayed(const Duration(milliseconds: 180));
    });
    await tester.pumpWidget(const SizedBox());
    for (final id in ['first', 'second']) {
      await open(id);
      await tap(find.text('Fn'));
      await tap(find.text('Save'));
    }
    expect(sent.map((s) => (s.key, s.ctrl, s.command)),
        [('VK_S', false, true), ('VK_S', true, false)]);
  });

  testWidgets('Windows restores a legacy non-Mac layout with Windows shortcuts', (tester) async {
    final sent = <RemoteShortcut>[];
    await tester.runAsync(() async {
      final file = File('${directory.path}/landesk_native/virtual_keys/cGM=_linux.json');
      await file.create(recursive: true);
      await file.writeAsString('{"spots":[{"title":"Legacy","key":"VK_ESCAPE","slot":0}]}');
      await tester.pumpWidget(MaterialApp(home: Scaffold(body: CustomKeyOverlay(
          profileId: 'pc', profile: ShortcutProfile.windows,
          send: (key) async { sent.add(key); }))));
      await Future<void>.delayed(const Duration(milliseconds: 150));
    });
    await tester.pumpAndSettle();
    expect(find.text('Legacy'), findsOneWidget);
    expect(find.text('Win'), findsOneWidget);
    await tester.tap(find.text('Fn'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Shot'));
    await tester.pumpAndSettle();
    expect((sent.single.key, sent.single.shift, sent.single.command),
        ('VK_S', true, true));
  });

  testWidgets('Fn hold, one shot and double tap lock send only the selected shortcuts', (tester) async {
    final sent = <RemoteShortcut>[];
    await tester.runAsync(() async {
      await tester.pumpWidget(MaterialApp(home: Scaffold(body: CustomKeyOverlay(
          send: (key) async { sent.add(key); }))));
      await Future<void>.delayed(const Duration(milliseconds: 130));
    });
    await tester.pumpAndSettle();
    final fn = find.text('Fn');
    final origin = tester.getCenter(find.text('C'));
    Future<void> tap(String name) async {
      await tester.tap(find.text(name));
      await tester.pumpAndSettle();
    }

    final held = await tester.startGesture(tester.getCenter(fn), pointer: 70);
    await tester.pump(const Duration(milliseconds: 400));
    expect(tester.getCenter(find.text('Copy')), origin);
    await tap('Copy');
    await tap('Paste');
    await held.up();
    await tester.pumpAndSettle();
    expect(find.text('C'), findsOneWidget);
    await tap('Fn');
    await tap('Save');
    expect(find.text('C'), findsOneWidget);
    await tap('Fn');
    await tap('Fn');
    await tap('Copy');
    await tap('Paste');
    expect(find.text('Copy'), findsOneWidget);
    await tap('Fn');
    expect(find.text('C'), findsOneWidget);
    expect(sent.map((k) => k.key), ['VK_C', 'VK_V', 'VK_S', 'VK_C', 'VK_V']);
    expect(sent.every((k) => k.command), isTrue);
  });

  testWidgets('Fn bindings survive reopening without changing the base key', (tester) async {
    final overlay = GlobalKey<CustomKeyOverlayState>();
    Future<void> open() async {
      await tester.runAsync(() async {
        await tester.pumpWidget(MaterialApp(home: Scaffold(body: CustomKeyOverlay(
            key: overlay, profile: ShortcutProfile.linux, send: (_) async {}))));
        await Future<void>.delayed(const Duration(milliseconds: 150));
      });
      await tester.pumpAndSettle();
    }
    await open();
    overlay.currentState!.editLayout();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Fn'));
    await tester.pumpAndSettle();
    await tester.runAsync(() => tester.tap(find.text('Copy')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'My copy');
    await tester.runAsync(() async {
      await tester.tap(find.widgetWithText(FilledButton, 'Save'));
      await tester.pump();
    });
    await tester.pumpAndSettle();
    expect(find.text('My copy'), findsOneWidget);
    await tester.runAsync(() async {
      await tester.tap(find.bySemanticsLabel('Finish editing keys'));
      await Future<void>.delayed(const Duration(milliseconds: 180));
    });
    await tester.pumpWidget(const SizedBox());
    await open();
    expect(find.text('C'), findsOneWidget);
    await tester.tap(find.text('Fn'));
    await tester.pumpAndSettle();
    expect(find.text('My copy'), findsOneWidget);
  });

  testWidgets('Fn never reaches the writer and loses its latch on suspend or peer change', (tester) async {
    final events = <String>[];
    Future<void> open(String profile) async {
      await tester.runAsync(() async {
        await tester.pumpWidget(MaterialApp(home: Scaffold(body: CustomKeyOverlay(
          profileId: profile, profile: ShortcutProfile.linux,
          write: (key, down, {required ctrl, required alt, required shift, required command}) async {
            events.add('raw $key');
          },
          send: (key) async => events.add('${key.ctrl} ${key.key}'),
        ))));
        await Future<void>.delayed(const Duration(milliseconds: 150));
      });
      await tester.pumpAndSettle();
    }

    await open('first');
    final fn = find.text('Fn');
    await tester.tap(fn);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Copy'));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 15)));
    await tester.pumpAndSettle();
    expect(find.text('C'), findsOneWidget);
    await tester.tap(fn);
    await tester.pump(const Duration(milliseconds: 100));
    await tester.tap(fn);
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.lock_rounded), findsOneWidget);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(find.text('C'), findsOneWidget);
    await tester.tap(fn);
    await tester.pumpAndSettle();
    await open('second');
    expect(find.text('C'), findsOneWidget);
    expect(events, ['true VK_C']);
  });

  testWidgets('default keys do not overlap in portrait or landscape', (tester) async {
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    for (final size in [const Size(320, 760), const Size(760, 320)]) {
      tester.view.physicalSize = size;
      await tester.runAsync(() async {
        await tester.pumpWidget(MaterialApp(home: Scaffold(body:
          CustomKeyOverlay(send: (_) async {}, mouseScroll: (_) async {},
            rightClick: () async {}))));
        await Future<void>.delayed(const Duration(milliseconds: 100));
      });
      await tester.pumpAndSettle();
      final rectangles = [
        tester.getRect(find.bySemanticsLabel('Right mouse button')),
        tester.getRect(find.bySemanticsLabel('Slide to scroll')),
        for (var i = 0; i < 7; i++)
          tester.getRect(find.byKey(ValueKey('virtual-key-$i'))),
        for (final name in ['Ctrl', 'Opt', 'Cmd'])
          tester.getRect(find.ancestor(of: find.text(name),
            matching: find.byType(AnimatedContainer)).first),
      ];
      rectangles.add(tester.getRect(find.ancestor(of: find.text('Fn'),
          matching: find.byType(AnimatedContainer)).first));
      if (size.width > size.height) {
        expect(rectangles[2].left, size.width - rectangles[3].right);
        expect(rectangles[9].left, size.width - rectangles[8].right);
        expect(rectangles[9].bottom, rectangles[8].bottom);
      } else {
        expect(rectangles[2].bottom, lessThan(size.height / 2 - size.width * 9 / 32));
        expect(rectangles[1].top, greaterThan(size.height / 2 + size.width * 9 / 32));
        expect(rectangles[2].top, rectangles[5].top);
        expect(rectangles[9].top, rectangles[7].top);
      }
      for (var i = 0; i < rectangles.length; i++) {
        for (var j = i + 1; j < rectangles.length; j++) {
          expect(rectangles[i].overlaps(rectangles[j]), isFalse,
            reason: 'keys $i and $j overlap at $size');
        }
      }
    }
  });

  testWidgets(
      'seven keys, background hit testing, edit drag and disk restoration',
      (tester) async {
    final sent = <RemoteShortcut>[];
    int canvasTaps = 0;
    final visibility = <bool>[];
    Widget app() => MaterialApp(
            home: Scaffold(
                body: Stack(fit: StackFit.expand, children: [
          GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => canvasTaps++,
              child: const SizedBox.expand()),
          CustomKeyOverlay(onVisibilityChanged: visibility.add,
            mouseScroll: (_) async {}, rightClick: () async {},
            send: (shortcut) async {
            sent.add(shortcut);
          }),
        ])));
    await tester.runAsync(() async {
      await tester.pumpWidget(app());
      await Future<void>.delayed(const Duration(milliseconds: 100));
    });
    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 100));
    });
    await tester.pumpAndSettle();
    expect(find.text('Space'), findsOneWidget);
    expect(find.text('Tab'), findsOneWidget);
    await tester.tap(find.text('Tab'));
    await tester.pumpAndSettle();
    expect(sent.single.key, 'VK_TAB');
    sent.clear();
    await tester.tap(find.text('Space'));
    await tester.pumpAndSettle();
    expect(sent.single.key, 'VK_SPACE');
    expect(sent.single.command, isFalse);
    expect(canvasTaps, 0);
    await tester.tapAt(const Offset(400, 250));
    expect(canvasTaps, 1);
    final escape = find.byKey(const ValueKey('virtual-key-0'));
    await tester.longPress(escape);
    await tester.pumpAndSettle();
    final before = tester.getTopLeft(escape);
    await tester.runAsync(() async {
      final drag = await tester.startGesture(tester.getCenter(escape));
      await Future<void>.delayed(const Duration(milliseconds: 650));
      await drag.moveBy(const Offset(20, 0));
      await drag.moveBy(const Offset(100, 50));
      await drag.up();
      await Future<void>.delayed(const Duration(milliseconds: 150));
    });
    await tester.pumpAndSettle();
    final moved = tester.getTopLeft(escape);
    expect(moved.dx, greaterThan(before.dx + 50));
    expect(sent, hasLength(1));
    await tester.runAsync(() async {
      await tester.tap(find.bySemanticsLabel('Finish editing keys'));
      await Future<void>.delayed(const Duration(milliseconds: 150));
    });
    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 150));
    });
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.runAsync(() async {
      await tester.pumpWidget(app());
      await Future<void>.delayed(const Duration(milliseconds: 100));
    });
    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 100));
    });
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(escape), moved);
    await tester.runAsync(() async {
      expect(find.bySemanticsLabel('Toggle virtual keys'), findsNothing);
      tester.state<CustomKeyOverlayState>(find.byType(CustomKeyOverlay)).setVisible(false);
      await Future<void>.delayed(const Duration(milliseconds: 150));
    });
    await tester.pumpAndSettle();
    expect(find.text('Space'), findsNothing);
    expect(visibility.last, isFalse);
    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 100));
    });
  });
  testWidgets('add macro with appearance, isolate profiles, restore and delete',
      (tester) async {
    Future<void> flush() async {
      await tester.runAsync(() async {
        await tester.pump();
        await Future<void>.delayed(const Duration(milliseconds: 200));
      });
      await tester.pumpAndSettle();
    }

    Future<void> open(String profile) async {
      await tester.runAsync(() async {
        await tester.pumpWidget(MaterialApp(
            home: Scaffold(
                body: CustomKeyOverlay(
                    key: ValueKey(profile),
                    profileId: profile,
                    send: (_) async {}))));
      });
      await flush();
    }

    await open('host-a');
    await tester.longPress(find.text('Esc'));
    await tester.pumpAndSettle();
    await tester.runAsync(() async {
      await tester.tap(find.byTooltip('Add key'));
    });
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'My macro');
    await tester.tap(find.text('Key appearance'));
    await tester.pumpAndSettle();
    final sizeSlider =
        tester.widget<Slider>(find.byKey(const ValueKey('key-size')));
    sizeSlider.onChanged!(80);
    final opacitySlider =
        tester.widget<Slider>(find.byKey(const ValueKey('key-opacity')));
    opacitySlider.onChanged!(.8);
    await tester.tap(find.text('Macro steps'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Add step'));
    await tester.tap(find.text('Add step'));
    await tester.pumpAndSettle();
    await tester.runAsync(() async {
      await tester.tap(find.text('Save'));
      await tester.pump();
    });
    await flush();
    expect(find.text('My macro'), findsOneWidget);
    expect(
        tester.getSize(find.ancestor(of: find.text('My macro'), matching: find.byType(GestureDetector)).first).width, 80);
    await open('host-b');
    expect(find.text('My macro'), findsNothing);
    await open('host-a');
    expect(find.text('My macro'), findsOneWidget);
    await tester.longPress(find.text('My macro'));
    await tester.pumpAndSettle();
    await tester.runAsync(() async {
      await tester.tap(find.text('My macro'));
    });
    await tester.pumpAndSettle();
    await tester.tap(find.text('Macro steps'));
    await tester.pumpAndSettle();
    expect(find.text('2. Enter'), findsOneWidget);
    await tester.tap(find.text('Key appearance'));
    await tester.pumpAndSettle();
    expect(
        tester.widget<Slider>(find.byKey(const ValueKey('key-opacity'))).value,
        .8);
    await tester.runAsync(() async {
      await tester.tap(find.text('Delete key'));
      await tester.pump();
    });
    await flush();
    expect(find.text('My macro'), findsNothing);
    await open('host-b');
    await open('host-a');
    expect(find.text('My macro'), findsNothing);
  });
  testWidgets('legacy custom key and wheel positions survive rotation', (tester) async {
    final file = File('${directory.path}/landesk_native/virtual_keys/ZGVmYXVsdA==_mac.json');
    await tester.runAsync(() async {
      await file.parent.create(recursive: true);
      await file.writeAsString('{"spots":[{"title":"Mine","key":"VK_TAB","size":64,"x":0.25,"y":0.3}],"mousePositions":{"wheel":[0.6,0.2]}}');
    });
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    for (final size in [const Size(760, 320), const Size(320, 760)]) {
      tester.view.physicalSize = size;
      await tester.runAsync(() async {
        await tester.pumpWidget(MaterialApp(home: Scaffold(body:
          CustomKeyOverlay(send: (_) async {}, mouseScroll: (_) async {}))));
        await Future<void>.delayed(const Duration(milliseconds: 120));
      });
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(find.byKey(const ValueKey('virtual-key-0'))),
          Offset((size.width - 48) * .25, (size.height - 48) * .3));
      final wheel = tester.getRect(find.bySemanticsLabel('Slide to scroll'));
      expect(wheel.left, closeTo((size.width - wheel.width) * .6, .01));
      expect(wheel.top, closeTo((size.height - wheel.height) * .2, .01));
    }
  });

  testWidgets('move a modifier group, detach a key and preserve each orientation', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(760, 320);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    final overlay = GlobalKey<CustomKeyOverlayState>();
    await tester.runAsync(() async {
      await tester.pumpWidget(MaterialApp(home: Scaffold(body:
        CustomKeyOverlay(key: overlay, send: (_) async {}))));
      await Future<void>.delayed(const Duration(milliseconds: 120));
    });
    overlay.currentState!.editLayout();
    await tester.pumpAndSettle();
    Offset center(String name) => tester.getCenter(find.text(name));
    final ctrl = center('Ctrl');
    final cmd = center('Cmd');
    final drag = await tester.startGesture(ctrl);
    await tester.pump(const Duration(milliseconds: 600));
    await drag.moveBy(const Offset(20, -80));
    await tester.pump();
    await drag.up();
    await tester.pumpAndSettle();
    expect(center('Cmd'), cmd + const Offset(20, -80));
    await tester.drag(find.text('Ctrl'), const Offset(0, -70));
    await tester.pumpAndSettle();
    expect(center('Cmd'), cmd + const Offset(20, -80));
    final moved = center('Ctrl');
    expect(moved.dy, lessThan(center('Cmd').dy - 50));
    tester.view.physicalSize = const Size(320, 760);
    await tester.pumpAndSettle();
    expect(center('Ctrl').dy, closeTo(center('Cmd').dy, .01));
    tester.view.physicalSize = const Size(760, 320);
    await tester.pumpAndSettle();
    expect(center('Ctrl'), moved);
    await tester.drag(find.text('Ctrl'), const Offset(3, 66));
    await tester.pumpAndSettle();
    expect(center('Ctrl').dy, closeTo(center('Cmd').dy, .01));
    expect(center('Ctrl').dx, closeTo(ctrl.dx + 20, .01));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 150)));
  });

  testWidgets('editing blocks desktop touches, group handle moves, undo and cancel restore', (tester) async {
    final overlay = GlobalKey<CustomKeyOverlayState>();
    var taps = 0;
    await tester.runAsync(() async {
      await tester.pumpWidget(MaterialApp(home: Scaffold(body: Stack(fit: StackFit.expand, children: [
        GestureDetector(behavior: HitTestBehavior.opaque, onTap: () => taps++),
        CustomKeyOverlay(key: overlay, send: (_) async => taps++),
      ]))));
      await Future<void>.delayed(const Duration(milliseconds: 150));
    });
    await tester.pumpAndSettle();
    overlay.currentState!.editLayout();
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(400, 250));
    expect(taps, 0);
    final cmd = find.text('Cmd');
    final initial = tester.getCenter(cmd);
    final drag = await tester.startGesture(tester.getCenter(find.byKey(const ValueKey('group-Ctrl'))));
    await drag.moveBy(const Offset(0, -50));
    await tester.pump();
    await drag.moveBy(const Offset(0, -50));
    await tester.pump();
    await drag.up();
    await tester.pumpAndSettle();
    expect(tester.getCenter(cmd).dy, closeTo(initial.dy - 100, .01));
    await tester.tap(find.byTooltip('Undo'));
    await tester.pumpAndSettle();
    expect(tester.getCenter(cmd), initial);
    final esc = find.byKey(const ValueKey('virtual-key-0'));
    final ctrl = find.text('Ctrl');
    final opt = find.text('Opt');
    final seam = (tester.getCenter(ctrl) + tester.getCenter(opt)) / 2;
    await tester.drag(esc, seam - tester.getCenter(esc));
    await tester.pumpAndSettle();
    expect(tester.getCenter(esc).dy, closeTo(initial.dy, .01));
    expect(tester.getCenter(esc).dx, greaterThan(tester.getCenter(ctrl).dx));
    expect(tester.getCenter(esc).dx, lessThan(tester.getCenter(opt).dx));
    await tester.tap(find.byTooltip('Layouts and settings'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Minimal'));
    await tester.pumpAndSettle();
    expect(cmd, findsNothing);
    await tester.tap(find.byTooltip('Cancel'));
    await tester.pumpAndSettle();
    expect(tester.getCenter(cmd), initial);
    await tester.tapAt(const Offset(400, 250));
    expect(taps, 1);
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 200)));
  });

  testWidgets('sticky Cmd applies once, double tap locks, editing clears it', (tester) async {
    final overlay = GlobalKey<CustomKeyOverlayState>();
    final events = <String>[];
    await tester.runAsync(() async {
      await tester.pumpWidget(MaterialApp(home: Scaffold(body: CustomKeyOverlay(
        key: overlay, send: (_) async {},
        write: (name, down, {required ctrl, required alt, required shift, required command}) async {
          if (down) events.add('$name:$command');
        },
      ))));
      await Future<void>.delayed(const Duration(milliseconds: 150));
    });
    await tester.pumpAndSettle();
    overlay.currentState!.editLayout();
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Layouts and settings'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sticky modifiers'));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('Finish editing keys'));
    await tester.pumpAndSettle();
    Future<void> press(String key) async {
      await tester.tap(find.text(key));
      await tester.pump();
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
    }
    await press('Cmd');
    expect(events, isEmpty);
    await press('C');
    await press('V');
    expect(events, ['Meta:true','VK_C:true','VK_V:false']);
    await press('Cmd');
    await press('Cmd');
    await press('C');
    await press('V');
    expect(events.last, 'VK_V:true');
    overlay.currentState!.editLayout();
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('Finish editing keys'));
    await tester.pumpAndSettle();
    await press('C');
    expect(events.last, 'VK_C:false');
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 150)));
  });

  testWidgets('optional idle fade wakes on the first touch without swallowing it', (tester) async {
    final overlay = GlobalKey<CustomKeyOverlayState>();
    final sent = <String>[];
    await tester.runAsync(() async {
      await tester.pumpWidget(MaterialApp(home: Scaffold(body: CustomKeyOverlay(
        key: overlay, send: (key) async => sent.add(key.key),
      ))));
      await Future<void>.delayed(const Duration(milliseconds: 150));
    });
    await tester.pumpAndSettle();
    overlay.currentState!.editLayout();
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Layouts and settings'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Fade after 3 seconds'));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('Finish editing keys'));
    await tester.pumpAndSettle();
    final tab = find.text('Tab');
    double alpha() => (tester.widget<AnimatedContainer>(find.ancestor(
        of: tab, matching: find.byType(AnimatedContainer)).first).decoration as BoxDecoration).color!.a;
    final before = alpha();
    await tester.pump(const Duration(seconds: 3));
    expect(alpha(), lessThan(before));
    await tester.tap(tab);
    await tester.pumpAndSettle();
    expect(alpha(), before);
    expect(sent, ['VK_TAB']);
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 150)));
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('two fingers hold Cmd and Space until each pointer releases', (tester) async {
    final events = <String>[];
    Future<void> flushInput() async {
      await tester.runAsync(() async {
        await Future<void>.delayed(const Duration(milliseconds: 10));
      });
      await tester.pump();
    }
    await tester.runAsync(() async {
      await tester.pumpWidget(MaterialApp(home: Scaffold(body: CustomKeyOverlay(
        send: (_) async { fail('single keys must use down/up events'); },
        write: (key, down, {required ctrl, required alt, required shift, required command}) async {
          events.add('$key:$down:$command');
        },
      ))));
      await Future<void>.delayed(const Duration(milliseconds: 200));
    });
    await tester.pumpAndSettle();
    expect(find.text('⌘ Space'), findsNothing);
    expect(find.text('⌘ Tab'), findsNothing);
    expect(find.text('Tab'), findsOneWidget);
    final cmd = await tester.startGesture(tester.getCenter(find.text('Cmd')), pointer: 1);
    await flushInput();
    expect(events, ['Meta:true:true']);
    await tester.pump(const Duration(seconds: 1));
    expect(find.bySemanticsLabel('Finish editing keys'), findsNothing);
    final space = await tester.startGesture(tester.getCenter(find.text('Space')), pointer: 2);
    await flushInput();
    expect(events.last, 'VK_SPACE:true:true');
    await space.up();
    await flushInput();
    expect(events.last, 'VK_SPACE:false:true');
    expect(find.text('Stop macro'), findsNothing);
    await cmd.up();
    await flushInput();
    expect(events.last, 'Meta:false:false');
    final tab = await tester.startGesture(tester.getCenter(find.text('Tab')), pointer: 3);
    await flushInput();
    await tab.cancel();
    await flushInput();
    expect(events.sublist(events.length - 2), ['VK_TAB:true:false', 'VK_TAB:false:false']);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('resizing releases held modifiers before controls move', (tester) async {
    final events = <String>[];
    await tester.runAsync(() async {
      await tester.pumpWidget(MaterialApp(home: Scaffold(body: CustomKeyOverlay(
        send: (_) async {},
        write: (key, down, {required ctrl, required alt, required shift, required command}) async => events.add('$key:$down'),
      ))));
      await Future<void>.delayed(const Duration(milliseconds: 200));
    });
    await tester.pumpAndSettle();
    final finger = await tester.startGesture(tester.getCenter(find.text('Cmd')));
    await tester.runAsync(() async { await Future<void>.delayed(const Duration(milliseconds: 10)); });
    expect(events, contains('Meta:true'));
    tester.view.physicalSize = const Size(900, 700);
    addTearDown(tester.view.resetPhysicalSize);
    await tester.runAsync(() async { await Future<void>.delayed(const Duration(milliseconds: 10)); });
    await tester.pumpAndSettle();
    expect(events.last, 'Meta:false');
    await finger.cancel();
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('opening operations releases modifiers and preserves overlay state', (tester) async {
    final key = GlobalKey<CustomKeyOverlayState>();
    final events = <String>[];
    Widget app(bool active) => MaterialApp(home: Scaffold(body: Offstage(
      offstage: !active,
      child: CustomKeyOverlay(key: key, active: active, send: (_) async {},
        write: (name, down, {required ctrl, required alt, required shift, required command}) async {
          events.add('$name:$down');
        }),
    )));
    await tester.runAsync(() async {
      await tester.pumpWidget(app(true));
      await Future<void>.delayed(const Duration(milliseconds: 200));
    });
    await tester.pumpAndSettle();
    final state = key.currentState;
    final finger = await tester.startGesture(tester.getCenter(find.text('Cmd')));
    await tester.runAsync(() async { await Future<void>.delayed(const Duration(milliseconds: 10)); });
    expect(events.last, 'Meta:true');
    await tester.pumpWidget(app(false));
    await tester.runAsync(() async { await Future<void>.delayed(const Duration(milliseconds: 10)); });
    expect(events.last, 'Meta:false');
    expect(key.currentState, same(state));
    key.currentState!.setVisible(false);
    await tester.pumpWidget(app(true));
    expect(find.text('Cmd'), findsNothing);
    key.currentState!.setVisible(true);
    await tester.pump();
    expect(find.text('Cmd'), findsOneWidget);
    await finger.cancel();
    await tester.runAsync(() async { await Future<void>.delayed(const Duration(milliseconds: 200)); });
    await tester.pumpWidget(const SizedBox.shrink());
  });

}
