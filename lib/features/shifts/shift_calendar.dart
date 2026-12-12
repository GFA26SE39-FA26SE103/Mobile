import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/providers.dart';
import '../../core/theme/app_colors.dart';
import '../../data/models.dart';
import '../../data/providers.dart';
import '../../shared/widgets.dart';

final _monthTitle = DateFormat('MMMM yyyy');
final _dayLabel = DateFormat('EEEE, MMM d');

DateTime dateOnly(DateTime t) {
  final l = t.toLocal();
  return DateTime(l.year, l.month, l.day);
}

/// Shifts that touch [day]: one that starts that day, or an overnight shift that runs into it.
List<Shift> shiftsOn(Iterable<Shift> shifts, DateTime day) {
  final from = dateOnly(day);
  final to = DateTime(from.year, from.month, from.day + 1);
  return shifts.where((s) => s.start.toLocal().isBefore(to) && s.end.toLocal().isAfter(from)).toList()
    ..sort((a, b) => a.start.compareTo(b.start));
}

/// "14–18" on whole hours, "6:30" when the shift does not start or end on the hour.
String _compactTime(Shift s) {
  final a = s.start.toLocal();
  final b = s.end.toLocal();
  if (a.minute == 0 && b.minute == 0) return '${a.hour}–${b.hour}';
  return '${a.hour}:${a.minute.toString().padLeft(2, '0')}';
}

/// Shows the month calendar over the screen and returns the day tapped, or null when it is closed.
Future<DateTime?> showShiftCalendar(BuildContext context, DateTime selected) => showModalBottomSheet<DateTime>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      showDragHandle: true,
      useSafeArea: true,
      builder: (_) => _CalendarSheet(selected: selected),
    );

class _CalendarSheet extends ConsumerStatefulWidget {
  const _CalendarSheet({required this.selected});
  final DateTime selected;

  @override
  ConsumerState<_CalendarSheet> createState() => _CalendarSheetState();
}

class _CalendarSheetState extends ConsumerState<_CalendarSheet> {
  late DateTime _month = DateTime(widget.selected.year, widget.selected.month);

  @override
  Widget build(BuildContext context) {
    final load = ref.watch(shiftMonthProvider(_month));
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 20),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        ShiftCalendar(
          month: _month,
          now: ref.watch(clockProvider)(),
          selected: widget.selected,
          shifts: ref.watch(shiftsProvider).valueOrNull ?? const [],
          loading: load.isLoading,
          onSelect: (day) => Navigator.of(context).pop(day),
          onMonth: (next) => setState(() => _month = next),
        ),
        if (load.hasError && !load.isLoading) ...[
          const SizedBox(height: 12),
          InfoBanner(
            tone: BannerTone.warning,
            icon: Icons.cloud_off_outlined,
            title: 'Could not load this month',
            body: '${load.error}',
            action: TextButton(
              style: TextButton.styleFrom(padding: EdgeInsets.zero, minimumSize: const Size(0, 36)),
              onPressed: () => ref.invalidate(shiftMonthProvider(_month)),
              child: const Text('Try again'),
            ),
          ),
        ],
      ]),
    );
  }
}

/// One month of the staff member's shifts. Each day shows its shift hours; tapping a day selects it.
class ShiftCalendar extends StatelessWidget {
  const ShiftCalendar({
    super.key,
    required this.month,
    required this.now,
    required this.selected,
    required this.shifts,
    required this.loading,
    required this.onSelect,
    required this.onMonth,
  });

  /// First day of the shown month.
  final DateTime month;
  final DateTime now;
  final DateTime selected;
  final List<Shift> shifts;

