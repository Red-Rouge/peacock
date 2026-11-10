import 'dart:collection';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:get/get.dart';
import 'package:peacock/controller/navigation/navigation.dart';
import 'package:peacock/page/web/web_back.dart';
import 'package:peacock/utils/floating_tip.dart';

const String _penScript = r'''
(function () {
  if (window.__peacockPen) return;
  window.__peacockPen = true;

  function post(name, payload) {
    try { window.flutter_inappwebview.callHandler(name, payload); } catch (e) {}
  }

  function toHex(value) {
    if (!value) return '';
    value = (value + '').trim();
    if (value.charAt(0) === '#') return value;
    var m = value.match(/rgba?\(([\d.]+)[,\s]+([\d.]+)[,\s]+([\d.]+)/i);
    if (!m) return '';
    function h(n) {
      var v = Math.round(parseFloat(n)).toString(16);
      return v.length < 2 ? '0' + v : v;
    }
    return '#' + h(m[1]) + h(m[2]) + h(m[3]);
  }

  // 解析颜色
  function resolveColor(value) {
    if (!value) return '';
    var direct = toHex(value);
    if (direct) return direct;
    try {
      var probe = document.createElement('span');
      probe.style.color = value;
      probe.style.display = 'none';
      document.body.appendChild(probe);
      var resolved = toHex(getComputedStyle(probe).color);
      document.body.removeChild(probe);
      return resolved;
    } catch (e) {
      return '';
    }
  }

  function colorFromBackgroundImage(image) {
    if (!image || image === 'none') return '';

    var svg = image.match(/url\(["']?data:image\/svg[^)]*/i);
    if (svg) {
      var text = svg[0];
      try {
        text = decodeURIComponent(text);
      } catch (e) {}
      var hexes = text.match(/#[0-9a-fA-F]{6}/g) || text.match(/#[0-9a-fA-F]{3}/g) || [];
      for (var h = 0; h < hexes.length; h++) {
        var candidate = hexes[h].toUpperCase();
        if (candidate === '#FFFFFF' || candidate === '#FFF' ||
            candidate === '#000000' || candidate === '#000') continue;
        return candidate;
      }
    }

    var all = image.match(/rgba?\([^)]+\)/g) || [];
    for (var i = 0; i < all.length; i++) {
      var m = all[i].match(/rgba?\(([\d.]+)[,\s]+([\d.]+)[,\s]+([\d.]+)(?:[,\s]+([\d.]+))?/i);
      if (!m) continue;
      var r = parseFloat(m[1]), g = parseFloat(m[2]), b = parseFloat(m[3]);
      var a = m[4] === undefined ? 1 : parseFloat(m[4]);
      if (a === 0) continue;
      if (r >= 250 && g >= 250 && b >= 250) continue;
      if (r <= 5 && g <= 5 && b <= 5) continue;
      return toHex(all[i]);
    }
    return '';
  }

  function readPenInfo() {
    var btn = document.querySelector('#penBtn');
    var stick = document.querySelector('#penBtn .pen-stick') ||
                document.querySelector('.pen-stick');
    var node = stick || btn;
    if (!node) {
      return {
        color: '', source: 'missing', raw: '',
        cls: '', stickCls: '', style: '', stickStyle: '', bg: '', bgImg: ''
      };
    }

    var info = {
      cls: btn ? (btn.className || '') : '',
      stickCls: stick ? (stick.className || '') : '',
      style: btn ? (btn.getAttribute('style') || '') : '',
      stickStyle: stick ? (stick.getAttribute('style') || '') : '',
      bg: '',
      bgImg: '',
      source: '',
      raw: '',
      color: ''
    };

    var style = getComputedStyle(node);
    var btnStyle = btn ? getComputedStyle(btn) : style;
    info.bg = style.backgroundColor || '';
    var img = style.backgroundImage || '';
    info.bgImg = img.length > 400 ? img.slice(0, 400) : img;

    var vars = ['--c1', '--c2', '--pen-color', '--color'];
    var sources = [style, btnStyle];
    for (var s = 0; s < sources.length; s++) {
      for (var i = 0; i < vars.length; i++) {
        var raw = (sources[s].getPropertyValue(vars[i]) || '').trim();
        if (!raw) continue;
        var hex = resolveColor(raw);
        if (hex) {
          info.color = hex;
          info.source = vars[i];
          info.raw = raw;
          return info;
        }
      }
    }

    var imgHex = colorFromBackgroundImage(img);
    if (imgHex) {
      info.color = imgHex;
      info.source = 'background-image';
      info.raw = info.bgImg;
      return info;
    }

    if (info.bg && info.bg !== 'rgba(0, 0, 0, 0)' && info.bg !== 'transparent') {
      info.color = toHex(info.bg);
      info.source = 'background-color';
      info.raw = info.bg;
      return info;
    }

    var fallback = info.bgImg.match(/rgba?\([^)]+\)/);
    if (fallback && fallback[0]) {
      info.color = toHex(fallback[0]);
      info.source = 'background-image';
      info.raw = info.bgImg;
      return info;
    }

    var fill = style.fill;
    if (fill && fill !== 'none') {
      info.color = toHex(fill) || resolveColor(fill);
      info.source = 'fill';
      info.raw = fill;
      return info;
    }

    info.color = toHex(style.color) || '';
    info.source = info.color ? 'color' : 'unreadable';
    info.raw = style.color || '';
    return info;
  }

  function emitPen() {
    var info = readPenInfo();
    info.first = window.__peacockPenFirst !== false;
    window.__peacockPenFirst = false;
    var payload = JSON.stringify(info);
    if (payload === window.__peacockPenLast) return;
    window.__peacockPenLast = payload;
    post('pagePen', payload);
  }

  var watchedStick = null;
  function watchPen() {
    var btn = document.querySelector('#penBtn');
    var stick = document.querySelector('#penBtn .pen-stick') ||
                document.querySelector('.pen-stick');
    if (!btn && !stick) {
      emitPen();
      return;
    }
    var target = btn || stick;
    if (target !== watchedStick) {
      watchedStick = target;
      new MutationObserver(emitPen).observe(target, { attributes: true });
      if (stick) new MutationObserver(emitPen).observe(stick, { attributes: true });
    }
    emitPen();
  }

  document.addEventListener('click', function (e) {
    if (e.target && e.target.closest && e.target.closest('#penBtn')) {
      setTimeout(emitPen, 0);
    }
  }, true);

  document.addEventListener('keydown', function (e) {
    if (e.key && e.key.length === 1 && e.key >= '0' && e.key <= '9') {
      setTimeout(emitPen, 0);
    }
  }, true);

  function boot() {
    try {
      watchPen();
    } catch (err) {
      post('pagePen', JSON.stringify({
        color: '', source: 'watch-error', raw: String(err), cls: '', style: ''
      }));
    }
  }

  if (document.readyState === 'loading') {
    document.addEventListener('DOMContentLoaded', boot);
  } else {
    boot();
  }
  window.addEventListener('load', boot);
  setTimeout(boot, 1500);
  setTimeout(boot, 4000);

  // 轻量轮询兜底：元素被重建、或首帧没渲染出来时也能重新挂上
  setInterval(boot, 2000);

  try {
    var root = document.documentElement || document;
    new MutationObserver(boot).observe(root, { childList: true, subtree: true });
  } catch (err) {
    post('pagePen', JSON.stringify({
      color: '', source: 'observe-error', raw: String(err), cls: '', style: ''
    }));
  }

  post('pagePen', JSON.stringify({
    color: '', source: 'boot', raw: document.readyState,
    cls: (document.querySelector('#penBtn') || {}).className || '',
    style: ''
  }));
})();
''';

