import 'package:flutter/material.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';

class WebPage extends StatefulWidget {
  const WebPage({
    super.key,
    this.url = 'https://llcall.live/',
    this.title = 'llcall',
  });

  final String url;
  final String title;

  @override
  State<WebPage> createState() => _WebPageState();
}

class _WebPageState extends State<WebPage>
    with AutomaticKeepAliveClientMixin {
  InAppWebViewController? _controller;
  int _progress = 0;
  String? _error;

  @override
  bool get wantKeepAlive => true;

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
          onWebViewCreated: (controller) => _controller = controller,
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
              setState(() => _error = 'HTTP $code：${response.reasonPhrase ?? ''}');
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
      ],
    );
  }
}
