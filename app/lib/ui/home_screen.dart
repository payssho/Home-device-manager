import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/device.dart';
import '../state/providers.dart';
import 'add_device_screen.dart';
import 'projecteur_screen.dart';
import 'widgets/ambiance.dart';
import 'widgets/device_tile.dart';

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final devices = ref.watch(devicesProvider);
    final list = devices.value ?? const <Device>[];
    final views = [for (final d in list) ref.watch(lightProvider(d.id))];
    final glows = [
      for (final v in views)
        glowOf(v.light, reachable: v.status == LinkStatus.connected),
    ];
    final litCount = glows.where((g) => g.strength > 0).length;

    return Scaffold(
      body: Ambiance(
        glows: glows,
        child: SafeArea(
          bottom: false,
          child: CustomScrollView(
            slivers: [
              SliverToBoxAdapter(
                child: _Header(
                  summary: devices.hasValue && list.isNotEmpty
                      ? _summary(litCount, list.length)
                      : null,
                ),
              ),
              switch (devices) {
                AsyncData(:final value) when value.isEmpty =>
                  const SliverFillRemaining(
                    hasScrollBody: false,
                    child: _EmptyState(),
                  ),
                AsyncData(:final value) => SliverPadding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                  sliver: SliverList.separated(
                    itemCount: value.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 8),
                    itemBuilder: (_, i) => DeviceTile(device: value[i]),
                  ),
                ),
                AsyncError() => const SliverFillRemaining(
                  hasScrollBody: false,
                  child: _Message(
                    'Impossible de lire la liste des lumières. '
                    "Redémarre l'app ; si ça persiste, réinstalle-la.",
                  ),
                ),
                _ => const SliverToBoxAdapter(child: _Skeleton()),
              },
            ],
          ),
        ),
      ),
      bottomNavigationBar: list.isEmpty
          ? null
          : _BottomActions(
              anyLit: litCount > 0,
              onAllOff: () {
                HapticFeedback.mediumImpact();
                for (var i = 0; i < list.length; i++) {
                  if (!views[i].light.on) continue;
                  ref
                      .read(lightProvider(list[i].id).notifier)
                      .update(views[i].light.copyWith(on: false));
                }
              },
            ),
    );
  }

  static String _summary(int lit, int total) {
    if (lit == 0) return 'Tout est éteint';
    if (lit == total) {
      return total == 1 ? 'La lumière est allumée' : 'Tout est allumé';
    }
    return '$lit sur $total allumée${lit > 1 ? 's' : ''}';
  }
}

/// Écran d'ajout. Remplacé dans la démo web, qui n'a ni Bluetooth ni UDP.
final addDeviceScreenProvider = Provider<WidgetBuilder>(
  (ref) =>
      (_) => const AddDeviceScreen(),
);

void openAddDevice(BuildContext context) => Navigator.of(context).push(
  MaterialPageRoute<void>(
    builder: ProviderScope.containerOf(context).read(addDeviceScreenProvider),
  ),
);

class _Header extends StatelessWidget {
  const _Header({required this.summary});

  final String? summary;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 48, 24, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: Text('Ma maison', style: text.displayMedium)),
              IconButton.filledTonal(
                tooltip: 'Télécommande du projecteur',
                onPressed: () => openProjecteur(context),
                icon: const Icon(Icons.videocam_outlined),
              ),
            ],
          ),
          if (summary != null) ...[
            const SizedBox(height: 6),
            Text(
              summary!,
              style: text.bodyLarge?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Les deux gestes du soir, à portée de pouce.
class _BottomActions extends StatelessWidget {
  const _BottomActions({required this.anyLit, required this.onAllOff});

  final bool anyLit;
  final VoidCallback onAllOff;

  @override
  Widget build(BuildContext context) => SafeArea(
    child: Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
      child: Row(
        children: [
          Expanded(
            child: FilledButton.tonalIcon(
              onPressed: anyLit ? onAllOff : null,
              icon: const Icon(Icons.bedtime_outlined),
              label: const Text('Tout éteindre'),
            ),
          ),
          const SizedBox(width: 8),
          FilledButton.icon(
            onPressed: () => openAddDevice(context),
            icon: const Icon(Icons.add),
            label: const Text('Ajouter'),
          ),
        ],
      ),
    ),
  );
}

class _EmptyState extends StatelessWidget {
  const _EmptyState();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Aucune lumière pour l’instant',
            style: theme.textTheme.headlineSmall,
          ),
          const SizedBox(height: 8),
          Text(
            'Ajoute ta lampe iStrip+ en Bluetooth ou tes ampoules WiZ en '
            'Wi‑Fi : elles s’allumeront d’ici.',
            style: theme.textTheme.bodyLarge?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const Spacer(),
          SafeArea(
            top: false,
            child: SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: () => openAddDevice(context),
                icon: const Icon(Icons.add),
                label: const Text('Ajouter une lumière'),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Message extends StatelessWidget {
  const _Message(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(24),
    child: Text(text, style: Theme.of(context).textTheme.bodyLarge),
  );
}

/// Silhouettes des lignes pendant le chargement de la liste.
class _Skeleton extends StatelessWidget {
  const _Skeleton();

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.surfaceContainer;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      child: Column(
        children: [
          for (var i = 0; i < 3; i++)
            Container(
              height: 88,
              margin: const EdgeInsets.only(bottom: 8),
              decoration: BoxDecoration(
                color: color,
                borderRadius: BorderRadius.circular(20),
              ),
            ),
        ],
      ),
    );
  }
}
