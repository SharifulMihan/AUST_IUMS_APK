/// Structured application failure hierarchy for predictable error UI.
sealed class AppFailure implements Exception {
  const AppFailure(this.message, {this.canOpenPortal = true});

  final String message;
  final bool canOpenPortal;

  @override
  String toString() => message;
}

class NetworkFailure extends AppFailure {
  const NetworkFailure([
    super.message =
        'Unable to reach iums.aust.edu. Check your internet connection and retry.',
  ]);
}

class SessionExpiredFailure extends AppFailure {
  const SessionExpiredFailure([
    super.message = 'Your IUMS session expired. Please sign in again.',
  ]);
}

class ServerFailure extends AppFailure {
  const ServerFailure(super.message, {this.statusCode});

  final int? statusCode;
}

class ParseFailure extends AppFailure {
  const ParseFailure([
    super.message =
        'The IUMS response format changed unexpectedly. You can open the live website instead.',
  ]);
}

class EndpointNotConfiguredFailure extends AppFailure {
  const EndpointNotConfiguredFailure([
    super.message =
        'Live JSON sync endpoints are not mapped yet. Use the Official IUMS Portal or Demo Preview for now.',
  ]);
}
