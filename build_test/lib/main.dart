import 'dart:collection';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:http/http.dart' as http;
import 'package:url_launcher/url_launcher.dart';

const String _backendBaseUrl = 'https://beeve-api-jgehhlwfua-du.a.run.app';

void main() {
  if (kDebugMode) {
    debugPrint('[생명주기] main() 호출됨 (프로세스 시작/콜드 재시작 시점)');
  }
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
      home: const WebViewScreen(),
      debugShowCheckedModeBanner: false,
    );
  }
}


class WebViewScreen extends StatefulWidget {
  const WebViewScreen({super.key});

  @override
  State<WebViewScreen> createState() => _WebViewScreenState();
}

class _WebViewScreenState extends State<WebViewScreen> with WidgetsBindingObserver {
  InAppWebViewController? webViewController;
  bool isLoading = true;
  bool _sessionRestoreAttempted = false;

  static const _accessTokenKey = 'cached_access_token';
  static const _refreshTokenKey = 'cached_refresh_token';
  static const _lastPathKey = 'cached_last_path';
  final _secureStorage = const FlutterSecureStorage();

  // iOS Client ID는 Info.plist GIDClientID에서 자동으로 읽음
  final _googleSignIn = GoogleSignIn(
    scopes: ['email', 'profile'],
  );

  @override
  void initState() {
    super.initState();
    if (kDebugMode) {
      debugPrint('[생명주기] WebViewScreen.initState() 호출됨 (콜드 스타트 시점)');
    }
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // 콜드 재시작이면 이 콜백 없이 main()/initState() 로그가 곧바로 다시 찍히고,
    // 진짜 resume이면 여기서 resumed가 찍힌 뒤 main()/initState() 로그는 찍히지 않는다.
    if (kDebugMode) {
      debugPrint('[생명주기] AppLifecycleState 변경: $state');
    }
  }

  // 저장된 토큰이 있으면 앱 최초 로드 시 AppBridge로 재주입해 세션을 복구한다.
  // 네이티브는 복구용 캐시 역할만 하고, 로그인 여부의 최종 판단은 웹 쪽 로직에 맡긴다.
  Future<void> _restoreSessionIfNeeded() async {
    if (_sessionRestoreAttempted) return;
    _sessionRestoreAttempted = true;

    final accessToken = await _secureStorage.read(key: _accessTokenKey);
    final refreshToken = await _secureStorage.read(key: _refreshTokenKey);
    if (accessToken == null || refreshToken == null) return;

    if (kDebugMode) debugPrint('[세션 복구] 캐시된 토큰으로 AppBridge 재주입');
    await _injectAuthTokens(accessToken: accessToken, refreshToken: refreshToken);

    final lastPath = await _secureStorage.read(key: _lastPathKey);
    final currentUrl = (await webViewController?.getUrl())?.toString();
    if (lastPath != null && lastPath != currentUrl) {
      await webViewController?.loadUrl(
        urlRequest: URLRequest(url: WebUri(lastPath)),
      );
    }
  }

  // 로그인 성공 시(_handleGoogleSignIn)와 세션 복구 시(_restoreSessionIfNeeded) 공용으로 쓰는
  // AppBridge.onLoginSuccess 호출부. 복구 시에는 토큰 외 나머지 필드는 비워서 보낸다.
  Future<void> _injectAuthTokens({
    required String accessToken,
    required String refreshToken,
    String? name,
    String? profileUrl,
    String? providerUserId,
    String? email,
    String provider = 'google',
  }) async {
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
            provider: ${jsonEncode(provider)}
          });
        } else {
          console.warn('[AppBridge] not ready, fallback to direct navigation');
          localStorage.setItem('authToken', ${jsonEncode(accessToken)});
          localStorage.setItem('refreshToken', ${jsonEncode(refreshToken)});
          window.location.href = '/hex';
        }
      })();
    ''');
  }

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
        await _injectAuthTokens(
          accessToken: accessToken,
          refreshToken: refreshToken,
          name: name,
          profileUrl: profileUrl,
          providerUserId: providerUserId,
          email: email,
        );

        // 콜드 재시작 시 세션 복구용으로 네이티브에도 토큰 캐시
        await _secureStorage.write(key: _accessTokenKey, value: accessToken);
        await _secureStorage.write(key: _refreshTokenKey, value: refreshToken);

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
              // 프론트가 window.FlutterBridge.postMessage(...)로 호출하므로,
              // 페이지 스크립트 실행 전에 해당 인터페이스를 미리 만들어둔다.
              initialUserScripts: UnmodifiableListView<UserScript>([
                UserScript(
                  source: '''
                    window.FlutterBridge = {
                      postMessage: function(message) {
                        window.flutter_inappwebview.callHandler('FlutterBridge', message);
                      }
                    };
                  ''',
                  injectionTime: UserScriptInjectionTime.AT_DOCUMENT_START,
                ),
              ]),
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
                // 프론트가 window.FlutterBridge.postMessage(...)로 보내는 메시지 수신
                controller.addJavaScriptHandler(
                  handlerName: 'FlutterBridge',
                  callback: (args) async {
                    if (args.isEmpty) return;

                    Map<String, dynamic>? data;
                    final raw = args.first;
                    if (raw is String) {
                      try {
                        final decoded = jsonDecode(raw);
                        if (decoded is Map) data = Map<String, dynamic>.from(decoded);
                      } catch (e) {
                        if (kDebugMode) debugPrint('[FlutterBridge] 메시지 파싱 오류: $e');
                      }
                    } else if (raw is Map) {
                      data = Map<String, dynamic>.from(raw);
                    }

                    if (data != null && data['type'] == 'logout') {
                      // 웹에서 로그아웃 발생 → 네이티브 캐시 토큰도 함께 삭제 (웹-네이티브 불일치 방지)
                      if (kDebugMode) {
                        debugPrint('[FlutterBridge] 로그아웃 이벤트 수신 → 네이티브 캐시 토큰 삭제');
                      }
                      await _secureStorage.delete(key: _accessTokenKey);
                      await _secureStorage.delete(key: _refreshTokenKey);
                      await _secureStorage.delete(key: _lastPathKey);
                    }
                  },
                );
              },
              onLoadStart: (controller, url) {
                setState(() => isLoading = true);
              },
              onLoadStop: (controller, url) async {
                setState(() => isLoading = false);
                await _restoreSessionIfNeeded();
                if (url != null) {
                  await _secureStorage.write(
                    key: _lastPathKey,
                    value: url.toString(),
                  );
                }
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
                if (url == null) return NavigationActionPolicy.ALLOW;

                if (url.scheme == 'app-settings') {
                  // 앱 설정 화면으로 이동 (예: 카메라/마이크 권한 재설정)
                  final settingsUri = Uri.parse(url.toString());
                  if (await canLaunchUrl(settingsUri)) {
                    await launchUrl(settingsUri);
                  }
                  // WebView 이동은 취소 → 현재 페이지 유지 (홈으로 리로드되는 것 방지)
                  return NavigationActionPolicy.CANCEL;
                }

                if (url.host.contains('accounts.google.com')) {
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
