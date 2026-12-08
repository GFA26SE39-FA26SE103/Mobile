import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supermarket_staff/core/theme/app_colors.dart';
import 'package:supermarket_staff/core/theme/app_theme.dart';
import 'package:supermarket_staff/data/models.dart';
import 'package:supermarket_staff/data/providers.dart';
import 'package:supermarket_staff/features/tasks/tasks_screens.dart';
import 'package:supermarket_staff/shared/widgets.dart';

import 'helpers.dart';

void main() {
  for (final priority in [Severity.low, Severity.medium, Severity.high, Severity.critical]) {
    testWidgets('${priority.label} agrees between the Task badge and detail row', (tester) async {
      final now = DateTime(2026, 12, 8, 10);
      final task = StaffTask(
        taskId: 'task-priority', origin: TaskOrigin.incident,
        sourceCode: 'INC-1', title: 'Clean spill', priority: priority,
        zoneName: 'Checkout', location: '', instructions: '',
        createdAt: now, acceptedAt: now, status: TaskStatus.inProgress,
      );
      await tester.pumpWidget(ProviderScope(
        overrides: [
          tasksProvider.overrideWith((ref) => Stream.value([task])),
          taskEvidenceProvider(task.taskId).overrideWith((ref) async => TaskEvidenceState(
            taskId: task.taskId, requiresBefore: false, requiresAfter: false,
          )),
        ],
        child: MaterialApp(
          theme: buildTheme(AppColors.light, Brightness.light),
          home: TaskDetailScreen(taskId: task.taskId),
        ),
      ));
      await settle(tester);

      expect(find.text(priority.label), findsNWidgets(2));
      final chip = tester.widget<SeverityChip>(find.byType(SeverityChip));
      expect(chip.solid, priority == Severity.high || priority == Severity.critical);
      for (final other in ['LOW', 'MEDIUM', 'HIGH', 'CRITICAL', 'WARNING', 'INFO']) {
        if (other != priority.label) expect(find.text(other), findsNothing);
      }
    });
  }

  testWidgets('event WARNING keeps its label', (tester) async {
    await tester.pumpWidget(MaterialApp(
      theme: buildTheme(AppColors.light, Brightness.light),
      home: const Scaffold(body: SeverityChip(Severity.warning)),
    ));
    expect(find.text('WARNING'), findsOneWidget);
    expect(find.text('MEDIUM'), findsNothing);
  });
}
