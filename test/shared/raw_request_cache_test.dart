import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:trego/shared/enhanced_api_client.dart';

class _Handler extends ResponseInterceptorHandler {}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('billing replies sent through send() are never cached', () async {
    SharedPreferences.setMockInitialValues({});
    final raw = RequestOptions(
        path: '/clubs/mine', method: 'GET', extra: {'trego.raw': true});
    CacheInterceptor().onResponse(
        Response(requestOptions: raw, statusCode: 200, data: {'joinCode': 'X'}),
        _Handler());
    final normal = RequestOptions(path: '/recipes', method: 'GET');
    CacheInterceptor().onResponse(
        Response(requestOptions: normal, statusCode: 200, data: {'a': 1}),
        _Handler());
    await Future<void>.delayed(const Duration(milliseconds: 50));
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('cache_/clubs/mine'), isNull);
    expect(prefs.getString('cache_/recipes'), isNotNull);
  });
}
