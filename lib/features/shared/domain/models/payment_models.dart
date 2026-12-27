import '../../../../core/utils/json_parse.dart';

enum PaymentStatus { paid, due, overdue }

class PaymentRecord {
  const PaymentRecord({
    required this.id,
    required this.title,
    required this.semester,
    required this.amountBdt,
    required this.dueDateLabel,
    required this.status,
    this.receiptNo,
    this.paidDateLabel,
    this.semesterSortKey = 0,
  });

  final String id;
  final String title;
  final String semester;
  final double amountBdt;
  final String dueDateLabel;
  final PaymentStatus status;
  final String? receiptNo;
  final String? paidDateLabel;

  /// Higher values sort newer semesters first (e.g. Spring 2026 = 20261, Fall 2025 = 20252).
  final int semesterSortKey;

  DateTime? get dueDate => tryParseDate(dueDateLabel);

  int? daysUntilDue(DateTime now) {
    final due = dueDate;
    if (due == null) return null;
    final today = DateTime(now.year, now.month, now.day);
    final target = DateTime(due.year, due.month, due.day);
    return target.difference(today).inDays;
  }

  bool isUrgentAt(DateTime now) {
    if (status == PaymentStatus.overdue) return true;
    if (status != PaymentStatus.due) return false;
    final days = daysUntilDue(now);
    return days != null && days <= 7;
  }

  /// Resolves a readable AUST semester label from explicit JSON fields, numeric
  /// AUST `semesterId`, or the transaction date when AUST omits `semesterName`.
  static (String, int) resolveSemester(
    Map<String, dynamic> json,
    String dateHint,
  ) {
    final explicit = JsonParse.asString(
      json['semesterName'] ?? json['semester'],
    );
    if (explicit.isNotEmpty &&
        !explicit.toLowerCase().contains('tuition') &&
        !explicit.toLowerCase().contains('fee')) {
      return (explicit, _sortKeyFromLabel(explicit));
    }

    // Check AUST numeric semesterId (e.g., 11012026 -> Spring 2026, 11022025 -> Fall 2025,
    // or 202601 -> Spring 2026).
    final semId = JsonParse.asString(json['semesterId']);
    if (semId.length >= 6) {
      final tail4 = int.tryParse(semId.substring(semId.length - 4));
      if (tail4 != null && tail4 >= 2015 && tail4 <= 2040) {
        final codeDigit = semId.length >= 5 ? semId[semId.length - 5] : '1';
        final term = codeDigit == '2' ? 'Fall' : 'Spring';
        final label = '$term, $tail4';
        return (label, tail4 * 10 + (term == 'Fall' ? 2 : 1));
      }
      final head4 = int.tryParse(semId.substring(0, 4));
      if (head4 != null && head4 >= 2015 && head4 <= 2040) {
        final suffix = semId.substring(4);
        final term = suffix.endsWith('2') ? 'Fall' : 'Spring';
        final label = '$term, $head4';
        return (label, head4 * 10 + (term == 'Fall' ? 2 : 1));
      }
    }

    // Infer semester from transaction date (Dec..May -> Spring, Jun..Nov -> Fall).
    final parsed = tryParseDate(dateHint);
    if (parsed != null) {
      final isSpring = parsed.month == 12 || parsed.month <= 5;
      final semYear = parsed.month == 12 ? parsed.year + 1 : parsed.year;
      final term = isSpring ? 'Spring' : 'Fall';
      final label = '$term, $semYear';
      return (label, semYear * 10 + (isSpring ? 1 : 2));
    }

    final fallback = JsonParse.asString(
      json['feeGroup'],
      fallback: 'Other Transactions',
    );
    return (fallback, 0);
  }

  static int _sortKeyFromLabel(String label) {
    final yearMatch = RegExp(r'(20\d{2})').firstMatch(label);
    if (yearMatch == null) return 0;
    final year = int.tryParse(yearMatch.group(1)!) ?? 0;
    final lower = label.toLowerCase();
    final termWeight = lower.contains('fall') ? 2 : 1;
    return year * 10 + termWeight;
  }

