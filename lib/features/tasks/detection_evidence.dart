import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_colors.dart';
import '../../data/models.dart';
import '../../data/providers.dart';
import '../../shared/format.dart';
import '../../shared/widgets.dart';

/// Event snapshots only; loading these never disables a Task response or completion action.
class DetectionEvidenceCard extends StatelessWidget {
  const DetectionEvidenceCard({super.key, required this.frames});
  final List<DetectionEvidence> frames;

  @override
  Widget build(BuildContext context) {
    if (frames.isEmpty) return const SizedBox.shrink();
    return AppCard(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Detection evidence',
            style: Theme.of(context).textTheme.titleSmall,
          ),
          const SizedBox(height: 4),
          Text(
            'Camera image when the Event was detected',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 10),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (var i = 0; i < frames.take(2).length; i++) ...[
                if (i > 0) const SizedBox(width: 10),
                Expanded(child: _Thumbnail(frame: frames[i])),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

String _caption(DetectionEvidence frame) =>
    'Event ${frame.priority} · ${dayShort(frame.capturedAt)} · ${hm(frame.capturedAt)}';

class _Thumbnail extends StatelessWidget {
  const _Thumbnail({required this.frame});
  final DetectionEvidence frame;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Semantics(
        button: true,
        label: 'Open ${frame.priority} detection evidence',
        child: InkWell(
          onTap: () => Navigator.of(context).push<void>(
            MaterialPageRoute(
              builder: (_) => Scaffold(
                appBar: AppBar(
                  title: const Text('Detection evidence'),
                  leading: const CloseButton(),
                ),
                body: Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.all(16),
                      child: Text(_caption(frame)),
                    ),
                    Expanded(
                      child: InteractiveViewer(
                        minScale: 1,
                        maxScale: 4,
                        child: SizedBox.expand(
                          child: _DetectionPhoto(url: frame.imageUrl),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: AspectRatio(
              aspectRatio: 16 / 9,
              child: _DetectionPhoto(url: frame.imageUrl),
            ),
          ),
        ),
      ),
      const SizedBox(height: 6),
      Text(_caption(frame), style: Theme.of(context).textTheme.bodySmall),
    ],
  );
}

class _DetectionPhoto extends ConsumerWidget {
  const _DetectionPhoto({required this.url});
  final String url;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    Widget unavailable() => Container(
      color: context.colors.surface2,
      alignment: Alignment.center,
      child: TextButton.icon(
        onPressed: () => ref.invalidate(evidenceImageProvider(url)),
        icon: const Icon(Icons.refresh, size: 18),
        label: const Text(
          'Image unavailable\nRetry',
          textAlign: TextAlign.center,
        ),
      ),
    );
    return ref
        .watch(evidenceImageProvider(url))
        .when(
          data: (bytes) => Image.memory(
            imageBytes(bytes),
            fit: BoxFit.contain,
            gaplessPlayback: true,
            errorBuilder: (_, _, _) => unavailable(),
          ),
          loading: () => Center(
            child: SizedBox(
              width: 24,
              height: 24,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: context.colors.textMuted,
              ),
            ),
          ),
          error: (_, _) => unavailable(),
        );
  }
}
