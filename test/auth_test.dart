import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supermarket_staff/core/api/api_exception.dart';
import 'package:supermarket_staff/core/providers.dart';
import 'package:supermarket_staff/core/push_notifications.dart';
import 'package:supermarket_staff/features/auth/auth_controller.dart';
import 'package:supermarket_staff/features/auth/auth_models.dart';
import 'package:supermarket_staff/features/auth/auth_repository.dart';

import 'helpers.dart';

ProviderContainer containerWith(MemorySessionStore store) {
  final container = ProviderContainer(
    overrides: [
      sessionStoreProvider.overrideWithValue(store),
      authRepositoryProvider.overrideWithValue(MockAuthRepository()),
    ],
  );
  addTearDown(container.dispose);
  return container;
}

Future<AuthState> settled(ProviderContainer container) async {
  final done = Completer<AuthState>();
  final subscription = container.listen(authControllerProvider, (_, state) {
    if (state is! AuthRestoring && !done.isCompleted) done.complete(state);
  }, fireImmediately: true);
  try {
    return await done.future.timeout(const Duration(seconds: 3));
  } finally {
    subscription.close();
  }
}

void main() {
  test('a cached disabled Staff never enters the workspace during restoration', () async {
    final store = MemorySessionStore(sessionFor(staffUser));
    final repo = _DelayedAccountLookup();
    final container = ProviderContainer(overrides: [
      sessionStoreProvider.overrideWithValue(store),
      authRepositoryProvider.overrideWithValue(repo),
    ]);
    addTearDown(container.dispose);
    final transitions = <AuthState>[];
    container.listen(authControllerProvider, (_, state) => transitions.add(state));
    await repo.started.future;
    final whileChecking = container.read(authControllerProvider);
    repo.account.completeError(const ApiException(status: 401, message: 'Account unavailable'));
    await Future<void>.delayed(Duration.zero);
    expect(whileChecking, isA<AuthRestoring>());
    expect(transitions.whereType<SignedIn>(), isEmpty);
    expect(container.read(authControllerProvider).session, isNull);
    expect(store.saved, isNull);
  });

  test('a staff account signs in and the session is remembered', () async {
    final store = MemorySessionStore();
    final container = containerWith(store);
    expect(await settled(container), isA<SignedOut>());

    final stages = <SignInStage>[];
    await container
        .read(authControllerProvider.notifier)
        .signIn(
          email: 'linh@store.test',
          password: MockAuthRepository.password,
          remember: true,
          onStage: stages.add,
        );

    expect(container.read(authControllerProvider), isA<SignedIn>());
    expect(stages, SignInStage.values);
    expect(store.saved?.user.role, 'STAFF');
  });

  test(
    'a non-staff account is refused with a clear message and nothing is saved',
    () async {
      final store = MemorySessionStore();
      final container = containerWith(store);
      await settled(container);

      await expectLater(
        container
            .read(authControllerProvider.notifier)
            .signIn(
              email: 'manager@store.test',
              password: MockAuthRepository.password,
              remember: true,
            ),
        throwsA(
          isA<SignInFailure>().having(
            (e) => e.message,
            'message',
            contains('Manager accounts use the web console'),
          ),
        ),
      );
      expect(container.read(authControllerProvider), isA<SignedOut>());
      expect(store.saved, isNull);
    },
  );

  test('a wrong password reads as incorrect credentials', () async {
    final container = containerWith(MemorySessionStore());
    await settled(container);
    await expectLater(
      container
          .read(authControllerProvider.notifier)
          .signIn(email: 'linh@store.test', password: 'nope', remember: false),
      throwsA(
        isA<SignInFailure>().having(
          (e) => e.message,
          'message',
          'Email or password is incorrect.',
        ),
      ),
    );
  });

  test(
    'a remembered session restores, and an expired one shows Session expired',
    () async {
      final valid = containerWith(MemorySessionStore(sessionFor(staffUser)));
      expect(await settled(valid), isA<SignedIn>());

      final expiredStore = MemorySessionStore(
        sessionFor(staffUser, validFor: const Duration(minutes: -1)),
      );
      final expired = containerWith(expiredStore);
      final state = await settled(expired);
      expect(state, isA<SessionExpired>());
      expect((state as SessionExpired).user.email, staffUser.email);
      expect(expiredStore.saved, isNull);
    },
  );

  test(
    'a 401 during use ends the session but keeps who was signed in',
    () async {
      final container = containerWith(
        MemorySessionStore(sessionFor(staffUser)),
      );
      await settled(container);
      container.read(authControllerProvider.notifier).expire();
      final state = container.read(authControllerProvider);
      expect(state, isA<SessionExpired>());
      expect((state as SessionExpired).user.fullName, 'Nguyễn Linh');
    },
  );

  test(
    'explicit sign out revokes this installation before clearing the session',
    () async {
      final sessionStore = MemorySessionStore(sessionFor(staffUser));
      final deviceStore = _MemoryDeviceStore()..value = 'device-1';
      final deviceApi = _FakeDeviceApi();
      final container = ProviderContainer(
        overrides: [
          sessionStoreProvider.overrideWithValue(sessionStore),
          authRepositoryProvider.overrideWithValue(MockAuthRepository()),
          pushMessagingProvider.overrideWithValue(const NoopPushMessaging()),
          deviceIdentityStoreProvider.overrideWithValue(deviceStore),
          deviceRegistrationApiProvider.overrideWithValue(deviceApi),
        ],
      );
      addTearDown(container.dispose);
      expect(await settled(container), isA<SignedIn>());

      await container.read(authControllerProvider.notifier).signOut();

      expect(deviceApi.revoked, ['device-1']);
      expect(sessionStore.saved, isNull);
      expect(container.read(authControllerProvider), isA<SignedOut>());
    },
  );
}

class _DelayedAccountLookup extends MockAuthRepository {
  final started = Completer<void>();
  final account = Completer<AuthUser>();

  @override
  Future<AuthUser> me(String accessToken) {
    started.complete();
    return account.future;
  }
}

class _FakeDeviceApi implements DeviceRegistrationApi {
  final revoked = <String>[];

  @override
  Future<String> register({
    required String fcmToken,
    required String platform,
    String? deviceId,
  }) async => deviceId ?? 'device-1';

  @override
  Future<void> revoke(String deviceId) async => revoked.add(deviceId);
}

class _MemoryDeviceStore implements DeviceIdentityStore {
  String? value;
  @override
  Future<void> clear() async => value = null;
  @override
  Future<String?> read() async => value;
  @override
  Future<void> write(String value) async => this.value = value;
  String? token;
  @override
  Future<String?> readToken() async => token;
  @override
  Future<void> writeToken(String value) async => token = value;
}
