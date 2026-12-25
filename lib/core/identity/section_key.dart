import 'app_identity.dart';

/// Builds canonical, lowercase, Firestore-rules and FCM-topic safe section keys
/// such as `spring2026_cse_3-2_a`.
///
/// Format guarantee: matches `^[a-z0-9_-]{5,40}$`.
abstract final class SectionKey {
  static final RegExp validPattern = RegExp(r'^[a-z0-9_-]{5,40}$');

  static bool isValid(String value) => validPattern.hasMatch(value);

  static String _resolveSection(AppIdentity identity) {
    final fromTheory = normalizeSection(identity.theorySection);
    if (fromTheory != 'all') return fromTheory;
    return normalizeSection(identity.section);
  }

  /// Builds a canonical section key for [identity] and optional [termId]
  /// override (e.g. from the remote data manifest's `currentTermId`).
  static String from(AppIdentity identity, [String? termId]) {
    final resolvedTerm = normalizeTermId(
      (termId != null && termId.trim().isNotEmpty) ? termId : identity.termId,
    );
    final dept = resolveDepartmentCode(
      departmentCode: identity.departmentCode,
      department: identity.department,
    );
    final yearSem = normalizeYearSemester(
      year: identity.year,
      semester: identity.academicSemester,
      rawYearSemester: identity.yearSemester,
    );
    final sec = _resolveSection(identity);

    final raw = '${resolvedTerm}_${dept}_${yearSem}_$sec'
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9_-]'), '')
        .replaceAll(RegExp(r'_+'), '_')
        .replaceAll(RegExp(r'^_+|_+$'), '');

