import 'package:dio/dio.dart';

import '../../features/auth/domain/repositories/auth_repository.dart';
import 'token_store.dart';

/// Konfigurasi URL API via --dart-define=API_BASE_URL=... (bukan untuk rahasia).
const _apiBaseUrl = String.fromEnvironment(
  'API_BASE_URL',
  defaultValue: 'https://example-campus-api.test',
);

/// Dio client dengan interceptor token otomatis dan refresh 401.
/// Menerima abstraksi AuthRepository (domain), bukan implementasi konkret.
Dio buildApiClient(TokenStore store, AuthRepository auth) {
  final uri = Uri.tryParse(_apiBaseUrl);
  if (uri == null || uri.scheme != 'https') {
    throw StateError('API_BASE_URL harus menggunakan skema HTTPS');
  }
  final dio = Dio(BaseOptions(baseUrl: _apiBaseUrl));
  dio.interceptors.add(InterceptorsWrapper(
    onRequest: (options, handler) async {
      final access = await store.readAccess();
      if (access != null) {
        options.headers['Authorization'] = 'Bearer $access';
      }
      handler.next(options);
    },
    onError: (e, handler) async {
      if (e.response?.statusCode == 401) {
        final refresh = await store.readRefresh();
        if (refresh == null) return handler.next(e);
        try {
          final r = await auth.refresh(refresh);
          if (r.failure != null || r.access == null) {
            await store.clear();
            return handler.next(e);
          }
          await store.save(access: r.access!, refresh: refresh);
          final retry = await dio.fetch(
            e.requestOptions
              ..headers['Authorization'] = 'Bearer ${r.access}',
          );
          return handler.resolve(retry);
        } catch (_) {
          await store.clear(); // refresh ikut mati → paksa login ulang
        }
      }
      handler.next(e);
    },
  ));
  return dio;
}