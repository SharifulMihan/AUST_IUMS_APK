part of 'bus_screen.dart';

class _BusCard extends StatelessWidget {
  const _BusCard({
    required this.bus,
    required this.trip,
    required this.now,
    required this.index,
    required this.upcoming,
    required this.saved,
    required this.onBell,
    this.stop,
    this.onTap,
  });
  final BusService bus;
  final BusTrip trip;
  final DateTime now;
  final int index;
  final bool upcoming;
  final bool saved;
  final String? stop;
  final VoidCallback onBell;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.semantic;
    final hero = index == 0 && upcoming;
    final palette = (index + 3) % 4;
    const backgrounds = [
      Color(0xFFEAF3FF),
      Color(0xFFF3EEFF),
      Color(0xFFFFF2DF),
      Color(0xFFE2F6EB),
    ];
    const accents = [
      Color(0xFF234E7C),
      Color(0xFF5C4288),
      Color(0xFF80501F),
      Color(0xFF0E6B37),
    ];
    final dark = context.isDarkMode;
    final background = hero
        ? c.fill
        : dark
        ? c.card
        : backgrounds[palette];
    final ink = hero ? c.onFill : c.ink;
    final accent = hero
        ? c.onFillMuted
        : dark
        ? c.inkMuted
        : accents[palette];
    final badgeInk = hero ? c.onHighlight : accent;
    final scene = hero ? 'hero' : ['blue', 'lilac', 'amber', 'mint'][palette];
    final route = bus.stops.length == 1
        ? 'Campus departure'
        : '${bus.origin}  →  '
              '${bus.fromCampus && stop != null ? stop : bus.destination}';
    final next = bus.trips
        .where((item) => item.departure > trip.departure)
        .firstOrNull;
    return AmraustCard(
      margin: EdgeInsets.zero,
      padding: EdgeInsets.zero,
      color: background,
      onTap: onTap,
      child: LayoutBuilder(
        builder: (context, bounds) {
          final textScale = MediaQuery.textScalerOf(context).scale(16) / 16;
          final artWidth = (bounds.maxWidth * .44).clamp(
            0.0,
            hero ? 174.0 : 144.0,
          );
          final showArt = textScale <= 1.3 && bounds.maxWidth > 270;
          return Stack(
            alignment: Alignment.bottomRight,
            children: [
              if (showArt)
                Positioned(
                  right: 0,
                  bottom: 0,
                  child: SvgPicture.asset(
                    'assets/bus/$scene.svg',
                    width: artWidth,
                    excludeFromSemantics: true,
                  ),
                ),
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 9, 12, 9),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Wrap(
                                spacing: 8,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                children: [
                                  Text(
                                    bus.name,
                                    style: AmraustText.style(
                                      size: 22,
                                      weight: FontWeight.w700,
                                      height: 1.15,
                                      color: ink,
                                    ),
                                  ),
                                  Text(
                                    bus.bangla,
                                    style: AmraustText.style(
                                      size: 16,
                                      color: accent,
                                    ),
                                  ),
                                ],
                              ),
                              Text(
                                route,
                                style: AmraustText.style(
                                  size: 16,
                                  weight: FontWeight.w500,
                                  color: accent,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 6),
                        Material(
                          color: saved
                              ? c.highlight
                              : hero
                              ? Colors.white.withValues(alpha: .16)
                              : c.surface,
                          shape: const CircleBorder(),
                          child: IconButton(
                            onPressed: onBell,
                            tooltip: saved
                                ? 'Edit ${bus.name} reminder'
                                : 'Remind me about ${bus.name}',
                            icon: AmraustIcon(
                              saved ? 'check' : 'bell',
                              size: 22,
                              color: saved
                                  ? c.onHighlight
                                  : hero
                                  ? c.onFill
                                  : accent,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: ConstrainedBox(
                        constraints: BoxConstraints(
                          maxWidth:
                              bounds.maxWidth -
                              26 -
                              (showArt ? artWidth * .78 : 0),
                        ),
                        child: Wrap(
                          spacing: 5,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(
                              busTime(trip.departure),
                              style: AmraustText.style(
                                size: 27,
                                weight: FontWeight.w700,
                                height: 1.08,
                                color: ink,
                                tabular: true,
                              ),
                            ),
                            if (next != null)
                              Text(
                                '· ${busTime(next.departure)}',
                                style: AmraustText.style(
                                  size: 14,
                                  color: ink,
                                  weight: FontWeight.w500,
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 3),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: hero ? c.highlight : c.surface,
                          borderRadius: hero
                              ? AmraustRadii.highlighter
                              : BorderRadius.circular(14),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 2,
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              AmraustIcon('timer', size: 16, color: badgeInk),
                              const SizedBox(width: 4),
                              Text(
                                bus.countdown(trip, now),
                                style: AmraustText.style(
                                  size: 14,
                                  weight: FontWeight.w600,
                                  color: badgeInk,
                                  tabular: true,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _StopPicker extends StatefulWidget {
  const _StopPicker(this.timetable, this.direction);
  final BusTimetable timetable;
  final BusDirection direction;
  @override
  State<_StopPicker> createState() => _StopPickerState();
}

class _StopPickerState extends State<_StopPicker> {
  final _controller = TextEditingController();

  Future<void> _showResults(BusStopMatch match) async {
    FocusScope.of(context).unfocus();
    // Keep the picker on the stack so Back restores its query and scroll.
    final cleared = await _open<bool>(
      context,
      BusScreen._results(widget.direction, match.stop),
    );
    if (mounted && cleared == true) Navigator.of(context).pop();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.semantic;
    final inbound = widget.direction == BusDirection.toCampus;
    final query = _controller.text.trim();
    final hits = widget.timetable.search(widget.direction, query);
    final suggested = (widget.timetable.search(widget.direction, '')
        ..sort((a,b) => b.services.length.compareTo(a.services.length)))
        .take(3).map((s) => s.stop);
    return _BusPage(
      title: inbound ? 'Find a pickup stop' : 'Find a destination',
      body: Column(
        children: [
          Padding(
            padding: _pagePadding,
            child: TextField(
              controller: _controller,
              onChanged: (_) => setState(() {}),
              textInputAction: TextInputAction.search,
              onSubmitted: (input) {
                final matches = widget.timetable.search(widget.direction, input);
                if (matches.length == 1) _showResults(matches.single);
              },
              decoration: InputDecoration(
                hintText: inbound ? 'Kotha theke?' : 'Kothay Jaben?',
                prefixIcon: Padding(
                  padding: const EdgeInsets.all(13),
                  child: AmraustIcon('search', color: c.action),
                ),
                suffixIcon: query.isEmpty
                    ? Padding(
                        padding: const EdgeInsets.all(13),
                        child: AmraustIcon('place', color: c.action),
                      )
                    : IconButton(
                        tooltip: 'Clear search',
                        onPressed: () => setState(_controller.clear),
                        icon: const AmraustIcon('close', size: 20),
                      ),
                filled: true,
                fillColor: c.surface,
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(16),
                  borderSide: BorderSide(color: c.action, width: 1.5),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(16),
                  borderSide: BorderSide(color: c.action, width: 2),
                ),
              ),
            ),
          ),
          Expanded(
            child: _BusClock(
              builder: (context, now) => ListView.builder(
                key: ValueKey(query),
                padding: _pagePadding,
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                itemCount: hits.isEmpty ? 2 : hits.length + 1,
                itemBuilder: (context, index) {
                  if (index == 0) {
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (query.isEmpty) ...[
                          const SizedBox(height: 16),
                          const _Heading('Quick picks'),
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 8,
                            runSpacing: 4,
                            children: [
                              for (final name in suggested)
                                if (widget.timetable.stop(
                                      widget.direction,
                                      name,
                                    )
                                    case final stop?)
                                  AmraustButton(
                                    label: name,
                                    compact: true,
                                    variant: AmraustButtonVariant.secondary,
                                    onPressed: () => _showResults(stop),
                                  ),
                            ],
                          ),
                        ],
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 15),
                          child: Row(
                            children: [
                              Expanded(
                                child: _Heading(
                                  query.isEmpty
                                      ? 'All stops'
                                      : '${hits.length} matching stops',
                                ),
                              ),
                              if (query.isEmpty) Text('${hits.length} places'),
                            ],
                          ),
                        ),
                      ],
                    );
                  }
                  if (hits.isEmpty) {
                    return _BusEmpty(
                      icon: 'search',
                      title: 'No listed stop found',
                      body: 'Try a shorter spelling or check the other direction.',
                      action: AmraustButton(
                        label: 'Browse all stops',
                        compact: true,
                        variant: AmraustButtonVariant.secondary,
                        onPressed: () => setState(_controller.clear),
                      ),
                    );
                  }
                  final match = hits[index - 1];
                  final buses = widget.timetable.departures(
                    widget.direction,
                    now,
                    stop: match,
                  );
                  final next = buses.first.nextTrip(now);
                  return Column(
                    children: [
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: CircleAvatar(
                          backgroundColor: c.tint,
                          child: AmraustIcon('place', color: c.action),
                        ),
                        title: Text(
                          match.stop,
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        subtitle: Text(
                          buses.map((bus) => bus.name).toSet().join(' · '),
                        ),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              next == null ? 'Ended' : busTime(next.departure),
                              style: TextStyle(
                                color: c.action,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(width: 6),
                            const AmraustIcon('chevron-right', size: 18),
                          ],
                        ),
                        onTap: () => _showResults(match),
                      ),
                      Divider(height: 1, color: c.hairline),
                    ],
                  );
                },
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _RoutePage extends ConsumerStatefulWidget {
  const _RoutePage(this.table, this.bus, this.stop);
  final BusTimetable table;
  final BusService bus;
  final String? stop;

  @override
  ConsumerState<_RoutePage> createState() => _RoutePageState();
}

class _RoutePageState extends ConsumerState<_RoutePage> {
  BusTrip? _selectedTrip;

  @override
  Widget build(BuildContext context) {
    final c = context.semantic;
    final bus = widget.bus;
    final reminders = ref.watch(busRemindersProvider).valueOrNull ?? [];
    return _BusPage(
      title: 'Route details',
      action: IconButton(
        tooltip: 'Timetable notes',
        icon: const AmraustIcon('info'),
        onPressed: () => _open(context, const _TimetableNotes()),
      ),
      body: _BusClock(
        builder: (context, now) {
          final next = bus.nextTrip(now);
          final trip = _selectedTrip ?? next ?? bus.trips.first;
          final saved = _findReminder(reminders, bus, trip.departure) != null;
          void edit() =>
              _editBusReminder(context, widget.table, bus, trip.departure);
          return Column(
            children: [
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(_side, 5, _side, 14),
                  children: [
                    _BusCard(
                      bus: bus,
                      trip: trip,
                      now: now,
                      index: 0,
                      saved: saved,
                      upcoming: departureInstant(
                        dhakaDay(now),
                        trip.departure,
                      ).isAfter(now),
                      onBell: edit,
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        const Expanded(child: _Heading('Departure times')),
                        Text(
                          'From ${bus.origin}',
                          style: TextStyle(color: c.inkMuted),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      children: [
                        for (final choice in bus.trips)
                          ChoiceChip(
                            label: Text(busTime(choice.departure)),
                            selected: choice == trip,
                            onSelected: (_) =>
                                setState(() => _selectedTrip = choice),
                            showCheckmark: false,
                            labelStyle: TextStyle(
                              color: choice == trip ? c.onFill : c.action,
                              fontWeight: FontWeight.w600,
                            ),
                            selectedColor: c.fill,
                            backgroundColor: c.card,
                            side: BorderSide.none,
                            shape: const StadiumBorder(),
                          ),
                      ],
                    ),
                    const SizedBox(height: 15),
                    Row(
                      children: [
                        const Expanded(child: _Heading('Route stops')),
                        if (bus.stops.length > 1)
                          Text('${bus.stops.length} stops'),
                      ],
                    ),
                    const SizedBox(height: 7),
                    for (var i = 0; i < bus.stops.length; i++)
                      _RouteStop(
                        stop: bus.stops[i],
                        first: i == 0,
                        last: i == bus.stops.length - 1,
                        selected:
                            widget.stop != null &&
                            normalizeBusStop(bus.stops[i]) ==
                                normalizeBusStop(widget.stop!),
                        time: i == 0
                            ? trip.departure
                            : i == bus.stops.length - 1
                            ? trip.arrival
                            : null,
                      ),
                    if (bus.stops.length == 1)
                      const Padding(
                        padding: EdgeInsets.only(top: 15),
                        child: Text(
                          'Return stops are missing from the timetable.',
                        ),
                      ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(_side, 6, _side, 4),
                child: AmraustButton(
                  label: saved
                      ? 'Edit reminder'
                      : 'Remind me for ${busTime(trip.departure)}',
                  iconName: 'bell',
                  onPressed: edit,
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _RouteStop extends StatelessWidget {
  const _RouteStop({
    required this.stop,
    required this.first,
    required this.last,
    required this.selected,
    this.time,
  });
  final String stop;
  final bool first, last, selected;
  final int? time;

  @override
  Widget build(BuildContext context) {
    final c = context.semantic;
    return Row(
      children: [
        SizedBox(
          width: 20,
          height: 42,
          child: Stack(
            alignment: Alignment.center,
            children: [
              if (!first || !last)
                Positioned(
                  top: first ? 21 : 0,
                  bottom: last ? 21 : 0,
                  left: 9,
                  child: SizedBox(
                    width: 2,
                    child: ColoredBox(color: c.progressTrack),
                  ),
                ),
              Container(
                width: selected ? 18 : 12,
                height: selected ? 18 : 12,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: c.action, width: 2),
                  color: selected ? c.highlight : c.canvas,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            stop,
            style: AmraustText.style(
              size: 17,
              color: selected ? c.action : c.ink,
              weight: selected ? FontWeight.w700 : FontWeight.w400,
            ),
          ),
        ),
        if (time != null || selected)
          Text(
            time != null ? busTime(time!) : 'Your stop',
            style: TextStyle(color: c.action, fontWeight: FontWeight.w700),
          ),
      ],
    );
  }
}

class _TimetableNotes extends StatelessWidget {
  const _TimetableNotes();

  @override
  Widget build(BuildContext context) => _BusPage(
    title: 'About this timetable',
    body: ListView(
      padding: _pagePadding,
      children: [
        Align(
          alignment: Alignment.centerLeft,
          child: SvgPicture.asset(
            'assets/bus/more.svg',
            width: 210,
            excludeFromSemantics: true,
          ),
        ),
        const SizedBox(height: 14),
        const _Heading('Scheduled times only'),
        const Text(
          'Countdowns use Dhaka time. Operating days and current service are unconfirmed.',
        ),
        const SizedBox(height: 16),
        const Text(
          'Confirm current service with the AUST Bus Management Committee.',
        ),
      ],
    ),
  );
}
