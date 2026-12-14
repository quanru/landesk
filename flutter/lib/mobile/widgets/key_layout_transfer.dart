part of 'custom_key_overlay.dart';

// ignore_for_file: invalid_use_of_protected_member
const _maxLayoutBytes = 512 * 1024;

Map<String, dynamic> _decodeLayout(List<int> bytes) {
  if (bytes.length > _maxLayoutBytes) throw const FormatException();
  final file = jsonDecode(utf8.decode(bytes)) as Map<String, dynamic>;
  if (file['format'] != 'landesk.keys/1' ||
      !_presetNames.containsKey(file['preset'])) {
    throw const FormatException();
  }
  final data = file['layout'] as Map<String, dynamic>;
  final rows = data['spots'] as List;
  if (rows.length > 40) throw const FormatException();
  for (final row in rows) {
    final key = _KeySpot.fromJson(row);
    if (key.config.title.length > 120 ||
        key.slot < -1 ||
        key.slot > 11 ||
        !key.x.isFinite ||
        !key.y.isFinite) {
      throw const FormatException();
    }
  }
  _readFnKeys(data);
  for (final axis in ['portrait', 'landscape']) {
    final points = data[axis] as Map;
    if (points.length > 46 ||
        points.values.any((p) =>
            p is! List ||
            p.length != 2 ||
            p.any((v) => v is! num || !v.isFinite || v < 0 || v > 1))) {
      throw const FormatException();
    }
  }
  return file;
}

extension _LayoutTransfer on CustomKeyOverlayState {
  Future<bool> _confirmLayout(Map<String, dynamic> file,
      {bool upload = false}) async {
    final name = _presetNames[file['preset']]!;
    final rows = file['layout']['spots'] as List;
    final fnKeys = _readFnKeys(file['layout'] as Map<String, dynamic>);
    return await showDialog<bool>(
            context: context,
            builder: (dialog) => AlertDialog(
                    title: Text(upload
                        ? _t('Replace server layout?', '替换服务器上的布局？')
                        : _t('Replace local layout?', '替换本机布局？')),
                    content: SingleChildScrollView(
                        child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                          Text(
                              '${_zh ? name.$2 : name.$1} · ${rows.length} ${_t("keys", "个按键")}'),
                          if (!upload)
                            Text(_t(
                                'Review the shortcuts and macros before importing.',
                                '导入前请核对快捷键和宏。')),
                          for (final config in [
                            for (final row in rows)
                              ('', _KeySpot.fromJson(row).config),
                            for (final key in fnKeys.values) ('Fn · ', key),
                          ])
                            Text(
                                '${config.$1}${config.$2.title}   ${config.$2.steps.map((k) => [
                                      if (k.ctrl) 'Ctrl',
                                      if (k.command) 'Cmd',
                                      if (k.alt) 'Alt',
                                      if (k.shift) 'Shift',
                                      remoteKeyLabels[k.key]
                                    ].join('+')).join(' → ')}'),
                        ])),
                    actions: [
                      TextButton(
                          onPressed: () => Navigator.pop(dialog, false),
                          child: Text(widget.translate('Cancel'))),
                      FilledButton(
                          onPressed: () => Navigator.pop(dialog, true),
                          child: Text(_t('Replace', '替换'))),
                    ])) ??
        false;
  }

  Future<void> _transfer(String action) async {
    final generation = _loadGeneration;
    bool active() => mounted && _edit && generation == _loadGeneration;
    void notice(String text) {
      if (active()) {
        ScaffoldMessenger.maybeOf(context)
            ?.showSnackBar(SnackBar(content: Text(text)));
      }
    }

    try {
      final bytes = utf8.encode(jsonEncode({
        'format': 'landesk.keys/1',
        'preset': _preset,
        'layout': _layoutData()
      }));
      if (bytes.length > _maxLayoutBytes) throw const FormatException();
      Map<String, dynamic>? incoming;
      if (action == 'copyCode') {
        await Clipboard.setData(
            ClipboardData(text: 'LDK1.${base64Url.encode(bytes)}'));
        notice(_t('Layout code copied. Share only with trusted recipients.',
            '分享码已复制，含按键与宏，请仅发给信任的人。'));
        return;
      }
      if (action == 'pasteCode') {
        final code =
            (await Clipboard.getData(Clipboard.kTextPlain))?.text?.trim();
        if (code == null ||
            !code.startsWith('LDK1.') ||
            code.length > _maxLayoutBytes * 2) {
          throw const FormatException();
        }
        incoming = _decodeLayout(base64Url.decode(code.substring(5)));
      } else if (action == 'export') {
        final path = await FilePicker.platform
            .saveFile(fileName: 'landesk-$_preset.json', bytes: bytes);
        if (path != null) notice(_t('Layout exported', '布局已导出'));
        return;
      } else if (action == 'import') {
        final result = await FilePicker.platform.pickFiles(type: FileType.any);
        if (result == null) return;
        final picked = result.files.single;
        if (picked.size > _maxLayoutBytes || picked.path == null) {
          throw const FormatException();
        }
        incoming = _decodeLayout(await File(picked.path!).readAsBytes());
      } else {
        final settings = await showDialog<_DavRequest>(
            context: context, builder: (_) => _DavDialog(zh: _zh));
        if (settings == null || !active()) return;
        final client = HttpClient()
          ..connectionTimeout = const Duration(seconds: 12);
        try {
          final remote =
              await settings.read(client).timeout(const Duration(seconds: 20));
          if (!active()) return;
          if (settings.upload) {
            if (remote != null &&
                !await _confirmLayout(remote.data, upload: true)) {
              return;
            }
            if (!active()) return;
            await settings
                .write(client, bytes, remote?.etag)
                .timeout(const Duration(seconds: 20));
            notice(_t('Uploaded to WebDAV', '已上传至 WebDAV'));
            return;
          }
          if (remote == null) {
            notice(_t('No server layout found', '服务器上没有该布局'));
            return;
          }
          incoming = remote.data;
        } finally {
          client.close(force: true);
        }
      }
      if (!active() || !await _confirmLayout(incoming) || !active()) return;
      _checkpoint();
      setState(() {
        _selectPreset(incoming!['preset']);
        _applyLayout(incoming['layout']);
      });
      await _save();
    } on _DavConflict {
      notice(_t(
          'Server file changed or lacks a strong ETag. Download first or use a new filename.',
          '服务器文件有变化或缺少强 ETag，请先下载或使用新文件名。'));
    } catch (error) {
      if (active()) {
        notice(_t('Transfer failed. Check the layout file, address and access.',
            '传输失败，请检查布局文件、地址和权限。'));
      }
    }
  }
}

