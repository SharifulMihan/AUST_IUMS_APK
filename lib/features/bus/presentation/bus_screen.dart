import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/schedule_sync.dart';
import '../../../design/components/amraust_components.dart';
import '../../../design/theme/app_semantic_colors.dart';
import '../../../design/theme/app_typography.dart';
import '../../../design/tokens/app_tokens.dart';
import '../data/bus_reminders.dart';
import '../domain/bus_timetable.dart';

part 'bus_route_widgets.dart';
part 'bus_alert_widgets.dart';

const _side = AmraustSpacing.pageSide;
const _pagePadding = EdgeInsets.symmetric(horizontal: _side);

Future<T?> _open<T>(BuildContext context, Widget screen) =>
    Navigator.of(context).push<T>(MaterialPageRoute(builder: (_) => screen));

class BusScreen extends ConsumerStatefulWidget {
  const BusScreen({super.key})
    : _initialDirection = BusDirection.fromCampus,
      _destination = null;

  const BusScreen._results(this._initialDirection, String destination)
    : _destination = destination;

  final BusDirection _initialDirection;
  final String? _destination;

  @override
  ConsumerState<BusScreen> createState() => _BusScreenState();
}

class _BusScreenState extends ConsumerState<BusScreen> {
  late BusDirection _direction = widget._initialDirection;

