import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:washer/core/env/app_environment.dart';
import 'package:washer/core/network/error.dart';
import 'package:washer/features/auth/data/repositories/auth_repository.dart';
import 'package:washer/features/auth/presentation/providers/login_provider.dart';
import 'package:washer/features/auth/presentation/providers/oauth_transaction.dart';
import 'package:washer/features/auth/presentation/screens/login_screen.dart';

/// 서버 로그인 호출을 기록하는 fake.
class _RecordingAuthRepository implements AuthRepository {
  final logins = <({String authCode, String redirectUri, String? verifier})>[];

  /// 설정하면 서버 로그인 응답을 테스트가 끝낼 때까지 미룬다.
  Completer<void>? response;

  @override
  Future<void> login({
    required String authCode,
    required String redirectUri,
    String? codeVerifier,
  }) async {
    logins.add((
      authCode: authCode,
      redirectUri: redirectUri,
      verifier: codeVerifier,
    ));
    await response?.future;
  }

  @override
  Future<void> logout() async {}
}

/// 인가 브라우저. 열린 URL을 기록하고 테스트가 정한 callback을 돌려준다.
class _FakeBrowser {
  final openedUrls = <Uri>[];
  final pending = <Completer<String>>[];

  Future<String> authenticate({
    required String url,
    required String callbackUrlScheme,
  }) {
    openedUrls.add(Uri.parse(url));
    final completer = Completer<String>();
    pending.add(completer);
    return completer.future;
  }

  String get lastState => openedUrls.last.queryParameters['state']!;
}

