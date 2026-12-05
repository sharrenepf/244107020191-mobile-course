import 'dart:typed_data';

import 'package:campus_notify/core/failures.dart';
import 'package:campus_notify/core/format.dart';
import 'package:campus_notify/features/auth/data/repositories/auth_repository_impl.dart';
import 'package:campus_notify/features/auth/domain/entities/auth_session.dart';
import 'package:campus_notify/features/auth/domain/repositories/auth_repository.dart';
import 'package:campus_notify/features/auth/presentation/providers/auth_providers.dart';
import 'package:campus_notify/routes.dart';
import 'package:campus_notify/shared/data/api_client.dart';
import 'package:campus_notify/shared/data/api_errors.dart';
import 'package:campus_notify/shared/data/token_store.dart';
import 'package:campus_notify/shared/providers.dart';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

/// TokenStore palsu di memori (tanpa secure storage asli).
class FakeTokenStore implements TokenStore {
  String? access;
  String? refresh;

  @override
  Future<void> save({required String access, required String refresh}) async {
    this.access = access;
    this.refresh = refresh;
  }

  @override
  Future<String?> readAccess() async => access;

  @override
  Future<String?> readRefresh() async => refresh;

  @override
  Future<void> clear() async {
    access = null;
    refresh = null;
  }
}

/// Adapter palsu: token 'old' -> 401, 'forbidden' -> 403, token lain -> 200.
class _Adapter implements HttpClientAdapter {
  int calls = 0;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    calls++;
    final authHeader = options.headers['Authorization'];
    if (authHeader == 'Bearer old') {
      return ResponseBody.fromString('{}', 401, headers: {
        Headers.contentTypeHeader: ['application/json'],
      });
    }
    if (authHeader == 'Bearer forbidden') {
      return ResponseBody.fromString('{}', 403, headers: {
        Headers.contentTypeHeader: ['application/json'],
      });
    }
    return ResponseBody.fromString('{"ok":true}', 200, headers: {
      Headers.contentTypeHeader: ['application/json'],
    });
  }

  @override
  void close({bool force = false}) {}
}

/// Repository yang refresh-nya selalu gagal dan mencatat jumlah panggilan.
class _DeadAuth implements AuthRepository {
  int refreshCalls = 0;

  @override
  Future<({String? access, Failure? failure})> refresh(
      String refreshToken) async {
    refreshCalls++;
    return (access: null, failure: const AuthFailure('refresh mati'));
  }

  @override
  Future<({AuthSession? session, Failure? failure})> login(
      {required String email, required String password}) {
    throw UnimplementedError();
  }

  @override
  Future<bool> hasSession() async => false;

  @override
  Future<void> logout() async {}
}

