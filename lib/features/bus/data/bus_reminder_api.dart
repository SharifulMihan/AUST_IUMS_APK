import 'package:dio/dio.dart';

import '../../../core/network/aust_notice_service.dart';

typedef BusReminderEntries = Map<String, Object?>;
typedef BusReminderExchange = Future<BusReminderEntries> Function(
  BusReminderEntries legacy,
  BusReminderEntries changes,
);

class BusReminderApi {
  BusReminderApi()
    : _client = Dio(
        BaseOptions(
          connectTimeout: const Duration(seconds: 5),
          sendTimeout: const Duration(seconds: 5),
          receiveTimeout: const Duration(seconds: 18),
          followRedirects: false,
        ),
      );

  final Dio _client;

  Future<BusReminderEntries> exchange(
    String account,
    String token,
    BusReminderEntries legacy,
    BusReminderEntries changes,
  ) async {
    final base = Uri.parse(AustNoticeService.defaultWorkerBaseUrl);
    if (base.scheme != 'https') throw StateError('HTTPS required');
    final response = await _client.post<Map<String, dynamic>>(
      base.resolve('/bus-reminders').toString(),
      data: {'studentId': account, 'legacy': legacy, 'changes': changes},
      options: Options(headers: {'X-IUMS-Token': token}),
    );
    final reminders = response.data?['reminders'];
    if (reminders is! Map<String, dynamic>) {
      throw const FormatException('Invalid bus reminders response');
    }
    return reminders;
  }
}