void main() {
  late _RecordingAuthRepository repository;
  late _FakeBrowser browser;
  late ProviderContainer container;

  setUp(() {
    repository = _RecordingAuthRepository();
    browser = _FakeBrowser();
    container = ProviderContainer(
      overrides: [
        appEnvironmentProvider.overrideWithValue(
          AppEnvironment.test(
            oauthBaseUrl: 'https://oauth.example.test/v1/oauth/authorize',
            oauthClientId: 'client',
          ),
        ),
        authRepositoryProvider.overrideWithValue(repository),
        webAuthenticatorProvider.overrideWithValue(browser.authenticate),
      ],
    );
    addTearDown(container.dispose);
  });

  LoginNotifier notifier() => container.read(loginProvider.notifier);

  Future<void> settle() => Future<void>.delayed(Duration.zero);

  test('정상 callback이면 인가 요청에 보낸 challenge의 verifier로 로그인한다', () async {
    final login = notifier().login();
    await settle();
    final state = browser.lastState;
    browser.pending.single.complete(
      'com.washer.v2://auth/callback?code=abc&state=$state',
    );

    expect(await login, isTrue);
    expect(repository.logins.single.authCode, 'abc');
    final query = browser.openedUrls.single.queryParameters;
    expect(query['code_challenge_method'], 'S256');
    expect(
      OAuthTransaction(
        state: state,
        codeVerifier: repository.logins.single.verifier!,
      ).codeChallenge,
      query['code_challenge'],
    );
  });

  test('state가 다른 callback은 서버에 보내지 않고 실패로 알린다', () async {
    final login = notifier().login();
    await settle();
    browser.pending.single.complete(
      'com.washer.v2://auth/callback?code=abc&state=forged',
    );

    expect(await login, isFalse);
    expect(repository.logins, isEmpty);
    expect(container.read(loginProvider).hasError, isTrue);
  });

  test('이전 트랜잭션의 callback은 다음 로그인에서 쓸 수 없다', () async {
    final first = notifier().login();
    await settle();
    final oldState = browser.lastState;
    browser.pending.single.complete(
      'com.washer.v2://auth/callback?code=old&state=$oldState',
    );
    await first;

    final second = notifier().login();
    await settle();
    browser.pending.last.complete(
      'com.washer.v2://auth/callback?code=old&state=$oldState',
    );

    expect(await second, isFalse);
    expect(repository.logins.map((l) => l.authCode), ['old']);
    expect(browser.lastState, isNot(oldState));
  });

  test('로그인마다 다른 verifier를 쓴다', () async {
    for (var i = 0; i < 2; i++) {
      final login = notifier().login();
      await settle();
      browser.pending.last.complete(
        'com.washer.v2://auth/callback?code=c$i&state=${browser.lastState}',
      );
      await login;
    }

    expect(repository.logins, hasLength(2));
    expect(repository.logins[0].verifier, isNot(repository.logins[1].verifier));
  });

  test('진행 중인 로그인이 있으면 새 트랜잭션으로 덮어쓰지 않는다', () async {
    final first = notifier().login();
    await settle();

    expect(await notifier().login(), isFalse);
    expect(browser.openedUrls, hasLength(1));

    browser.pending.single.complete(
      'com.washer.v2://auth/callback?code=abc&state=${browser.lastState}',
    );
    expect(await first, isTrue);
  });

  test('사용자가 브라우저를 닫으면 오류 없이 끝나고 다시 로그인할 수 있다', () async {
    final login = notifier().login();
    await settle();
    browser.pending.single.completeError(
      PlatformException(
        code: 'CANCELED',
        message: 'User canceled authentication',
      ),
    );

    expect(await login, isFalse);
    expect(container.read(loginProvider).hasError, isFalse);
    expect(repository.logins, isEmpty);

    final retry = notifier().login();
    await settle();
    expect(browser.openedUrls, hasLength(2));
    browser.pending.last.complete(
      'com.washer.v2://auth/callback?code=retry&state=${browser.lastState}',
    );
    expect(await retry, isTrue);
    expect(repository.logins.single.authCode, 'retry');
  });

  test('서버 로그인 응답을 기다리는 중에는 새 로그인을 시작하지 않는다', () async {
    repository.response = Completer<void>();
    final first = notifier().login();
    await settle();
    browser.pending.single.complete(
      'com.washer.v2://auth/callback?code=abc&state=${browser.lastState}',
    );
    await settle();
    expect(repository.logins, hasLength(1), reason: '서버 로그인 진행 중');

    expect(await notifier().login(), isFalse);
    expect(browser.openedUrls, hasLength(1), reason: '브라우저 인증을 다시 열지 않는다');

    repository.response!.complete();
    expect(await first, isTrue);
    expect(container.read(loginProvider), isA<AsyncData<void>>());

    // 끝난 뒤에는 다시 로그인할 수 있다.
    repository.response = null;
    unawaited(notifier().login());
    await settle();
    expect(browser.openedUrls, hasLength(2));
  });

  test('플러그인의 미완료 인증 정리도 명시적 취소로 처리한다', () async {
    final login = notifier().login();
    await settle();
    browser.pending.single.completeError(
      PlatformException(code: 'CANCELED', message: 'User canceled login'),
    );
    expect(await login, isFalse);
    expect(repository.logins, isEmpty);
    expect(container.read(loginProvider).hasError, isFalse);
  });

  final authenticationFailures = <String, Object>{
    'FAILED': PlatformException(
      code: 'FAILED',
      message: 'Authentication failed with code: 2',
      details: 'private-authentication-details',
    ),
    '알 수 없는 플랫폼 오류': PlatformException(
      code: 'UNKNOWN_AUTH_ERROR',
      message: 'private-authentication-details',
    ),
    'MissingPluginException': MissingPluginException(
      'private-authentication-details',
    ),
    '일반 예외': Exception('private-authentication-details'),
    'CANCELED 문자열만 포함한 일반 예외': Exception('CANCELED'),
  };
  for (final failure in authenticationFailures.entries) {
    test('${failure.key} 인증 실패는 취소가 아니라 AsyncError로 전달한다', () async {
      final login = notifier().login();
      await settle();
      browser.pending.single.completeError(failure.value);

      expect(await login, isFalse);
      expect(repository.logins, isEmpty);
      final state = container.read(loginProvider);
      expect(state, isA<AsyncError<void>>());
      final error = AppException.from(state.error);
      expect(error.message, '로그인에 실패했습니다. 다시 시도해주세요.');
      expect(error.message, isNot(contains('private-authentication-details')));

      final retry = notifier().login();
      await settle();
      browser.pending.last.complete(
        'com.washer.v2://auth/callback?code=retry&state=${browser.lastState}',
      );
      expect(await retry, isTrue);
      expect(container.read(loginProvider).hasError, isFalse);
    });
  }

  Future<void> showLogin(WidgetTester tester) async {
    final router = GoRouter(
      initialLocation: '/login',
      routes: [
        GoRoute(path: '/login', builder: (_, _) => const LoginScreen()),
        GoRoute(
          path: '/splash',
          builder: (_, _) => const Scaffold(body: Text('test-splash')),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: ScreenUtilInit(
          designSize: const Size(412, 917),
          builder: (_, _) => MaterialApp.router(routerConfig: router),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('정상 callback과 서버 로그인 성공 후 스플래시로 이동한다', (tester) async {
    await showLogin(tester);
    await tester.tap(find.text('DataGSM으로 로그인'));
    await tester.pump();
    browser.pending.single.complete(
      'com.washer.v2://auth/callback?code=abc&state=${browser.lastState}',
    );
    await tester.pumpAndSettle();
    expect(find.text('test-splash'), findsOneWidget);
    expect(repository.logins, hasLength(1));
  });

  testWidgets('브라우저 취소는 오류 토스트 없이 로그인 화면에 머문다', (tester) async {
    await showLogin(tester);
    await tester.tap(find.text('DataGSM으로 로그인'));
    await tester.pump();
    browser.pending.single.completeError(
      PlatformException(
        code: 'CANCELED',
        message: 'User canceled authentication',
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('test-splash'), findsNothing);
    expect(find.text('로그인에 실패했습니다. 다시 시도해주세요.'), findsNothing);
    expect(repository.logins, isEmpty);
    expect(container.read(loginProvider).hasError, isFalse);
  });

  testWidgets('브라우저 FAILED는 로그인 화면에서 공통 오류 토스트로 안내한다', (tester) async {
    await showLogin(tester);
    await tester.tap(find.text('DataGSM으로 로그인'));
    await tester.pump();
    browser.pending.single.completeError(
      PlatformException(
        code: 'FAILED',
        message: 'Authentication failed with code: 2',
        details: 'private-authentication-details',
      ),
    );
    await tester.pump();
    await tester.pump();
    expect(find.text('test-splash'), findsNothing);
    expect(find.text('DataGSM으로 로그인'), findsOneWidget);
    expect(repository.logins, isEmpty);
    expect(container.read(loginProvider).hasError, isTrue);
    expect(find.text('로그인에 실패했습니다. 다시 시도해주세요.'), findsOneWidget);
    expect(find.textContaining('Authentication failed'), findsNothing);
    expect(find.textContaining('private-authentication-details'), findsNothing);
    await tester.pump(const Duration(seconds: 6));
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
  });
}
