import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:webview_flutter/webview_flutter.dart';

const String kAppUrl = 'https://ludo-party-11f0.onrender.com';
const Color kBgColor = Color(0xFF070B1A);
const Color kAccentColor = Color(0xFF38BDF8);

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: kBgColor,
      statusBarIconBrightness: Brightness.light,
      systemNavigationBarColor: kBgColor,
      systemNavigationBarIconBrightness: Brightness.light,
    ),
  );
  runApp(const LudrivaApp());
}

class LudrivaApp extends StatelessWidget {
  const LudrivaApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Ludriva - Ludo 8',
      debugShowCheckedModeBanner: false,
      theme: ThemeData.dark().copyWith(
        scaffoldBackgroundColor: kBgColor,
        colorScheme: const ColorScheme.dark(
          primary: kAccentColor,
          surface: kBgColor,
        ),
      ),
      home: const LudoWebViewPage(),
    );
  }
}

class LudoWebViewPage extends StatefulWidget {
  const LudoWebViewPage({super.key});

  @override
  State<LudoWebViewPage> createState() => _LudoWebViewPageState();
}

class _LudoWebViewPageState extends State<LudoWebViewPage> {
  late final WebViewController _controller;
  int _progress = 0;
  bool _hasError = false;
  String _errorMessage = '';

  @override
  void initState() {
    super.initState();
    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(kBgColor)
      // Standard mobile Chrome User-Agent so Google Sign-In & Firebase Auth work cleanly.
      ..setUserAgent(
        'Mozilla/5.0 (Linux; Android 14; Pixel 8) AppleWebKit/537.36 '
        '(KHTML, like Gecko) Chrome/126.0.0.0 Mobile Safari/537.36',
      )
      ..setNavigationDelegate(
        NavigationDelegate(
          onProgress: (progress) {
            if (!mounted) return;
            setState(() => _progress = progress);
          },
          onPageStarted: (_) {
            if (!mounted) return;
            setState(() {
              _hasError = false;
              _errorMessage = '';
            });
          },
          onWebResourceError: (error) {
            if (error.isForMainFrame != true || !mounted) return;
            setState(() {
              _hasError = true;
              _errorMessage = error.description;
            });
          },
        ),
      )
      ..loadRequest(Uri.parse(kAppUrl));
  }

  Future<void> _handleBack() async {
    if (await _controller.canGoBack()) {
      await _controller.goBack();
      return;
    }
    if (mounted) {
      await SystemNavigator.pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _handleBack();
      },
      child: Scaffold(
        backgroundColor: kBgColor,
        body: SafeArea(
          child: Stack(
            children: [
              if (_hasError)
                _OfflineView(
                  message: _errorMessage,
                  onRetry: () {
                    setState(() => _hasError = false);
                    _controller.loadRequest(Uri.parse(kAppUrl));
                  },
                )
              else
                WebViewWidget(controller: _controller),
              if (_progress < 100 && !_hasError)
                LinearProgressIndicator(
                  value: _progress / 100.0,
                  minHeight: 3,
                  backgroundColor: kBgColor,
                  valueColor: const AlwaysStoppedAnimation<Color>(kAccentColor),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _OfflineView extends StatelessWidget {
  const _OfflineView({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.wifi_off_rounded, size: 56, color: kAccentColor),
            const SizedBox(height: 16),
            const Text(
              'Unable to connect to Ludriva',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(
              message.isEmpty ? 'Check your internet connection and try again.' : message,
              style: const TextStyle(color: Colors.white70),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 20),
            FilledButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh),
              label: const Text('Retry'),
            ),
          ],
        ),
      ),
    );
  }
}