  @override
  Widget build(BuildContext context) {
    final destination = widget._destination;
    final timetable = ref.watch(busTimetableProvider);
    final reminders = ref.watch(busRemindersProvider).valueOrNull ?? [];
    return _BusPage(
      title: 'Bus kokhon?',
      action: timetable.valueOrNull == null
          ? null
          : AmraustButton(
              label: 'My alerts',
              iconName: 'bell',
              compact: true,
              variant: AmraustButtonVariant.secondary,
              onPressed: () =>
                  _open(context, _AlertsPage(timetable.valueOrNull!)),
            ),
      body: timetable.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, _) => Center(
          child: AmraustButton(
            label: 'Connect and download timetable',
            compact: true,
            onPressed: () => syncSchedules(context, ref),
          ),
        ),
        data: (table) => _BusClock(
          builder: (context, now) {
            final stop = destination == null
                ? null
                : table.stop(_direction, destination);
            final departures = destination != null && stop == null
                ? const <BusService>[]
                : table.departures(_direction, now, stop: stop);
            final pickup =
                stop?.services.every((bus) => !bus.fromCampus) ??
                (_direction == BusDirection.toCampus);
            return Column(
              children: [
                Padding(
                  padding: _pagePadding,
                  child: Column(
                    children: [
                      _DestinationField(
                        label:
                            destination ??
                            (_direction == BusDirection.toCampus
                                ? 'Kotha theke?'
                                : 'Kothay Jaben?'),
                        onTap: () {
                          if (destination != null) {
                            Navigator.of(context).pop();
                          } else {
                            _open<void>(
                              context,
                              _StopPicker(table, _direction),
                            );
                          }
                        },
                        onClear: destination == null
                            ? null
                            : () => Navigator.of(context).pop(true),
                      ),
                      if (destination == null) ...[
                        const SizedBox(height: 12),
                        _DirectionTabs(
                          _direction,
                          (value) => setState(() => _direction = value),
                        ),
                      ],
                      if (destination != null)
                        Padding(
                          padding: const EdgeInsets.only(top: 12),
                          child: Align(
                            alignment: Alignment.centerLeft,
                            child: _Heading(
                              '${departures.length} ${departures.length == 1 ? 'bus' : 'buses'} '
                              '${pickup ? 'from' : 'to'} $destination',
                            ),
                          ),
                        ),
                      const SizedBox(height: 12),
                    ],
                  ),
                ),
                Expanded(
                  child: RefreshIndicator(
                    onRefresh: () async {
                      await syncSchedules(context, ref);
                    },
                    child: ListView.builder(
                      physics: const AlwaysScrollableScrollPhysics(),
                      key: PageStorageKey(
                        'bus-${_direction.name}-${destination ?? ''}',
                      ),
                      padding: const EdgeInsets.fromLTRB(_side, 0, _side, 20),
                      itemCount: departures.length,
                      itemBuilder: (context, i) {
                        final bus = departures[i];
                        final upcoming = bus.nextTrip(now);
                        final trip = upcoming ?? bus.trips.first;
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: _BusCard(
                            bus: bus,
                            trip: trip,
                            now: now,
                            index: i,
                            upcoming: upcoming != null,
                            stop: stop?.stop,
                            saved:
                                _findReminder(reminders, bus, trip.departure) !=
                                null,
                            onTap: () => _open(
                              context,
                              _RoutePage(table, bus, stop?.stop),
                            ),
                            onBell: () => _editBusReminder(
                              context,
                              table,
                              bus,
                              trip.departure,
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _BusPage extends StatelessWidget {
  const _BusPage({required this.title, required this.body, this.action});
  final String title;
  final Widget body;
  final Widget? action;

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: context.semantic.canvas,
    appBar: AppBar(
      backgroundColor: context.semantic.canvas,
      surfaceTintColor: Colors.transparent,
      scrolledUnderElevation: 0,
      leading: IconButton(
        tooltip: 'Back',
        icon: const AmraustIcon('back'),
        onPressed: () {
          if (Navigator.of(context).canPop()) {
            Navigator.of(context).pop();
          } else {
            context.go('/more');
          }
        },
      ),
      titleSpacing: 0,
      title: Text(title, style: AmraustText.pageTitle(isTablet: false)),
      actions: [
        if (action != null)
          Padding(padding: const EdgeInsets.only(right: 12), child: action),
      ],
    ),
    body: SafeArea(
      top: false,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 620),
          child: body,
        ),
      ),
    ),
  );
}

class _BusClock extends StatefulWidget {
  const _BusClock({required this.builder});
  final Widget Function(BuildContext, DateTime) builder;

  @override
  State<_BusClock> createState() => _BusClockState();
}

class _BusClockState extends State<_BusClock> with WidgetsBindingObserver {
  Timer? _timer;
  bool _routeVisible = true;
  bool _foreground = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _routeVisible = ModalRoute.isCurrentOf(context) ?? true;
    _arm();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
    if (_foreground && _routeVisible) setState(() {});
    _arm();
  }

  void _arm() {
    _timer?.cancel();
    if (!_routeVisible || !_foreground) return;
    final millis = DateTime.now().millisecondsSinceEpoch;
    _timer = Timer(Duration(milliseconds: 60000 - millis % 60000), () {
      setState(() {});
      _arm();
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, DateTime.now());
}

class _Heading extends StatelessWidget {
  const _Heading(this.label);
  final String label;
  @override
  Widget build(BuildContext context) => Text(
    label,
    style: AmraustText.style(
      size: 19,
      weight: FontWeight.w700,
      color: context.semantic.ink,
    ),
  );
}

class _DirectionTabs extends StatelessWidget {
  const _DirectionTabs(this.selected, this.onChanged);
  final BusDirection selected;
  final ValueChanged<BusDirection> onChanged;

  @override
  Widget build(BuildContext context) {
    final c = context.semantic;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: c.card,
        borderRadius: BorderRadius.circular(24),
      ),
      child: Padding(
        padding: const EdgeInsets.all(3),
        child: Row(
          children: [
            for (final direction in BusDirection.values)
              Expanded(
                child: Semantics(
                  selected: direction == selected,
                  button: true,
                  child: Material(
                    color: direction == selected ? c.fill : Colors.transparent,
                    borderRadius: BorderRadius.circular(24),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(24),
                      onTap: () => onChanged(direction),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          vertical: 11,
                          horizontal: 3,
                        ),
                        child: Text(
                          direction.label,
                          textAlign: TextAlign.center,
                          style: AmraustText.style(
                            size: 15,
                            weight: FontWeight.w600,
                            color: direction == selected
                                ? c.onFill
                                : c.inkMuted,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _DestinationField extends StatelessWidget {
  const _DestinationField({
    required this.label,
    required this.onTap,
    this.onClear,
  });
  final String label;
  final VoidCallback onTap;
  final VoidCallback? onClear;

  @override
  Widget build(BuildContext context) {
    final c = context.semantic;
    final active = onClear != null;
    final radius = BorderRadius.circular(16);
    return Material(
      color: c.surface,
      shape: RoundedRectangleBorder(
        borderRadius: radius,
        side: BorderSide(
          color: active ? c.action : c.hairline,
          width: active ? 2 : 1.5,
        ),
      ),
      child: InkWell(
        borderRadius: radius,
        onTap: onTap,
        child: Padding(
          padding: EdgeInsets.only(left: 14, right: active ? 4 : 14),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 54),
            child: Row(
              children: [
                AmraustIcon('search', color: c.action),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    label,
                    style: AmraustText.style(
                      size: 18,
                      weight: FontWeight.w500,
                      color: active ? c.ink : c.inkMuted,
                    ),
                  ),
                ),
                if (active)
                  IconButton(
                    onPressed: onClear,
                    tooltip: 'Clear stop',
                    icon: const AmraustIcon('close', size: 20),
                  )
                else
                  AmraustIcon('place', color: c.action, size: 22),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