  static DateTime? tryParseDate(String raw) {
    final cleaned = raw
        .trim()
        .replaceFirst(RegExp(r'^due\s+', caseSensitive: false), '')
        .trim();
    if (cleaned.isEmpty) return null;
    DateTime? valid(int y, int m, int d) {
      final date = DateTime(y, m, d);
      return date.month == m && date.day == d ? date : null;
    }

    final iso = RegExp(r'^(\d{4})-(\d\d)-(\d\d)(?:[T ].*)?$')
        .firstMatch(cleaned);
    if (iso != null && DateTime.tryParse(cleaned) != null) {
      return valid(int.parse(iso[1]!), int.parse(iso[2]!), int.parse(iso[3]!));
    }

    // Match formats like "18 Dec 2026", "05 Nov 2025", "18-12-2026", "18/12/2026"
    final months = <String, int>{
      'jan': 1,
      'feb': 2,
      'mar': 3,
      'apr': 4,
      'may': 5,
      'jun': 6,
      'jul': 7,
      'aug': 8,
      'sep': 9,
      'oct': 10,
      'nov': 11,
      'dec': 12,
    };
    final textMatch = RegExp(
      r'^(\d{1,2})[\s/-]+([A-Za-z]{3,9})[\s,/-]+(20\d{2})$',
    ).firstMatch(cleaned);
    if (textMatch != null) {
      final d = int.tryParse(textMatch.group(1)!);
      final m = months[textMatch.group(2)!.substring(0, 3).toLowerCase()];
      final y = int.tryParse(textMatch.group(3)!);
      if (d != null && m != null && y != null) {
        return valid(y, m, d);
      }
    }

    final numMatch = RegExp(r'^(\d{1,2})[\s/-]+(\d{1,2})[\s/-]+(20\d{2})$')
        .firstMatch(cleaned);
    if (numMatch != null) {
      final d = int.tryParse(numMatch.group(1)!);
      final m = int.tryParse(numMatch.group(2)!);
      final y = int.tryParse(numMatch.group(3)!);
      if (d != null && m != null && y != null && m >= 1 && m <= 12) {
        return valid(y, m, d);
      }
    }
    return null;
  }

  factory PaymentRecord.fromJson(
    Map<String, dynamic> json, {
    PaymentStatus? defaultStatus,
  }) {
    final rawStatus = JsonParse.asString(
      json['status'] ?? json['transactionStatus'],
    ).toLowerCase();
    final verifiedOn = JsonParse.asString(json['verifiedOn']);

    final PaymentStatus status;
    if (verifiedOn.isNotEmpty ||
        RegExp(r'^(paid|fully paid)$').hasMatch(rawStatus.trim()) ||
        rawStatus.trim() == 'verified' ||
        const {'completed', 'complete'}.contains(rawStatus.trim())) {
      status = PaymentStatus.paid;
    } else if (rawStatus.contains('overdue') || rawStatus.contains('expired')) {
      status = PaymentStatus.overdue;
    } else if (rawStatus.contains('unpaid') ||
        rawStatus.contains('due') ||
        rawStatus.contains('pending')) {
      status = PaymentStatus.due;
    } else {
      status = defaultStatus ?? PaymentStatus.due;
    }

    final payBefore = JsonParse.asString(
      json['payBefore'] ?? json['dueDateLabel'] ?? json['dueDate'],
      fallback: 'See portal',
    );

    final receipt = JsonParse.asString(
      json['receiptNo'] ?? json['transactionId'],
    );
    final paidDate = JsonParse.asString(
      json['paidDateLabel'] ?? json['verifiedOn'] ?? json['appliedOn'],
    );

    final (semesterLabel, sortKey) = resolveSemester(
      json,
      paidDate.isNotEmpty ? paidDate : payBefore,
    );
    final explicitSortKey = JsonParse.asInt(json['semesterSortKey']);

    return PaymentRecord(
      id: JsonParse.asString(
        json['id'] ?? json['transactionId'],
        fallback: 'PAY',
      ),
      title: JsonParse.asString(
        json['title'] ?? json['feeCategoryName'] ?? json['feeGroup'],
        fallback: 'University Fee',
      ),
      semester: semesterLabel,
      semesterSortKey: explicitSortKey > 0 ? explicitSortKey : sortKey,
      amountBdt: JsonParse.asDouble(json['amountBdt'] ?? json['amount']),
      dueDateLabel: status == PaymentStatus.due &&
              !payBefore.toLowerCase().startsWith('due')
          ? 'Due $payBefore'
          : payBefore,
      status: status,
      receiptNo: receipt.isNotEmpty ? receipt : null,
      paidDateLabel: paidDate.isNotEmpty ? paidDate : null,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'title': title,
        'semester': semester,
        'semesterSortKey': semesterSortKey,
        'amountBdt': amountBdt,
        'dueDateLabel': dueDateLabel,
        'status': status.name,
        'receiptNo': receiptNo,
        'paidDateLabel': paidDateLabel,
      };
}

class SemesterPaymentGroup {
  const SemesterPaymentGroup({
    required this.semester,
    required this.sortKey,
    required this.records,
  });