class _DavConflict implements Exception {}

class _DavRequest {
  const _DavRequest(this.url, this.user, this.password, this.upload);
  final Uri url;
  final String user, password;
  final bool upload;

  Future<HttpClientRequest> _request(HttpClient client, String method) async {
    final req = await client.openUrl(method, url);
    req.followRedirects = false;
    if (user.isNotEmpty) {
      req.headers.set(HttpHeaders.authorizationHeader,
          'Basic ${base64Encode(utf8.encode("$user:$password"))}');
    }
    return req;
  }

  Future<({Map<String, dynamic> data, String etag})?> read(
      HttpClient client) async {
    final req = await _request(client, 'GET');
    final res = await req.close();
    if (res.statusCode == 404) return null;
    if (res.statusCode != 200) throw const HttpException('Read failed');
    final bytes = <int>[];
    await for (final chunk in res) {
      if (bytes.length + chunk.length > _maxLayoutBytes) {
        throw const FormatException();
      }
      bytes.addAll(chunk);
    }
    return (
      data: _decodeLayout(bytes),
      etag: res.headers.value(HttpHeaders.etagHeader) ?? ''
    );
  }

  Future<void> write(HttpClient client, List<int> bytes, String? etag) async {
    if (etag != null && !(etag.startsWith('"') && etag.endsWith('"'))) {
      throw _DavConflict();
    }
    final req = await _request(client, 'PUT');
    req.headers.contentType = ContentType.json;
    req.headers.set(etag == null ? 'If-None-Match' : 'If-Match', etag ?? '*');
    req.add(bytes);
    final res = await req.close();
    if (res.statusCode == 412) throw _DavConflict();
    if (![200, 201, 204].contains(res.statusCode)) {
      throw const HttpException('Write failed');
    }
  }
}

class _DavDialog extends StatefulWidget {
  const _DavDialog({required this.zh});
  final bool zh;
  @override
  State<_DavDialog> createState() => _DavDialogState();
}

class _DavDialogState extends State<_DavDialog> {
  String address = '', user = '', password = '';
  bool invalid = false;
  void submit(bool upload) {
    final uri = Uri.tryParse(address.trim());
    if (uri == null ||
        uri.scheme != 'https' ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty ||
        uri.hasQuery ||
        uri.hasFragment ||
        !uri.path.endsWith('.json')) {
      setState(() => invalid = true);
      return;
    }
    Navigator.pop(context, _DavRequest(uri, user, password, upload));
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
          insetPadding:
              const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
          title: Row(children: [
            const Icon(Icons.cloud_sync_outlined),
            const SizedBox(width: 12),
            Text(widget.zh ? 'WebDAV 同步' : 'WebDAV sync'),
          ]),
          content: SingleChildScrollView(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(
                widget.zh
                    ? '两台设备使用同一个 HTTPS 文件地址。仅传输当前布局，不保存密码。'
                    : 'Use the same HTTPS file URL on both devices. Only the active layout is sent. Passwords are not saved.',
                style: TextStyle(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                    fontSize: 13,
                    height: 1.5)),
            const SizedBox(height: 22),
            TextField(
                textInputAction: TextInputAction.next,
                keyboardType: TextInputType.url,
                autocorrect: false,
                onChanged: (v) => address = v,
                decoration: InputDecoration(
                    prefixIcon: const Icon(Icons.link_rounded, size: 20),
                    labelText: widget.zh ? '布局文件地址' : 'Layout file URL',
                    hintText: 'https://…/keys.json',
                    errorText: invalid
                        ? (widget.zh
                            ? '请输入以 .json 结尾的 HTTPS 地址'
                            : 'Enter an HTTPS URL ending in .json')
                        : null)),
            const SizedBox(height: 16),
            TextField(
                autocorrect: false,
                textInputAction: TextInputAction.next,
                onChanged: (v) => user = v,
                decoration: InputDecoration(
                    prefixIcon:
                        const Icon(Icons.person_outline_rounded, size: 20),
                    labelText: widget.zh ? '用户名' : 'Username')),
            const SizedBox(height: 16),
            TextField(
                obscureText: true,
                autocorrect: false,
                enableSuggestions: false,
                onChanged: (v) => password = v,
                decoration: InputDecoration(
                    prefixIcon:
                        const Icon(Icons.lock_outline_rounded, size: 20),
                    labelText: widget.zh ? '密码' : 'Password')),
          ])),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(context),
                child: Text(widget.zh ? '取消' : 'Cancel')),
            OutlinedButton(
                onPressed: () => submit(true),
                child: Text(widget.zh ? '上传' : 'Upload')),
            FilledButton(
                style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xff086bd8),
                    foregroundColor: Colors.white),
                onPressed: () => submit(false),
                child: Text(widget.zh ? '下载' : 'Download')),
          ]);
}
