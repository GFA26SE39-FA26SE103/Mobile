import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supermarket_staff/core/theme/app_colors.dart';
import 'package:supermarket_staff/core/theme/app_theme.dart';
import 'package:supermarket_staff/data/models.dart';
import 'package:supermarket_staff/data/providers.dart';
import 'package:supermarket_staff/features/alerts/incoming_alert.dart';
import 'package:supermarket_staff/features/tasks/detection_evidence.dart';
import 'package:supermarket_staff/features/tasks/tasks_screens.dart';

import 'helpers.dart';

final captured = DateTime(2026, 12, 9, 10, 32);
const taskUrl = '/api/tasks/task-1/detection-evidence/CRITICAL';
const offerUrl = '/api/task-offers/offer-1/detection-evidence/CRITICAL';
List<int> photo() => base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+a/2sAAAAASUVORK5CYII=',
);

void main() {
  testWidgets(
    'task detail shows detection separately and opens a zoomable original',
    (tester) async {
      final task = StaffTask(
        taskId: 'task-1',
        origin: TaskOrigin.operationalEvent,
        sourceCode: 'EVT-1',
        title: 'Assist checkout',
        priority: Severity.high,
        zoneName: 'Checkout',
        location: '',
        instructions: 'Open a counter',
        createdAt: captured,
        acceptedAt: captured,
        status: TaskStatus.inProgress,
        detectionEvidence: [
          DetectionEvidence(
            priority: 'CRITICAL',
            capturedAt: captured,
            imageUrl: taskUrl,
          ),
        ],
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            tasksProvider.overrideWith((ref) => Stream.value([task])),
            taskEvidenceProvider(task.taskId).overrideWith(
              (ref) async => const TaskEvidenceState(
                taskId: 'task-1',
                requiresBefore: false,
                requiresAfter: false,
              ),
            ),
            evidenceImageProvider(taskUrl).overrideWith((ref) async => photo()),
          ],
          child: MaterialApp(
            theme: buildTheme(AppColors.light, Brightness.light),
            home: const TaskDetailScreen(taskId: 'task-1'),
          ),
        ),
      );
      await settle(tester);
      expect(find.byType(DetectionEvidenceCard), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(DetectionEvidenceCard),
          matching: find.textContaining('10:32'),
        ),
        findsOneWidget,
      );
      expect(find.text('HIGH'), findsNWidgets(2));
      final thumbnail = find.descendant(
        of: find.byType(DetectionEvidenceCard), matching: find.byType(InkWell),
      ).first;
      await tapVisible(tester, thumbnail);
      await settle(tester);
      expect(find.widgetWithText(AppBar, 'Detection evidence'), findsOneWidget);
      expect(find.byType(InteractiveViewer), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('a poll that rebuilds the card keeps the decoded photo', (tester) async {
    Widget card() => ProviderScope(
      overrides: [evidenceImageProvider(taskUrl).overrideWith((ref) async => photo())],
      child: MaterialApp(
        theme: buildTheme(AppColors.light, Brightness.light),
        home: Scaffold(
          body: DetectionEvidenceCard(
            frames: [DetectionEvidence(priority: 'CRITICAL', capturedAt: captured, imageUrl: taskUrl)],
          ),
        ),
      ),
    );
    await tester.pumpWidget(card());
    await settle(tester);
    final before = tester.widget<Image>(find.byType(Image));
    await tester.pumpWidget(card());
    await tester.pump();
    final after = tester.widget<Image>(find.byType(Image));
    expect(identical(before, after), isFalse);
    expect(after.image, before.image);
    expect(after.gaplessPlayback, isTrue);
  });

  testWidgets(
    'an unavailable offer image can retry without disabling Handle now',
    (tester) async {
      var reads = 0;
      final offer = TaskOffer(
        offerId: 'offer-1',
        origin: TaskOrigin.operationalEvent,
        sourceCode: 'EVT-1',
        title: 'Assist checkout',
        priority: Severity.high,
        zoneName: 'Checkout',
        location: '',
        measurement: '',
        instructions: '',
        createdAt: captured,
        recipients: 1,
        attempt: 1,
        nextAlertAt: null,
        detectionEvidence: [
          DetectionEvidence(
            priority: 'CRITICAL',
            capturedAt: captured,
            imageUrl: offerUrl,
          ),
        ],
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            offerProvider(
              offer.offerId,
            ).overrideWith((ref) => Stream.value(offer)),
            evidenceImageProvider(offerUrl).overrideWith((ref) async {
              if (reads++ == 0) throw Exception('Image unavailable');
              return photo();
            }),
          ],
          child: MaterialApp(
            theme: buildTheme(AppColors.light, Brightness.light),
            home: const Scaffold(body: TaskOfferSheet(offerId: 'offer-1')),
          ),
        ),
      );
      await settle(tester);
      expect(find.byType(DetectionEvidenceCard), findsOneWidget);
      final handleNow = find.widgetWithText(FilledButton, 'Handle now');
      expect(tester.widget<FilledButton>(handleNow).onPressed, isNotNull);
      final retry = find.text('Image unavailable\nRetry');
      await tester.ensureVisible(retry);
      await tester.tap(retry);
      await settle(tester);
      expect(reads, 2);
      expect(find.byType(Image), findsOneWidget);
      expect(tester.widget<FilledButton>(handleNow).onPressed, isNotNull);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(); // dispose the offer countdown timer
    },
  );

  testWidgets('no snapshot leaves the evidence card out of older tasks', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(AppColors.light, Brightness.light),
        home: const Scaffold(body: DetectionEvidenceCard(frames: [])),
      ),
    );
    expect(find.text('Detection evidence'), findsNothing);
  });
}
