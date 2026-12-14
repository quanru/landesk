import 'remote_shortcut.dart';

enum ShortcutProfile {
  mac('macOS', 'Cmd'),
  windows('Windows', 'Win'),
  linux('Linux', 'Super'),
  omarchy('Omarchy', 'Super');

  const ShortcutProfile(this.label, this.meta);
  final String label, meta;

  bool get isLinux => this == linux || this == omarchy;
  bool get usesMeta => this == mac || this == omarchy;

  RemoteShortcut primary(String title, String key, {bool terminal = false}) =>
      RemoteShortcut(title, key,
          command: usesMeta,
          ctrl: !usesMeta,
          shift: terminal && this == linux && (key == 'VK_C' || key == 'VK_V'));

  RemoteShortcut screenshot(String title) => switch (this) {
        mac => RemoteShortcut(title, 'VK_4', command: true, shift: true),
        windows => RemoteShortcut(title, 'VK_S', command: true, shift: true),
        _ => RemoteShortcut(title, 'VK_SNAPSHOT'),
      };

  RemoteShortcut switchApp(String title) =>
      RemoteShortcut(title, 'VK_TAB', command: usesMeta, alt: !usesMeta);

  RemoteShortcut redo(String title) => RemoteShortcut(
      title, this == windows ? 'VK_Y' : 'VK_Z',
      ctrl: !usesMeta, command: usesMeta, shift: this != windows);

  RemoteShortcut workspace(String title, String key) =>
      RemoteShortcut(title, key,
          ctrl: true, command: this == windows, alt: isLinux);
}
