import 'package:dio/dio.dart';

import 'aust_notice_service.dart';

typedef CgpaPinRequest = Future<({int status, Map<String, dynamic> data})>
    Function(
  String studentId,
  String operation,
  Map<String, String> fields,
);

class CgpaPinApi {
  CgpaPinApi(this._readToken);

  final String? Function() _readToken;
  final Dio _client = Dio(
    BaseOptions(
      connectTimeout: const Duration(seconds: 4),
      sendTimeout: const Duration(seconds: 4),
      receiveTimeout: const Duration(seconds: 18),
      followRedirects: false,
      validateStatus: (status) => status != null,
    ),
  );

  Future<({int status, Map<String, dynamic> data})> request(
    String studentId,
    String operation,
    Map<String, String> fields,
  ) async {
    final token = _readToken();
    final base = Uri.tryParse(AustNoticeService.defaultWorkerBaseUrl);
    if (token == null || token.isEmpty || base?.scheme != 'https') {
      return (status: 503, data: const <String, dynamic>{});
    }
    final response = await _client.post<dynamic>(
      base!.resolve('/cgpa-pin').toString(),
      data: {
        ...fields,
        'studentId': studentId.toLowerCase(),
        'operation': operation,
      },
      options: Options(headers: {'X-IUMS-Token': token}),
    );
    if (_readToken() != token) {
      return (status: 503, data: const <String, dynamic>{});
    }
    final data = response.data;
    return (
      status: response.statusCode ?? 503,
      data: data is Map<String, dynamic> ? data : const <String, dynamic>{},
    );
  }
}