    if (raw.length > 40) {
      return raw.substring(0, 40);
    }
    return raw;
  }

  /// Human-readable section chip label, e.g. `CSE · 3-2 · A`.
  static String displayLabel(AppIdentity identity) {
    final dept = resolveDepartmentCode(
      departmentCode: identity.departmentCode,
      department: identity.department,
    ).toUpperCase();
    final yearSem = normalizeYearSemester(
      year: identity.year,
      semester: identity.academicSemester,
      rawYearSemester: identity.yearSemester,
    );
    final sec = _resolveSection(identity).toUpperCase();
    return '$dept · $yearSem · $sec';
  }

  /// Normalizes term names like `"Spring, 2026"` or `"Fall 2025"` → `"spring2026"`.
  static String normalizeTermId(String raw) {
    final lower = raw.trim().toLowerCase();
    if (lower.isEmpty || lower == 'aust' || lower == 'n/a') {
      return 'current';
    }

    final seasonMatch = RegExp(r'(spring|fall|summer)').firstMatch(lower);
    final yearMatch = RegExp(r'(20\d{2})').firstMatch(lower);
    if (seasonMatch != null && yearMatch != null) {
      return '${seasonMatch.group(1)}${yearMatch.group(1)}';
    }

    final cleaned = lower.replaceAll(RegExp(r'[^a-z0-9]'), '');
    if (cleaned.isEmpty) return 'current';
    return cleaned.length > 14 ? cleaned.substring(0, 14) : cleaned;
  }

  static bool _isGenericOrPlaceholderDept(String raw) {
    final upper = raw.trim().toUpperCase();
    if (upper.isEmpty || upper == 'N/A' || upper == 'AUST') {
      return true;
    }
    final cleaned = upper.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');
    return cleaned.isEmpty ||
        cleaned == 'bscengin' ||
        cleaned == 'bscengineering' ||
        cleaned == 'bscinengineering' ||
        cleaned == 'engineering' ||
        cleaned == 'aust' ||
        cleaned == 'na';
  }

  static bool _isCombinedMpe(String raw) {
    final upper = raw.trim().toUpperCase();
    if (upper.isEmpty) return false;
    final hasIndustrial = upper.contains('INDUSTRIAL') ||
        upper.contains('PRODUCTION') ||
        RegExp(r'\bI\.?P\.?E\.?\b').hasMatch(upper);
    final hasMechanical = upper.contains('MECHANICAL') ||
        RegExp(r'\bM\.?E\.?\b').hasMatch(upper);
    return (hasIndustrial && hasMechanical) || RegExp(r'\bMPE\b').hasMatch(upper);
  }

  /// Detects a canonical lowercase department code for any of AUST's 8
  /// undergraduate departments (`cse`, `eee`, `ce`, `me`, `ipe`, `te`, `arch`,
  /// `bba`), returning `null` for generic, empty, or ambiguous combined text
  /// (such as `'B.Sc. Engineering'` or `'Mechanical & Production Engineering'`).
  static String? tryDetectDepartmentCode(String raw) {
    final upper = raw.trim().toUpperCase();
    if (_isGenericOrPlaceholderDept(upper)) return null;

    if (upper.contains('COMPUTER SCIENCE') ||
        RegExp(r'\bC\.?S\.?E\.?\b').hasMatch(upper)) {
      return 'cse';
    }
    if (upper.contains('ELECTRICAL') ||
        RegExp(r'\bE\.?E\.?E\.?\b').hasMatch(upper)) {
      return 'eee';
    }
    if (upper.contains('CIVIL') || RegExp(r'\bC\.?E\.?\b').hasMatch(upper)) {
      return 'ce';
    }
    final hasIndustrial = upper.contains('INDUSTRIAL') ||
        upper.contains('PRODUCTION') ||
        RegExp(r'\bI\.?P\.?E\.?\b').hasMatch(upper);
    final hasMechanical = upper.contains('MECHANICAL') ||
        RegExp(r'\bM\.?E\.?\b').hasMatch(upper);
    if (hasIndustrial && !hasMechanical) {
      return 'ipe';
    }
    if (hasMechanical && !hasIndustrial) {
      return 'me';
    }
    if (hasIndustrial && hasMechanical) {
      return null;
    }
    if (upper.contains('TEXTILE') ||
        RegExp(r'\bT\.?E\.?\b').hasMatch(upper) ||
        RegExp(r'\bTXE\b').hasMatch(upper)) {
      return 'te';
    }
    if (upper.contains('ARCHITECT') ||
        RegExp(r'\bARCH\b').hasMatch(upper) ||
        RegExp(r'\bB\.?\s*ARCH\b').hasMatch(upper)) {
      return 'arch';
    }
    if (upper.contains('BUSINESS') ||
        RegExp(r'\bB\.?B\.?A\.?\b').hasMatch(upper) ||
        RegExp(r'\bS\.?O\.?B\.?\b').hasMatch(upper)) {
      return 'bba';
    }
    return null;
  }

  /// Resolves the canonical lowercase department code across [departmentCode],
  /// [program], and [department], preferring specific matches over generic
  /// placeholders (self-healing legacy values like `'BSCENGIN'`).
  static String resolveDepartmentCode({
    String departmentCode = '',
    String program = '',
    String department = '',
  }) {
    return tryDetectDepartmentCode(departmentCode) ??
        tryDetectDepartmentCode(program) ??
        tryDetectDepartmentCode(department) ??
        (_isCombinedMpe(departmentCode) ||
                _isCombinedMpe(program) ||
                _isCombinedMpe(department)
            ? 'mpe'
            : (!_isGenericOrPlaceholderDept(department)
                ? normalizeDepartmentCode(department)
                : (!_isGenericOrPlaceholderDept(departmentCode)
                    ? normalizeDepartmentCode(departmentCode)
                    : (!_isGenericOrPlaceholderDept(program)
                        ? normalizeDepartmentCode(program)
                        : 'aust'))));
  }

  /// Normalizes department names or codes (e.g. `"Computer Science & Engineering"`,
  /// `"CSE"`) → `"cse"`.
  static String normalizeDepartmentCode(String raw) {
    final upper = raw.trim().toUpperCase();
    if (upper.isEmpty || upper == 'N/A' || upper == 'AUST') {
      return 'aust';
    }

    final detected = tryDetectDepartmentCode(upper);
    if (detected != null) return detected;

    if (_isCombinedMpe(upper)) {
      return 'mpe';
    }

    final cleaned = upper.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');
    if (cleaned.isEmpty) return 'aust';
    return cleaned.length > 8 ? cleaned.substring(0, 8) : cleaned;
  }

  /// Normalizes year/semester into `"<year>-<semester>"` (e.g. `"3-2"`).
  static String normalizeYearSemester({
    int year = 0,
    int semester = 0,
    String rawYearSemester = '',
  }) {
    if (year >= 1 && year <= 5 && semester >= 1 && semester <= 3) {
      return '$year-$semester';
    }

    final text = rawYearSemester.trim().toLowerCase();
    if (text.isNotEmpty) {
      // Matches "3rd year · 2nd semester", "year 3 semester 2", etc.
      final explicit = RegExp(
        r'(\d)\s*(?:st|nd|rd|th)?\s*year\D+(\d)\s*(?:st|nd|rd|th)?\s*sem',
      ).firstMatch(text);
      if (explicit != null) {
        return '${explicit.group(1)}-${explicit.group(2)}';
      }

      // Matches "3-2", "3.2", "3/2"
      final pair = RegExp(r'\b([1-5])\s*[-./]\s*([1-3])\b').firstMatch(text);
      if (pair != null) {
        return '${pair.group(1)}-${pair.group(2)}';
      }

      // Matches "year 3 ... sem 2"
      final yearFirst = RegExp(
        r'year\s*[:#-]?\s*([1-5])\D+sem(?:ester)?\s*[:#-]?\s*([1-3])',
      ).firstMatch(text);
      if (yearFirst != null) {
        return '${yearFirst.group(1)}-${yearFirst.group(2)}';
      }
    }

    return 'all';
  }

  /// Normalizes section strings like `"A (Lab A1)"`, `"Section B"`, `"B2"` → `"a"`, `"b"`.
  static String normalizeSection(String raw) {
    final trimmed = raw.trim();
    final lower = trimmed.toLowerCase();
    if (lower.isEmpty ||
        lower == '—' ||
        lower == '-' ||
        lower == 'n/a' ||
        lower == 'na' ||
        lower == 'null' ||
        lower == 'none' ||
        lower == 'tba') {
      return 'all';
    }

    // Strip leading "Section" or "Sec" prefix.
    final stripped = trimmed
        .replaceFirst(RegExp(r'^(?:section|sec\.?)\s*[-:]?\s*', caseSensitive: false), '')
        .trim();

    // Leading theory section letter: "A", "A (Lab A1)", "B1", "C - Morning"
    final letterMatch = RegExp(r'^([A-Za-z])(?:\b|\d|\s|\(|-)').firstMatch(stripped);
    if (letterMatch != null) {
      return letterMatch.group(1)!.toLowerCase();
    }

    final cleaned = stripped.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');
    if (cleaned.isEmpty) return 'all';
    return cleaned.length > 6 ? cleaned.substring(0, 6) : cleaned;
  }
}