Color? parseHexColor(String hex) {
  var value = hex.trim().replaceFirst('#', '');
  if (value.length == 3) {
    value = value.split('').map((c) => '$c$c').join();
  }
  if (value.length == 6) value = 'ff$value';
  final parsed = int.tryParse(value, radix: 16);
  return parsed == null ? null : Color(parsed);
}

String _short(Object? value, [int max = 80]) {
  final text = (value ?? '').toString();
  return text.length <= max ? text : '${text.substring(0, max)}…';
}

class WebPage extends StatefulWidget {
  const WebPage({
    super.key,
    this.url = 'https://llcall.live/',
    this.title = 'llcall',
    this.isActive,
    this.onPen,
  });

  final String url;
  final String title;

  /// 当前是否显示在前台（IndexedStack 里所有页面都活着，需要靠它判断）
  final bool Function()? isActive;

  /// 右上角全局笔色（PENLIGHT）变化时回调
  final ValueChanged<Color>? onPen;

  @override
  State<WebPage> createState() => _WebPageState();
}

class _WebPageState extends State<WebPage> with AutomaticKeepAliveClientMixin {
  InAppWebViewController? _controller;
  int _progress = 0;
  String? _error;
  bool _linkLights = false;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    WebBackHandlerRegistry.handler = _handleBack;
    if (kDebugMode && !kIsWeb) {
      InAppWebViewController.setWebContentsDebuggingEnabled(true);
    }
  }

  @override
  void dispose() {
    if (WebBackHandlerRegistry.handler == _handleBack) {
      WebBackHandlerRegistry.handler = null;
    }
    super.dispose();
  }

  /// 网页页的返回处理：
  /// 1. 不在前台 → 不拦截，交给外层
  /// 2. 网页能后退 → 网页后退
  /// 3. 后退不了 → 切回主界面（而不是退出 App）
  Future<bool> _handleBack() async {
    final active = widget.isActive;
    if (active != null && !active()) return false;

    final controller = _controller;
    if (controller != null && await controller.canGoBack()) {
      await controller.goBack();
      return true;
    }

    if (active != null) {
      Get.find<NavController>().changePage(0);
      return true;
    }
    return false;
  }

  Future<void> _reload() async {
    setState(() {
      _error = null;
      _progress = 0;
    });
    await _controller?.reload();
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final theme = Theme.of(context);

    return Stack(
      children: [
        InAppWebView(
          initialUrlRequest: URLRequest(url: WebUri(widget.url)),
          initialSettings: InAppWebViewSettings(
            javaScriptEnabled: true,
            mediaPlaybackRequiresUserGesture: false,
            transparentBackground: false,
          ),
          initialUserScripts: UnmodifiableListView<UserScript>([
            UserScript(
              source: _penScript,
              injectionTime: UserScriptInjectionTime.AT_DOCUMENT_START,
              forMainFrameOnly: true,
            ),
          ]),
          onWebViewCreated: (controller) {
            _controller = controller;
            controller.addJavaScriptHandler(
              handlerName: 'pagePen',
              callback: (args) {
                final raw = args.isEmpty ? '' : args.first.toString();
                try {
                  final map = jsonDecode(raw) as Map<String, dynamic>;
                  if (kDebugMode) {
                    debugPrint(
                      '[Web] 笔色 color=${map['color']} '
                      'src=${map['source']} cls=${map['cls']} '
                      'stickCls=${map['stickCls']} '
                      'style=${map['style']} '
                      'bgImg=${_short(map['bgImg'])}',
                    );
                  }
                  // 首次快照只是当前状态，不算"变化"，不发色
                  if (map['first'] == true) return null;
                  if (!_linkLights) return null;

                  final color = parseHexColor(map['color']?.toString() ?? '');
                  if (color != null) widget.onPen?.call(color);
                } catch (_) {
                  if (kDebugMode) debugPrint('[Web] 笔色 $raw');
                }
                return null;
              },
            );
          },
          onProgressChanged: (controller, progress) {
            if (!mounted || progress == _progress) return;
            setState(() => _progress = progress);
          },
          onLoadStart: (controller, url) {
            if (!mounted) return;
            setState(() {
              _error = null;
              _progress = 0;
            });
          },
          onLoadStop: (controller, url) {
            if (!mounted) return;
            setState(() => _progress = 100);
          },
          onReceivedError: (controller, request, error) {
            if (!mounted || request.isForMainFrame != true) return;
            setState(() => _error = '加载失败：${error.description}');
          },
          onReceivedHttpError: (controller, request, response) {
            if (!mounted || request.isForMainFrame != true) return;
            final code = response.statusCode ?? 0;
            if (code >= 400) {
              setState(
                () => _error = 'HTTP $code：${response.reasonPhrase ?? ''}',
              );
            }
          },
        ),
        if (_progress < 100)
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: LinearProgressIndicator(
              value: _progress <= 0 ? null : _progress / 100,
              minHeight: 2,
              backgroundColor: Colors.transparent,
            ),
          ),
        if (_error != null)
          Positioned.fill(
            child: ColoredBox(
              color: theme.scaffoldBackgroundColor,
              child: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.wifi_off, size: 40, color: theme.hintColor),
                    const SizedBox(height: 12),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 32),
                      child: Text(
                        _error!,
                        textAlign: TextAlign.center,
                        style: theme.textTheme.bodySmall,
                      ),
                    ),
                    const SizedBox(height: 16),
                    FilledButton.icon(
                      onPressed: _reload,
                      icon: const Icon(Icons.refresh, size: 18),
                      label: const Text('重新加载'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        Positioned(
          right: 16,
          bottom: 60,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              FloatingActionButton.small(
                heroTag: 'web-link-lights',
                tooltip: _linkLights ? '网页控制灯光：开' : '网页控制灯光：关',
                backgroundColor: _linkLights
                    ? theme.colorScheme.primary
                    : theme.colorScheme.surfaceContainerHighest,
                foregroundColor: _linkLights
                    ? theme.colorScheme.onPrimary
                    : theme.hintColor,
                onPressed: () {
                  setState(() => _linkLights = !_linkLights);
                  floatingTip(
                    _linkLights ? '网页可控制灯光' : '网页不再控制灯光',
                    level: _linkLights
                        ? FloatingTipLevel.success
                        : FloatingTipLevel.info,
                  );
                },
                child: Icon(_linkLights ? Icons.link : Icons.link_off),
              ),
              const SizedBox(height: 10),
              FloatingActionButton.small(
                heroTag: 'web-reload',
                tooltip: '刷新网页',
                onPressed: _reload,
                child: const Icon(Icons.refresh),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
