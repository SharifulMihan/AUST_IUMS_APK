part of 'bus_screen.dart';

BusReminder? _findReminder(
  List<BusReminder> reminders,
  BusService bus,
  int minute,
) => reminders
    .where((item) => item.bus.id == bus.id && item.minute == minute)
    .firstOrNull;

const _weekdays = [
  (7, 'Su'),
  (1, 'Mo'),
  (2, 'Tu'),
  (3, 'We'),
  (4, 'Th'),
  (5, 'Fr'),
  (6, 'Sa'),
];

String _daysLabel(Set<int> days) => _weekdays
    .where((day) => days.contains(day.$1))
    .map((day) => day.$2)
    .join(' · ');

String _reminderError(BusReminderResult result) => switch (result) {
  BusReminderResult.expired =>
    'Today’s reminder time has passed. Choose weekdays for future trips.',
  BusReminderResult.notificationsDenied =>
    'Allow notifications for Amraust in Android Settings to save reminders.',
  BusReminderResult.exactAlarmsDenied =>
    'Allow Alarms & reminders for Amraust in Android Settings, then try again.',
  BusReminderResult.unsupported =>
    'Departure notifications are available on Android.',
  BusReminderResult.failed => 'Couldn’t update the reminder. Please try again.',
  BusReminderResult.saved => '',
};

Future<void> _editBusReminder(
  BuildContext context,
  BusTimetable table,
  BusService bus,
  int minute, {
  bool showConfirmation = true,
}) async {
  final saved = await showAmraustSheetOrDialog<bool>(
    context: context,
    builder: (_) => _ReminderSheet(table, bus, minute),
  );
  if (saved == true && showConfirmation && context.mounted) {
    await _open(context, _AlertsPage(table, confirmed: true));
  }
}

class _ReminderSheet extends ConsumerStatefulWidget {
  const _ReminderSheet(this.table, this.bus, this.minute);
  final BusTimetable table;
  final BusService bus;
  final int minute;
  @override
  ConsumerState<_ReminderSheet> createState() => _ReminderSheetState();
}

