import 'dart:convert';
import 'dart:typed_data';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supermarket_staff/core/providers.dart';
import 'package:supermarket_staff/app.dart';
import 'package:supermarket_staff/core/router.dart';
import 'package:supermarket_staff/core/theme/app_colors.dart';
import 'package:supermarket_staff/core/theme/app_theme.dart';
import 'package:supermarket_staff/features/auth/auth_controller.dart';
import 'package:supermarket_staff/features/auth/auth_models.dart';
import 'package:supermarket_staff/features/auth/auth_repository.dart';
import 'package:supermarket_staff/features/auth/first_password_screen.dart';
import 'helpers.dart';

class SetupApi implements HttpClientAdapter {
  final requests = <RequestOptions>[];
  bool rejectProof = false;
  @override
  void close({bool force = false}) {}
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? stream,
    Future<void>? cancel,
  ) async {
    requests.add(options);
    final headers = {
      Headers.contentTypeHeader: ['application/json'],
    };
    if (options.path == '/api/auth/login') {
      return ResponseBody.fromString(
        jsonEncode({
          'accessToken': '',
          'expiresAt': '2099-01-01T00:00:00Z',
          'passwordChangeRequired': true,
          'passwordChangeToken': 'restricted-setup-proof',
          'user': {
            'userId': 'pending',
            'email': 'new@example.test',
            'fullName': 'New staff',
            'role': 'STAFF',
            'status': 'PENDING_ACTIVATION',
          },
        }),
        200,
        headers: headers,
      );
    }
    if (options.path == '/api/auth/first-password') {
      return rejectProof
          ? ResponseBody.fromString(
              jsonEncode({
                'code': 'INITIAL_PASSWORD_INVALID',
                'detail': 'Sign in again with your latest temporary password.',
              }),
              400,
              headers: headers,
            )
          : ResponseBody.fromString('', 204);
    }
    return ResponseBody.fromString(
      '{"code":"UNEXPECTED_REQUEST"}',
      500,
      headers: headers,
    );
  }
}

Future<({ProviderContainer container, SetupApi api, MemorySessionStore store})>
setup() async {
  final api = SetupApi();
  final dio = Dio(BaseOptions(baseUrl: 'https://example.test'))
    ..httpClientAdapter = api;
  final store = MemorySessionStore();
  final container = ProviderContainer(
    overrides: [
      sessionStoreProvider.overrideWithValue(store),
      dioProvider.overrideWithValue(dio),
      authRepositoryProvider.overrideWithValue(HttpAuthRepository(dio)),
    ],
  );
  addTearDown(() {
    container.dispose();
    dio.close();
  });
  container.read(authControllerProvider);
  for (
    var i = 0;
    i < 20 && container.read(authControllerProvider) is AuthRestoring;
    i++
  ) {
    await Future<void>.delayed(const Duration(milliseconds: 5));
  }
  return (container: container, api: api, store: store);
}

void main() {
  testWidgets(
    'router keeps pending users on password setup even when a work route is requested',
    (tester) async {
      final w = (await tester.runAsync(setup))!;
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: w.container,
          child: const StaffApp(),
        ),
      );
      await tester.pumpAndSettle();
      await tester.runAsync(
        () => w.container
            .read(authControllerProvider.notifier)
            .signIn(
              email: 'new@example.test',
              password: 'Temporary-password!',
              remember: true,
            ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Choose your own password'), findsOneWidget);
      w.container.read(routerProvider).go('/tasks');
      await tester.pumpAndSettle();
      expect(find.text('Choose your own password'), findsOneWidget);
      expect(w.api.requests.map((r) => r.path), ['/api/auth/login']);
      expect(w.store.saved, isNull);
    },
  );
  test(
    'temporary login never fetches work permissions or persists an access session',
    () async {
      final w = await setup();
      await w.container
          .read(authControllerProvider.notifier)
          .signIn(
            email: 'new@example.test',
            password: 'Temporary-password!',
            remember: true,
          );
      final state = w.container.read(authControllerProvider);
      expect(state, isA<FirstPasswordRequired>());
      expect(state.session, isNull);
      expect(w.store.saved, isNull);
      expect(w.api.requests.map((r) => r.path), ['/api/auth/login']);
    },
  );

  test(
    'first password uses a restricted proof and returns to sign-in without auto-login',
    () async {
      final w = await setup();
      final auth = w.container.read(authControllerProvider.notifier);
      await auth.signIn(
        email: 'new@example.test',
        password: 'Temporary-password!',
        remember: true,
      );
      await auth.completeFirstPassword('my-new-password!', 'my-new-password!');
      expect(w.container.read(authControllerProvider), isA<SignedOut>());
      expect(
        (w.container.read(authControllerProvider) as SignedOut).email,
        'new@example.test',
      );
      expect(w.store.saved, isNull);
      final request = w.api.requests.last;
      expect(request.data, {
        'token': 'restricted-setup-proof',
        'password': 'my-new-password!',
        'confirmPassword': 'my-new-password!',
      });
      expect(request.headers['Authorization'], isNull);
    },
  );

  test('a superseded setup proof cannot produce a signed-in session', () async {
    final w = await setup();
    final auth = w.container.read(authControllerProvider.notifier);
    await auth.signIn(
      email: 'new@example.test',
      password: 'Temporary-password!',
      remember: false,
    );
    w.api.rejectProof = true;
    await expectLater(
      auth.completeFirstPassword('my-new-password!', 'my-new-password!'),
      throwsA(isA<SignInFailure>()),
    );
    expect(w.container.read(authControllerProvider).session, isNull);
    expect(w.store.saved, isNull);
    await auth.signOut();
    expect(w.container.read(authControllerProvider), isA<SignedOut>());
  });

  testWidgets(
    'password setup explains the policy, rejects missing special characters and offers visibility',
    (tester) async {
      final w = (await tester.runAsync(setup))!;
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: w.container,
          child: MaterialApp(
            theme: buildTheme(AppColors.light, Brightness.light),
            home: const FirstPasswordScreen(),
          ),
        ),
      );
      await tester.enterText(find.byType(TextFormField).first, 'abcdefgh');
      await tester.enterText(find.byType(TextFormField).last, 'abcdefgh');
      await tester.ensureVisible(find.text('Save new password'));
      await tester.tap(find.text('Save new password'));
      await tester.pump();
      expect(
        find.text('Use at least 8 characters and 1 special character.'),
        findsOneWidget,
      );
      expect(w.api.requests, isEmpty);
      await tester.ensureVisible(find.byTooltip('Show password'));
      await tester.tap(find.byTooltip('Show password'));
      await tester.pump();
      expect(find.byTooltip('Hide password'), findsOneWidget);
    },
  );
}
