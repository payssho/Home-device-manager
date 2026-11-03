import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/device.dart';
import '../state/providers.dart';
import 'add_device_screen.dart';
import 'widgets/device_card.dart';

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final devices = ref.watch(devicesProvider);
    return Scaffold(
      body: CustomScrollView(
        slivers: [
          const SliverAppBar.large(title: Text('Ma maison')),
          switch (devices) {
            AsyncData(:final value) when value.isEmpty =>
              const SliverFillRemaining(
                hasScrollBody: false,
                child: _EmptyState(),
              ),
            AsyncData(:final value) => _DeviceGrid(devices: value),
            AsyncError(:final error) => SliverFillRemaining(
              hasScrollBody: false,
              child: Center(child: Text('Erreur de chargement : $error')),
            ),
            _ => const SliverFillRemaining(
              child: Center(child: CircularProgressIndicator()),
            ),
          },
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => openAddDevice(context),
        icon: const Icon(Icons.add),
        label: const Text('Ajouter'),
      ),
    );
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

class _DeviceGrid extends StatelessWidget {
  const _DeviceGrid({required this.devices});

  final List<Device> devices;

  @override
  Widget build(BuildContext context) => SliverPadding(
    padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
    sliver: SliverGrid.builder(
      gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
        maxCrossAxisExtent: 220,
        mainAxisSpacing: 12,
        crossAxisSpacing: 12,
        childAspectRatio: 0.95,
      ),
      itemCount: devices.length,
      itemBuilder: (_, i) => DeviceCard(device: devices[i]),
    ),
  );
}

class _EmptyState extends StatelessWidget {
  const _EmptyState();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.all(32),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            Icons.lightbulb_outline,
            size: 72,
            color: theme.colorScheme.primary,
          ),
          const SizedBox(height: 16),
          Text('Aucun appareil', style: theme.textTheme.headlineSmall),
          const SizedBox(height: 8),
          Text(
            'Ajoute ta lampe iStrip+ ou tes ampoules WiZ pour les piloter '
            'depuis ici.',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyMedium,
          ),
          const SizedBox(height: 24),
          FilledButton.icon(
            onPressed: () => openAddDevice(context),
            icon: const Icon(Icons.add),
            label: const Text('Ajouter un appareil'),
          ),
        ],
      ),
    );
  }
}
