import 'dart:convert';
import 'dart:async';
import 'package:flutter/foundation.dart';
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
                    color: Colors.black.withValues(alpha: 0.2),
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

      // 백엔드에 로그인 요청
      final response = await http.post(
        Uri.parse('$_backendBaseUrl/api/v1/auth/login'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'provider': 'GOOGLE',
          'providerUserId': providerUserId,
        }),
      );

      if (kDebugMode) {
        debugPrint('[백엔드 응답] ${response.statusCode}');
      }

      if (response.statusCode == 200 || response.statusCode == 201) {
        final data = jsonDecode(response.body);
        final accessToken = data['data']['accessToken'] as String;
        final refreshToken = data['data']['refreshToken'] as String;
        final name = (data['data']['name'] as String?) ?? account.displayName ?? '사용자';
        final profileUrl = (data['data']['profileUrl'] as String?) ?? account.photoUrl;
        final email = account.email;

        // AppBridge를 통해 웹앱에 로그인 완료 알림 → 웹앱이 React 상태 업데이트 후 /hex 이동
        await webViewController?.evaluateJavascript(source: '''
          (function() {
            if (window.AppBridge && typeof window.AppBridge.onLoginSuccess === 'function') {
              window.AppBridge.onLoginSuccess({
                accessToken: ${jsonEncode(accessToken)},
                refreshToken: ${jsonEncode(refreshToken)},
                name: ${jsonEncode(name)},
                profileUrl: ${jsonEncode(profileUrl)},
                providerUserId: ${jsonEncode(providerUserId)},
                email: ${jsonEncode(email)},
                provider: "google"
              });
            } else {
              console.warn('[AppBridge] not ready, fallback to direct navigation');
              localStorage.setItem('authToken', ${jsonEncode(accessToken)});
              localStorage.setItem('refreshToken', ${jsonEncode(refreshToken)});
              window.location.href = '/hex';
            }
          })();
        ''');

        if (kDebugMode) debugPrint('[AppBridge] onLoginSuccess 호출 완료');
      } else if (response.statusCode == 400) {
        final data = jsonDecode(response.body);
        if (data['code'] == 'AUTH101') {
          // 미가입 사용자 → 회원가입 페이지로 이동
          await webViewController?.loadUrl(
            urlRequest: URLRequest(
              url: WebUri("https://beeve-web.vercel.app/auth/additional-info"),
            ),
          );
          if (kDebugMode) debugPrint('[미가입 사용자] 회원가입 페이지로 이동');
        }
      } else {
        if (kDebugMode) debugPrint('[백엔드 로그인 실패] ${response.statusCode}');
      }
    } catch (e) {
      if (kDebugMode) debugPrint('[Google 로그인 오류] $e');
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
                if (kDebugMode) debugPrint("웹뷰 에러: ${error.description}");
                setState(() => isLoading = false);
              },
              onReceivedHttpError: (controller, request, response) {
                if (kDebugMode) debugPrint("HTTP 에러: ${response.statusCode}");
              },
              onPermissionRequest: (controller, request) async {
                // 카메라/마이크는 BPM 측정에 필요하므로 사용자에게 확인 후 허용
                final allowed = await showDialog<bool>(
                  context: context,
                  builder: (ctx) => AlertDialog(
                    title: const Text('권한 요청'),
                    content: const Text('BPM 측정을 위해 카메라 및 마이크 접근이 필요합니다. 허용하시겠습니까?'),
                    actions: [
                      TextButton(
                        onPressed: () => Navigator.of(ctx).pop(false),
                        child: const Text('거부'),
                      ),
                      TextButton(
                        onPressed: () => Navigator.of(ctx).pop(true),
                        child: const Text('허용'),
                      ),
                    ],
                  ),
                );
                return PermissionResponse(
                  resources: request.resources,
                  action: (allowed == true)
                      ? PermissionResponseAction.GRANT
                      : PermissionResponseAction.DENY,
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
                if (kDebugMode) debugPrint("웹뷰 콘솔: ${consoleMessage.message}");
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