  /// The month is being read; its shifts may not all be known yet.
  final bool loading;
  final ValueChanged<DateTime> onSelect;
  final ValueChanged<DateTime> onMonth;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final theme = Theme.of(context).textTheme;
    final today = dateOnly(now);
    final days = DateTime(month.year, month.month + 1, 0).day;
    final blanks = month.weekday - 1;
    final weeks = ((blanks + days) / 7).ceil();
    final inMonth = shifts.where((s) {
      final day = dateOnly(s.start);
      return day.year == month.year && day.month == month.month;
    });
    final minutes = inMonth.fold(0, (sum, s) => sum + s.end.difference(s.start).inMinutes);
    final hours = NumberFormat('0.#').format(minutes / 60);
    return AppCard(
      padding: const EdgeInsets.fromLTRB(8, 4, 8, 10),
      child: Column(children: [
        Row(children: [
          IconButton(
            tooltip: 'Previous month',
            onPressed: () => onMonth(DateTime(month.year, month.month - 1)),
            icon: const Icon(Icons.chevron_left),
          ),
          Expanded(
            child: Column(children: [
              Text(_monthTitle.format(month), style: theme.titleSmall, textAlign: TextAlign.center),
              Text(
                loading && inMonth.isEmpty ? 'Loading…' : '${inMonth.length} shift${inMonth.length == 1 ? '' : 's'} · $hours h',
                style: theme.bodySmall,
              ),
            ]),
          ),
          IconButton(
            tooltip: 'Next month',
            onPressed: () => onMonth(DateTime(month.year, month.month + 1)),
            icon: const Icon(Icons.chevron_right),
          ),
        ]),
        // Keeps its height so the grid does not move when loading ends.
        SizedBox(height: 2, child: loading ? const LinearProgressIndicator(minHeight: 2) : null),
        const SizedBox(height: 6),
        ExcludeSemantics(
          child: Row(children: [
            for (final d in const ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'])
              Expanded(
                child: FittedBox(fit: BoxFit.scaleDown, child: Text(d, style: TextStyle(fontSize: 11.5, color: c.textMuted))),
              ),
          ]),
        ),
        const SizedBox(height: 4),
        for (var week = 0; week < weeks; week++)
          Row(children: [
            for (var column = 0; column < 7; column++)
              Expanded(
                child: switch (week * 7 + column - blanks + 1) {
                  final day when day >= 1 && day <= days => _DayCell(
                      day: DateTime(month.year, month.month, day),
                      today: today,
                      selected: selected,
                      // A day lists the shifts that start on it, so an overnight shift is drawn once.
                      shifts: [
                        for (final s in inMonth)
                          if (s.start.toLocal().day == day) s,
                      ],
                      onSelect: onSelect,
                    ),
                  _ => const SizedBox(height: _DayCell.height),
                },
              ),
          ]),
      ]),
    );
  }
}

class _DayCell extends StatelessWidget {
  const _DayCell({required this.day, required this.today, required this.selected, required this.shifts, required this.onSelect});
  static const height = 56.0;
  final DateTime day;
  final DateTime today;
  final DateTime selected;
  final List<Shift> shifts;
  final ValueChanged<DateTime> onSelect;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final isSelected = day == selected;
    final isToday = day == today;
    final hasShift = shifts.isNotEmpty;
    final fg = isSelected ? c.onPrimary : c.text;
    final times = shifts.length > 2 ? [_compactTime(shifts.first), '+${shifts.length - 1}'] : [for (final s in shifts) _compactTime(s)];
    return Semantics(
      button: true,
      selected: isSelected,
      label: '${_dayLabel.format(day)}${hasShift ? ', ${shifts.length} shift${shifts.length == 1 ? '' : 's'}' : ', no shift'}',
      child: InkWell(
        key: ValueKey('month-day-${day.day}'),
        borderRadius: BorderRadius.circular(10),
        onTap: () => onSelect(day),
        child: Container(
          height: height,
          margin: const EdgeInsets.all(1.5),
          padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 3),
          decoration: BoxDecoration(
            color: isSelected
                ? c.primary
                : hasShift
                    ? c.primaryTint
                    : null,
            borderRadius: BorderRadius.circular(10),
            border: isToday && !isSelected ? Border.all(color: c.primary, width: 1.5) : null,
          ),
          child: ExcludeSemantics(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.topCenter,
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Text('${day.day}', style: TextStyle(fontSize: 15, fontWeight: hasShift || isToday ? FontWeight.w700 : FontWeight.w400, color: fg)),
                for (final time in times)
                  Text(time, style: TextStyle(fontSize: 11, height: 1.2, fontWeight: FontWeight.w600, color: isSelected ? c.onPrimary : c.primary)),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}