  final String semester;
  final int sortKey;
  final List<PaymentRecord> records;

  double get totalAmountBdt =>
      records.fold<double>(0.0, (sum, r) => sum + r.amountBdt);

  double get dueAmountBdt => records
      .where(
        (r) => r.status == PaymentStatus.due || r.status == PaymentStatus.overdue,
      )
      .fold<double>(0.0, (sum, r) => sum + r.amountBdt);
}

class PaymentSummary {
  const PaymentSummary({
    required this.totalDueBdt,
    required this.totalPaidThisYearBdt,
    required this.nextDeadlineLabel,
    required this.records,
  });

  final double totalDueBdt;
  final double totalPaidThisYearBdt;
  final String? nextDeadlineLabel;
  final List<PaymentRecord> records;

  bool get hasDues => totalDueBdt > 0;

  PaymentRecord? nextDueRecord(DateTime now) {
    final open = records
        .where(
          (r) =>
              r.status == PaymentStatus.due ||
              r.status == PaymentStatus.overdue,
        )
        .toList();
    if (open.isEmpty) return null;
    open.sort((a, b) {
      final aOverdue = a.status == PaymentStatus.overdue ? 0 : 1;
      final bOverdue = b.status == PaymentStatus.overdue ? 0 : 1;
      if (aOverdue != bOverdue) return aOverdue.compareTo(bOverdue);
      final aDate = a.dueDate;
      final bDate = b.dueDate;
      if (aDate != null && bDate != null) return aDate.compareTo(bDate);
      if (aDate != null) return -1;
      if (bDate != null) return 1;
      return 0;
    });
    return open.first;
  }

  bool isNextPaymentUrgentAt(DateTime now) {
    if (!hasDues) return false;
    final rec = nextDueRecord(now);
    if (rec != null) return rec.isUrgentAt(now);
    final parsed = PaymentRecord.tryParseDate(nextDeadlineLabel ?? '');
    if (parsed == null) return false;
    final today = DateTime(now.year, now.month, now.day);
    final target = DateTime(parsed.year, parsed.month, parsed.day);
    return target.difference(today).inDays <= 7;
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'totalDueBdt': totalDueBdt,
        'totalPaidThisYearBdt': totalPaidThisYearBdt,
        'nextDeadlineLabel': nextDeadlineLabel,
        'records': records.map((r) => r.toJson()).toList(growable: false),
      };

  factory PaymentSummary.fromJson(Map<String, dynamic> json) {
    final nextDeadline = JsonParse.asString(json['nextDeadlineLabel']);
    return PaymentSummary(
      totalDueBdt: JsonParse.asDouble(json['totalDueBdt']),
      totalPaidThisYearBdt: JsonParse.asDouble(json['totalPaidThisYearBdt']),
      nextDeadlineLabel: nextDeadline.isNotEmpty ? nextDeadline : null,
      records: JsonParse.asMapList(json['records'])
          .map(PaymentRecord.fromJson)
          .toList(growable: false),
    );
  }

  static List<SemesterPaymentGroup> groupBySemester(
    List<PaymentRecord> records,
  ) {
    final map = <String, List<PaymentRecord>>{};
    final sortKeys = <String, int>{};
    for (final r in records) {
      final key = r.semester.trim().isEmpty ? 'Other Transactions' : r.semester;
      map.putIfAbsent(key, () => <PaymentRecord>[]).add(r);
      final existingKey = sortKeys[key] ?? 0;
      if (r.semesterSortKey > existingKey) {
        sortKeys[key] = r.semesterSortKey;
      }
    }
    final groups = map.entries
        .map(
          (e) => SemesterPaymentGroup(
            semester: e.key,
            sortKey: sortKeys[e.key] ?? 0,
            records: e.value,
          ),
        )
        .toList(growable: false)
      ..sort((a, b) {
        final cmp = b.sortKey.compareTo(a.sortKey);
        if (cmp != 0) return cmp;
        return b.semester.compareTo(a.semester);
      });
    return groups;
  }
}
