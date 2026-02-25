import 'dart:convert';
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:http/http.dart' as http;

const String _backendBaseUrl = 'https://beeve-api-jgehhlwfua-du.a.run.app';

void main() {
  runApp(const BeeveApp());
}

class BeeveApp extends StatelessWidget {
  const BeeveApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Hi-Beeve',
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.blue),
        useMaterial3: true,
      ),
      home: const SplashScreen(),
      debugShowCheckedModeBanner: false,
    );
  }
}

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> {
  @override
  void initState() {
    super.initState();
    Timer(const Duration(seconds: 3), () {
      Navigator.of(context).pushReplacement(
        MaterialPageRoute(builder: (context) => const WebViewScreen()),
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.blue,
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 120,
              height: 120,
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(60),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withOpacity(0.2),
                    blurRadius: 10,
                    offset: const Offset(0, 5),
                  ),
                ],
              ),
              child: const Icon(
                Icons.favorite,
                size: 60,
                color: Colors.red,
              ),
            ),
            const SizedBox(height: 30),
            const Text(
              'Hi-Beeve',
              style: TextStyle(
                fontSize: 32,
                fontWeight: FontWeight.bold,
                color: Colors.white,
              ),
            ),
            const SizedBox(height: 10),
            const Text(
              'BPM 측정 앱',
              style: TextStyle(
                fontSize: 16,
                color: Colors.white70,
              ),
            ),
            const SizedBox(height: 50),
            const CircularProgressIndicator(
              valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
            ),
          ],
        ),
      ),
    );
  }
}

class WebViewScreen extends StatefulWidget {
  const WebViewScreen({super.key});

  @override
  State<WebViewScreen> createState() => _WebViewScreenState();
}

class _WebViewScreenState extends State<WebViewScreen> {
  InAppWebViewController? webViewController;
  bool isLoading = true;

  // iOS Client ID는 Info.plist GIDClientID에서 자동으로 읽음
  final _googleSignIn = GoogleSignIn(
    scopes: ['email', 'profile'],
  );

  Future<void> _handleGoogleSignIn() async {
    try {
      // 기존 세션 초기화 후 로그인
      await _googleSignIn.signOut();
      final account = await _googleSignIn.signIn();
      if (account == null) return; // 사용자가 취소

      final providerUserId = account.id;
      print('[Google 로그인] providerUserId: $providerUserId');

      // 백엔드에 로그인 요청
      final response = await http.post(
        Uri.parse('$_backendBaseUrl/api/v1/auth/login'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'provider': 'GOOGLE',
          'providerUserId': providerUserId,
        }),
      );

      print('[백엔드 응답] ${response.statusCode}: ${response.body}');

      if (response.statusCode == 200 || response.statusCode == 201) {
        final data = jsonDecode(response.body);

        // 백엔드 응답 구조에 맞게 토큰 파싱
        // TODO: 응답 구조가 다르면 경로 조정 (예: data['data']['accessToken'])
        final accessToken = (data['accessToken'] ?? data['data']?['accessToken']) as String;
        final refreshToken = (data['refreshToken'] ?? data['data']?['refreshToken']) as String;

        // WebView localStorage에 토큰 주입 후 페이지 리로드
        await webViewController?.evaluateJavascript(source: '''
          (function() {
            localStorage.setItem('authToken', ${jsonEncode(accessToken)});
            localStorage.setItem('refreshToken', ${jsonEncode(refreshToken)});
            window.location.reload();
          })();
        ''');

        print('[토큰 주입 완료] 페이지 리로드');
      } else {
        print('[백엔드 로그인 실패] ${response.statusCode}: ${response.body}');
      }
    } catch (e) {
      print('[Google 로그인 오류] $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Stack(
          children: [
            InAppWebView(
              initialUrlRequest: URLRequest(
                url: WebUri("https://beeve-web.vercel.app/"),
              ),
              initialSettings: InAppWebViewSettings(
                useShouldOverrideUrlLoading: true,
                mediaPlaybackRequiresUserGesture: false,
                allowsInlineMediaPlayback: true,
                iframeAllow: "camera; microphone; geolocation",
                iframeAllowFullscreen: true,
                allowsBackForwardNavigationGestures: true,
                clearCache: false,
                cacheEnabled: true,
                allowsLinkPreview: true,
                allowsAirPlayForMediaPlayback: true,
                allowUniversalAccessFromFileURLs: true,
                allowFileAccessFromFileURLs: true,
              ),
              onWebViewCreated: (controller) {
                webViewController = controller;
              },
              onLoadStart: (controller, url) {
                setState(() => isLoading = true);
              },
              onLoadStop: (controller, url) async {
                setState(() => isLoading = false);
              },
              onReceivedError: (controller, request, error) {
                print("웹뷰 에러: ${error.description}, URL: ${request.url}");
                setState(() => isLoading = false);
              },
              onReceivedHttpError: (controller, request, response) {
                print("HTTP 에러: ${response.statusCode}, URL: ${request.url}");
              },
              onPermissionRequest: (controller, request) async {
                return PermissionResponse(
                  resources: request.resources,
                  action: PermissionResponseAction.GRANT,
                );
              },
              shouldOverrideUrlLoading: (controller, navigationAction) async {
                final url = navigationAction.request.url;
                if (url != null && url.host.contains('accounts.google.com')) {
                  // Google OAuth → 네이티브 google_sign_in으로 처리
                  _handleGoogleSignIn();
                  return NavigationActionPolicy.CANCEL;
                }
                return NavigationActionPolicy.ALLOW;
              },
              onConsoleMessage: (controller, consoleMessage) {
                print("웹뷰 콘솔: ${consoleMessage.message}");
              },
            ),
            if (isLoading)
              const Center(
                child: CircularProgressIndicator(),
              ),
          ],
        ),
      ),
    );
  }
}
