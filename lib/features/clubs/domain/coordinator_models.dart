import 'package:material_ui/material_ui.dart';

import 'club_models.dart';

@immutable
class CoordinatorPost {
  const CoordinatorPost({
    required this.post,
    required this.mine,
  });

  final ClubPost post;
  final bool mine;
}

@immutable
class CoordinatedClub {
  const CoordinatedClub({
    required this.club,
    required this.joinedAt,
    required this.posts,
  });

  final ClubInfo club;
  final DateTime joinedAt;
  final List<CoordinatorPost> posts;
}

@immutable
class PosterUploadResult {
  const PosterUploadResult({
    required this.posterId,
    required this.posterUrl,
  });

  final String posterId;
  final String posterUrl;
}

enum ClubCodeErrorKind { wrongCode, rateLimited, invalidFormat, network }

class ClubCodeException implements Exception {
  const ClubCodeException({
    required this.message,
    required this.kind,
    this.triesLeft,
    this.resetAt,
  });

  final String message;
  final ClubCodeErrorKind kind;
  final int? triesLeft;
  final DateTime? resetAt;

  @override
  String toString() => message;
}

class CoordinatorAccessRevokedException implements Exception {
  const CoordinatorAccessRevokedException({
    required this.clubId,
    this.message =
        'Your coordinator access for this club is no longer active. Enter the club code again if needed.',
  });

  final String clubId;
  final String message;

  @override
  String toString() => message;
}

class ClubApiException implements Exception {
  const ClubApiException({
    required this.message,
    this.statusCode = 0,
  });

  final String message;
  final int statusCode;

  @override
  String toString() => message;
}