class _ReminderSheetState extends ConsumerState<_ReminderSheet> {
  late final BusReminder? _existing;
  late final Set<int> _days;
  late bool _frequent;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final list = ref
        .read(busReminderStoreProvider)
        .read(widget.table, DateTime.now());
    _existing = _findReminder(list, widget.bus, widget.minute);
    _days = {...?_existing?.weekdays};
    _frequent = _existing?.frequent ?? false;
  }

  BusReminder _draft(DateTime now) => BusReminder(
    bus: widget.bus,
    minute: widget.minute,
    day: dhakaDay(now),
    frequent: _frequent,
    weekdays: _days,
  );

  Future<void> _apply(BusReminder draft, {bool remove = false}) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    final result = await ref
        .read(busReminderStoreProvider)
        .change(widget.table, remove ? _existing! : draft, remove: remove);
    if (!mounted) return;
    if (result == BusReminderResult.saved) {
      ref.invalidate(busRemindersProvider);
      Navigator.of(context).pop(!remove);
    } else {
      setState(() {
        _busy = false;
        _error = _reminderError(result);
      });
    }
  }

  @override
  Widget build(BuildContext context) => _BusClock(
    builder: (context, now) {
      final c = context.semantic;
      final draft = _draft(now);
      final alarms = draft.alarms(now);
      final leads = _frequent
          ? 'Every 15 minutes from ${busTime(widget.minute - 60)} '
                'to ${busTime(widget.minute - 15)}.'
          : 'One notification at ${busTime(widget.minute - 15)}.';
      final summary = alarms.isEmpty
          ? _reminderError(BusReminderResult.expired)
          : _days.isNotEmpty
          ? 'Weekly on ${_daysLabel(_days)}. $leads'
          : !_frequent
          ? '$leads Today only.'
          : 'Today at ${alarms.map((alarm) {
              final local = dhakaClock(alarm.trigger);
              return busTime(local.hour * 60 + local.minute);
            }).join(', ')}. Alerts stop at departure.';
      return PopScope(
        canPop: !_busy,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Expanded(child: _Heading('Departure reminder')),
                IconButton(
                  tooltip: 'Cancel',
                  onPressed: _busy ? null : () => Navigator.of(context).pop(),
                  icon: const AmraustIcon('close', size: 20),
                ),
              ],
            ),
            Text(
              '${widget.bus.name}  ·  ${widget.bus.origin}  ·  ${busTime(widget.minute)}',
              style: AmraustText.style(
                size: 18,
                color: c.action,
                weight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 9),
            _ReminderChoice(
              selected: !_frequent,
              title: '15 minutes before',
              subtitle: 'One notification at ${busTime(widget.minute - 15)}',
              onTap: _busy ? null : () => setState(() => _frequent = false),
            ),
            const SizedBox(height: 10),
            _ReminderChoice(
              selected: _frequent,
              title: 'Every 15 minutes',
              subtitle:
                  'In the last hour, ending at ${busTime(widget.minute - 15)}',
              onTap: _busy ? null : () => setState(() => _frequent = true),
            ),
            const SizedBox(height: 13),
            Row(
              children: [
                const Expanded(child: _Heading('Repeat on')),
                TextButton(
                  onPressed: _busy || _days.isEmpty
                      ? null
                      : () => setState(_days.clear),
                  child: const Text('Today only'),
                ),
              ],
            ),
            Wrap(
              spacing: 5,
              runSpacing: 6,
              alignment: WrapAlignment.spaceBetween,
              children: [
                for (final (day, label) in _weekdays)
                  Semantics(
                    selected: _days.contains(day),
                    child: Material(
                      color: _days.contains(day) ? c.fill : c.card,
                      shape: const CircleBorder(),
                      child: InkWell(
                        customBorder: const CircleBorder(),
                        onTap: _busy
                            ? null
                            : () => setState(() {
                                if (!_days.remove(day)) _days.add(day);
                              }),
                        child: SizedBox(
                          width: 44,
                          height: 44,
                          child: Center(
                            child: Text(
                              label,
                              style: TextStyle(
                                color: _days.contains(day) ? c.onFill : c.ink,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            AmraustCard(
              margin: EdgeInsets.zero,
              color: _error == null ? c.card : c.dangerTint,
              radius: 16,
              padding: const EdgeInsets.all(13),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  AmraustIcon(
                    'info',
                    size: 19,
                    color: _error == null ? c.action : c.danger,
                  ),
                  const SizedBox(width: 9),
                  Expanded(
                    child: Text(
                      _error ?? summary,
                      style: TextStyle(
                        color: _error == null ? c.inkMuted : c.danger,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            AmraustButton(
              label: _existing == null ? 'Save reminder' : 'Save changes',
              loading: _busy,
              iconName: 'check',
              onPressed: alarms.isEmpty || _busy ? null : () => _apply(draft),
            ),
            if (_existing != null)
              TextButton(
                onPressed: _busy ? null : () => _apply(draft, remove: true),
                child: Text(
                  'Remove reminder',
                  style: TextStyle(color: c.danger),
                ),
              ),
          ],
        ),
      );
    },
  );
}

class _ReminderChoice extends StatelessWidget {
  const _ReminderChoice({
    required this.selected,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });
  final bool selected;
  final String title, subtitle;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) {
    final c = context.semantic;
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(17),
      side: BorderSide(color: selected ? c.action : c.hairline),
    );
    return Semantics(
      selected: selected,
      button: true,
      child: Material(
        color: selected ? c.card : c.surface,
        shape: shape,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(13),
            child: Row(
              children: [
                Icon(
                  selected
                      ? Icons.radio_button_checked
                      : Icons.radio_button_off,
                  color: selected ? c.action : c.inkMuted,
                  size: 22,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: AmraustText.style(
                          size: 17,
                          weight: FontWeight.w700,
                        ),
                      ),
                      Text(subtitle, style: TextStyle(color: c.inkMuted)),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _AlertsPage extends ConsumerStatefulWidget {
  const _AlertsPage(this.table, {this.confirmed = false});
  final BusTimetable table;
  final bool confirmed;
  @override
  ConsumerState<_AlertsPage> createState() => _AlertsPageState();
}

class _AlertsPageState extends ConsumerState<_AlertsPage> {
  bool _changing = false;
  bool _confirmed = false;

  @override
  void initState() {
    super.initState();
    _confirmed = widget.confirmed;
  }

  @override
  Widget build(BuildContext context) {
    final c = context.semantic;
    final reminders = ref.watch(busRemindersProvider);
    final sync = ref.watch(busReminderCloudSyncProvider);
    return _BusPage(
      title: 'My alerts',
      body: _BusClock(
        builder: (context, now) {
          final list =
              (reminders.valueOrNull ?? [])
                  .where(
                    (item) =>
                        item.weekdays.isNotEmpty ||
                        departureInstant(item.day, item.minute).isAfter(now),
                  )
                  .toList()
                ..sort((a, b) => a.minute.compareTo(b.minute));
          return Column(
            children: [
              Expanded(
                child: ListView(
                  padding: _pagePadding,
                  children: [
                    if (sync.valueOrNull == false)
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: const Text('Account sync unavailable'),
                        subtitle: const Text(
                          'Reminders are saved on this device.',
                        ),
                        trailing: TextButton(
                          onPressed: sync.isLoading
                              ? null
                              : () => ref.invalidate(busReminderCloudSyncProvider),
                          child: Text(sync.isLoading ? 'Retrying…' : 'Retry'),
                        ),
                      ),
                    if (reminders.isLoading && !reminders.hasValue)
                      const Center(child: CircularProgressIndicator())
                    else if (list.isEmpty)
                      const _BusEmpty(
                        title: 'No reminders yet',
                        body: 'Tap a bell beside a departure to set your first reminder.',
                      )
                    else ...[
                      if (_confirmed)
                        AmraustCard(
                          margin: const EdgeInsets.only(top: 10, bottom: 14),
                          color: c.warningContainer,
                          child: Row(
                            children: [
                              AmraustIcon('check', color: c.ink),
                              const SizedBox(width: 10),
                              const Expanded(child: Text('Reminder saved')),
                            ],
                          ),
                        ),
                      for (final item in list)
                        AmraustCard(
                          margin: const EdgeInsets.only(top: 8, bottom: 5),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Row(
                                children: [
                                  Expanded(child: _Heading(item.bus.name)),
                                  _Heading(busTime(item.minute)),
                                ],
                              ),
                              Text(
                                item.bus.origin == item.bus.destination
                                    ? '${item.bus.origin} departure'
                                    : '${item.bus.origin}  →  ${item.bus.destination}',
                              ),
                              const SizedBox(height: 12),
                              Text(
                                item.frequent
                                    ? 'Every 15 min in the last hour'
                                    : '15 min before',
                                style: TextStyle(
                                  color: c.action,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              Text(
                                item.weekdays.isEmpty
                                    ? 'Today only'
                                    : _daysLabel(item.weekdays),
                              ),
                              const SizedBox(height: 8),
                              Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  AmraustButton(
                                    label: 'Edit reminder',
                                    iconName: 'edit',
                                    compact: true,
                                    variant: AmraustButtonVariant.secondary,
                                    onPressed: _changing
                                        ? null
                                        : () => _editBusReminder(
                                            context,
                                            widget.table,
                                            item.bus,
                                            item.minute,
                                            showConfirmation: false,
                                          ),
                                  ),
                                  IconButton(
                                    tooltip: 'Remove ${item.bus.name} reminder',
                                    icon: AmraustIcon('trash', color: c.danger),
                                    onPressed: _changing
                                        ? null
                                        : () async {
                                            setState(() => _changing = true);
                                            final result = await ref
                                                .read(busReminderStoreProvider)
                                                .change(
                                                  widget.table,
                                                  item,
                                                  remove: true,
                                                );
                                            if (!mounted) return;
                                            setState(() {
                                              _changing = false;
                                              _confirmed = false;
                                            });
                                            if (result ==
                                                BusReminderResult.saved) {
                                              ref.invalidate(
                                                busRemindersProvider,
                                              );
                                            } else {
                                              ScaffoldMessenger.of(this.context)
                                                  .showSnackBar(
                                                    SnackBar(
                                                      content: Text(
                                                        _reminderError(result),
                                                      ),
                                                    ),
                                                  );
                                            }
                                          },
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                    ],
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(_side, 8, _side, 4),
                child: AmraustButton(
                  label: 'Browse departures',
                  iconName: 'forward',
                  onPressed: () {
                    Navigator.of(context).popUntil(
                      (route) => route.isFirst || route.settings.name == '/bus',
                    );
                  },
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _BusEmpty extends StatelessWidget {
  const _BusEmpty({
    required this.title,
    required this.body,
    this.icon,
    this.action,
  });
  final String title, body;
  final String? icon;
  final Widget? action;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 25),
    child: Column(
      children: [
        if (icon == null)
          SvgPicture.asset(
            'assets/bus/more.svg',
            width: 210,
            excludeFromSemantics: true,
          )
        else
          AmraustIcon(icon!, size: 38, color: context.semantic.action),
        const SizedBox(height: 10),
        _Heading(title),
        const SizedBox(height: 4),
        Text(
          body,
          textAlign: TextAlign.center,
          style: TextStyle(color: context.semantic.inkMuted),
        ),
        if (action != null) ...[const SizedBox(height: 12), action!],
      ],
    ),
  );
}