void main() {
  test('routeFromMessage menangani route kosong dan tanpa slash', () {
    expect(routeFromMessage({}), '/');
    expect(routeFromMessage({'route': 'pengumuman/3'}), '/pengumuman/3');
    expect(routeFromMessage({'route': '/pengumuman/3'}), '/pengumuman/3');
  });

  test('data payload membawa id pengumuman', () {
    const data = {'route': '/pengumuman/3', 'id': '3'};
    expect(data['id'], '3');
    expect(routeFromMessage(data), AppRoutes.announcementPath('3'));
  });

  test('provider auth: login menyimpan token, logout membersihkan', () async {
    final store = FakeTokenStore();
    final container = ProviderContainer(
      overrides: [tokenStoreProvider.overrideWithValue(store)],
    );
    addTearDown(container.dispose);

    expect(await container.read(authStateProvider.future), isFalse);

    await container
        .read(authStateProvider.notifier)
        .login('a@b.com', '123456');
    expect(container.read(authStateProvider).value, isTrue);
    expect(store.access, isNotNull);

    await container.read(authStateProvider.notifier).logout();
    expect(await container.read(authStateProvider.future), isFalse);
    expect(store.access, isNull);
  });

  test('login tidak valid -> error dan token tidak tersimpan', () async {
    final store = FakeTokenStore();
    final container = ProviderContainer(
      overrides: [tokenStoreProvider.overrideWithValue(store)],
    );
    addTearDown(container.dispose);

    await container.read(authStateProvider.future);
    await container.read(authStateProvider.notifier).login('salah', '1');
    expect(container.read(authStateProvider).hasError, isTrue);
    expect(store.access, isNull);
  });

  test('401 -> refresh sekali -> request diulang dan sukses', () async {
    final store = FakeTokenStore()
      ..access = 'old'
      ..refresh = 'r1';
    final adapter = _Adapter();
    final auth = AuthRepositoryImpl(store);
    final dio = buildApiClient(store, auth);
    dio.httpClientAdapter = adapter;

    final res = await dio.get('/profil');
    expect(res.statusCode, 200);
    expect(store.access, startsWith('mock-access-renewed-'));
    expect(adapter.calls, 2); // request awal (401) + ulang (200)
  });

  test('refresh gagal -> sesi dibersihkan (paksa login ulang)', () async {
    final store = FakeTokenStore()
      ..access = 'old'
      ..refresh = 'r1';
    final dio = buildApiClient(store, _DeadAuth());
    dio.httpClientAdapter = _Adapter();

    await expectLater(dio.get('/profil'), throwsA(isA<DioException>()));
    expect(store.access, isNull);
    expect(store.refresh, isNull);
  });

  test('friendlyError memetakan 401 dan offline ke pesan ramah', () {
    final req = RequestOptions(path: '/x');
    final err401 = DioException(
      requestOptions: req,
      type: DioExceptionType.badResponse,
      response: Response(requestOptions: req, statusCode: 401),
    );
    expect(friendlyError(err401), 'Sesi berakhir. Silakan login ulang.');

    final offline = DioException(
      requestOptions: req,
      type: DioExceptionType.connectionError,
    );
    expect(friendlyError(offline), 'Tidak ada koneksi internet.');

    final timeout = DioException(
      requestOptions: req,
      type: DioExceptionType.receiveTimeout,
    );
    expect(friendlyError(timeout), 'Koneksi timeout. Coba lagi beberapa saat.');
  });

  test('logout menghapus access dan refresh token', () async {
    final store = FakeTokenStore()
      ..access = 'acc-1'
      ..refresh = 'ref-1';
    final container = ProviderContainer(
      overrides: [tokenStoreProvider.overrideWithValue(store)],
    );
    addTearDown(container.dispose);

    expect(await container.read(authStateProvider.future), isTrue);

    await container.read(authStateProvider.notifier).logout();
    expect(await container.read(authStateProvider.future), isFalse);
    expect(await store.readAccess(), isNull);
    expect(await store.readRefresh(), isNull);
  });

  test('403 tidak memicu refresh token dan friendlyError memetakan 403',
      () async {
    final store = FakeTokenStore()
      ..access = 'forbidden'
      ..refresh = 'r1';
    final auth = _DeadAuth();
    final adapter = _Adapter();
    final dio = buildApiClient(store, auth)..httpClientAdapter = adapter;

    await expectLater(
      dio.get('/admin'),
      throwsA(isA<DioException>()
          .having((e) => e.response?.statusCode, 'statusCode', 403)),
    );
    expect(auth.refreshCalls, 0);
    expect(adapter.calls, 1);

    final req = RequestOptions(path: '/admin');
    final err403 = DioException(
      requestOptions: req,
      type: DioExceptionType.badResponse,
      response: Response(requestOptions: req, statusCode: 403),
    );
    expect(friendlyError(err403), 'Kamu tidak punya akses ke data ini.');
  });

  test('401 saat refresh token kosong tidak memanggil refresh', () async {
    final store = FakeTokenStore()..access = 'old';
    final auth = _DeadAuth();
    final adapter = _Adapter();
    final dio = buildApiClient(store, auth)..httpClientAdapter = adapter;

    await expectLater(
      dio.get('/profil'),
      throwsA(isA<DioException>()
          .having((e) => e.response?.statusCode, 'statusCode', 401)),
    );
    expect(auth.refreshCalls, 0);
    expect(adapter.calls, 1);
  });

  test('routeFromMessage menolak rute di luar allowlist', () {
    expect(routeFromMessage({'route': '/debug'}), '/');
    expect(routeFromMessage({'route': 'https://evil.test'}), '/');
    expect(routeFromMessage({'route': '//evil.test'}), '/');
    expect(routeFromMessage({'route': '/pengumuman/1/../login'}), '/');
  });
}