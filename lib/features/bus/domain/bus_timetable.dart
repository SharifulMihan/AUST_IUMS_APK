import 'dart:convert';

import 'package:intl/intl.dart';

enum BusDirection {
  fromCampus('From campus'),
  toCampus('To campus'),
  shuttles('Shuttles');

  const BusDirection(this.label);
  final String label;
}

const _dhakaOffset = Duration(hours: 6);
final _timeFormat = DateFormat('h:mm a', 'en_US');

/// A UTC value whose calendar fields represent Dhaka wall time.
DateTime dhakaClock(DateTime instant) => instant.toUtc().add(_dhakaOffset);

DateTime dhakaDay(DateTime instant) {
  final local = dhakaClock(instant);
  return DateTime.utc(local.year, local.month, local.day);
}

DateTime departureInstant(DateTime day, int minute) =>
    day.add(Duration(minutes: minute)).subtract(_dhakaOffset);

String busTime(int minute) => _timeFormat.format(
  DateTime.utc(2000).add(Duration(minutes: minute % 1440)),
);

class BusTrip {
  const BusTrip(this.departure, this.arrival, [this.id]);

  final String? id;

  final int departure;
  final int? arrival;
}

class BusService {
  const BusService({
    required this.id,
    required this.name,
    required this.bangla,
    required this.fromCampus,
    required this.shuttle,
    required this.stops,
    required this.trips,
    this.loopDestination,
  });

  factory BusService.fromJson(Map<String, dynamic> json) => BusService(
    id: json['id'] as int,
    loopDestination: json['destination'] as String?,
    name: json['name'] as String,
    bangla: json['bn'] as String,
    fromCampus: json['from'] as bool,
    shuttle: json['sh'] as bool,
    stops: List<String>.unmodifiable((json['stops'] as List).cast<String>()),
    trips: List<BusTrip>.unmodifiable(
      (json['times'] as List).asMap().entries.map(
        (e) => BusTrip(
          e.value[0] as int,
          e.value[1] as int?,
          (json['tripIds'] as List?)?[e.key] as String?,
        ),
      ),
    ),
  );

  // Stable IDs from the published timetable. Keep these when editing times.
  final int id;
  final String name;
  final String bangla;
  final bool fromCampus;
  final bool shuttle;
  final List<String> stops;
  final List<BusTrip> trips;

  String get origin => stops.first;
  final String? loopDestination;
  String get destination => loopDestination ?? stops.last;

  bool runsIn(BusDirection direction) => switch (direction) {
    BusDirection.fromCampus => fromCampus,
    BusDirection.toCampus => !fromCampus,
    BusDirection.shuttles => shuttle,
  };

  BusTrip? nextTrip(DateTime now) {
    final day = dhakaDay(now);
    for (final trip in trips) {
      if (departureInstant(day, trip.departure).isAfter(now)) return trip;
    }
    return null;
  }

  String countdown(BusTrip trip, DateTime now) {
    final seconds = departureInstant(
      dhakaDay(now),
      trip.departure,
    ).difference(now).inMilliseconds;
    if (seconds <= 0) return 'Done for today';
    final minutes = (seconds / 60000).ceil();
    if (minutes < 60) return 'In $minutes min';
    final remainder = minutes % 60;
    return 'In ${minutes ~/ 60}h${remainder == 0 ? '' : ' ${remainder}m'}';
  }
}

class BusStopMatch {
  const BusStopMatch(this.stop, this.services);
  final String stop;
  final List<BusService> services;
}

String normalizeBusStop(String input) {
  final key = input.toLowerCase().replaceAll(RegExp(r'[\s\-().]'), '');
  return key
      .replaceAll('mirpur01', 'mirpur1')
      .replaceAll('shewrapara', 'shewrapara')
      .replaceAll('kamolapur', 'kamalapur')
      .replaceAll('kamlapur', 'kamalapur')
      .replaceAll('moughbazar', 'moghbazar')
      .replaceAll('ecbchartar', 'ecb')
      .replaceAll('ecbchattar', 'ecb')
      .replaceAll('bishowroad', 'bishowrod')
      .replaceAll('mahammadpur', 'mohammadpur');
}

class BusTimetable {
  BusTimetable(List<BusService> services)
    : byId = Map.unmodifiable({for (final bus in services) bus.id: bus}),
      _services = List.unmodifiable(services) {
    for (final direction in BusDirection.values) {
      final index = <String, BusStopMatch>{};
      for (final service in _services.where((bus) => bus.runsIn(direction))) {
        // For inbound trips the selected stop is a pickup. Outbound trips
        // only advertise destinations that actually appear after Campus.
        final stops = service.fromCampus
            ? service.stops.skip(1)
            : service.stops.take(service.stops.length - 1);
        for (final stop in stops.where((stop) => stop != 'Campus')) {
          final key = normalizeBusStop(stop);
          final result = index.putIfAbsent(key, () => BusStopMatch(stop, []));
          if (!result.services.contains(service)) result.services.add(service);
        }
      }
      _stops[direction] = index;
    }
  }

  factory BusTimetable.decode(String data) {
    final services = (jsonDecode(data) as List)
        .map((item) => BusService.fromJson(item as Map<String, dynamic>))
        .toList();
    final ids = <int>{};
    if (services.isEmpty) throw const FormatException('No bus services');
    for (final bus in services) {
      if (bus.id < 0 ||
          bus.id >= 44000 ||
          !ids.add(bus.id) ||
          bus.name.trim().isEmpty ||
          bus.stops.isEmpty ||
          bus.stops.any((s) => s.trim().isEmpty) ||
          bus.trips.isEmpty) {
        throw const FormatException('Invalid bus service');
      }
      var last = -1;
      final trips = <String>{};
      for (final trip in bus.trips) {
        if (trip.departure <= last ||
            trip.departure >= 1440 ||
            (trip.id != null && (trip.id!.isEmpty || !trips.add(trip.id!))) ||
            (trip.arrival != null &&
                (trip.arrival! < trip.departure || trip.arrival! >= 1440))) {
          throw const FormatException('Invalid bus trip');
        }
        last = trip.departure;
      }
    }
    return BusTimetable(services);
  }

  final Map<int, BusService> byId;
  final List<BusService> _services;
  final _stops = <BusDirection, Map<String, BusStopMatch>>{};

  List<BusStopMatch> search(BusDirection direction, String query) {
    final key = normalizeBusStop(query.trim());
    final hits = _stops[direction]!.entries
        .where((entry) => entry.key.contains(key))
        .map((entry) => entry.value)
        .toList();
    return hits..sort((a, b) => a.stop.compareTo(b.stop));
  }

  BusStopMatch? stop(BusDirection direction, String name) =>
      _stops[direction]![normalizeBusStop(name)];

  List<BusService> departures(
    BusDirection direction,
    DateTime now, {
    BusStopMatch? stop,
  }) {
    final list = stop == null
        ? _services.where((bus) => bus.runsIn(direction)).toList()
        : [...stop.services];
    int rank(BusService service) =>
        service.nextTrip(now)?.departure ??
        1440 + service.trips.first.departure;
    return list..sort((a, b) {
      final result = rank(a).compareTo(rank(b));
      return result == 0 ? a.id.compareTo(b.id) : result;
    });
  }
}
