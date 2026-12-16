/// ============================================================
/// FARM SELECTOR WIDGET — Dashboard Widget for Farm Selection
/// ============================================================
///
/// 🧠 LOCATION CONTEXT:
///   features/farm_management/presentation/widgets/ = presentation widgets
///
/// ✅ Responsibilities:
///   - Display current farm name and allow switching between farms
///   - Used as a dashboard widget (farm_farm_selector)
///   - Connects to farmSelectorProvider for farm list + selection
///
/// ✅ ARCHITECTURE COMPLIANCE:
///   - Uses providers (never direct Supabase calls)
///   - Wrapped in ModuleErrorBoundary by the dashboard renderer
/// ============================================================
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:famhub_app/features/farm_management/application/providers/farm_selector_provider.dart';
import 'package:famhub_app/features/farm_management/application/providers/farm_tab_navigation_provider.dart';
import 'package:famhub_app/features/farm_management/application/providers/hierarchy_provider.dart';
import 'package:famhub_app/features/farm_management/domain/entities/farm_entity.dart';

/// Farm Selector dashboard widget.
///
/// Registered as 'farm_farm_selector' in the WidgetRegistry.
class FarmSelectorWidget extends ConsumerWidget {
  const FarmSelectorWidget({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final selectorState = ref.watch(farmSelectorProvider);
    final selectedEntityId = ref.watch(hierarchyProvider).entityId;
    final theme = Theme.of(context);

    return Container(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Select Farm',
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 8),
          if (selectorState.isLoading)
            const SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          else if (selectorState.farms.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Text(
                'No farms found',
                style: TextStyle(
                  fontSize: 12,
                  color: Colors.grey.shade500,
                ),
              ),
            )
          else
            Column(
              children: [
                // Current farm display
                InkWell(
                  onTap: () =>
                      _openFarm(ref, _selectedFarm(selectorState, ref)),
                  borderRadius: BorderRadius.circular(8),
                  child: Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.green.shade50,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: Colors.green.shade200),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.agriculture,
                          size: 18,
                          color: Colors.green.shade700,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            _selectedFarmName(selectorState, ref),
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: Colors.green.shade800,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        Icon(
                          Icons.open_in_new,
                          size: 16,
                          color: Colors.green.shade600,
                        ),
                        if (selectorState.farms.length > 1)
                          Icon(
                            Icons.arrow_drop_down,
                            size: 20,
                            color: Colors.green.shade600,
                          ),
                      ],
                    ),
                  ),
                ),
                // Farm list (if more than one farm). Keep the selector
                // compact: show up to three options at once and let the
                // remaining farms scroll inside this bounded area.
                if (selectorState.farms.length > 1) ...[
                  const SizedBox(height: 8),
                  SizedBox(
                    height: selectorState.farms.length > 3 ? 126 : null,
                    child: ListView.builder(
                      shrinkWrap: selectorState.farms.length <= 3,
                      physics: selectorState.farms.length > 3
                          ? const BouncingScrollPhysics()
                          : const NeverScrollableScrollPhysics(),
                      itemCount: selectorState.farms.length,
                      itemBuilder: (context, index) => _farmOption(
                        selectorState.farms[index],
                        ref,
                        selectedEntityId,
                      ),
                    ),
                  ),
                ],
              ],
            ),
        ],
      ),
    );
  }
  String _selectedFarmName(FarmSelectorState state, WidgetRef ref) {
    final hierarchy = ref.read(hierarchyProvider);
    if (hierarchy.entityId == null) return 'No farm selected';
    final farm = state.farms.cast<FarmEntity?>().firstWhere(
      (f) => f?.id == hierarchy.entityId,
      orElse: () => null,
    );
    return farm?.farmName ?? 'Unknown Farm';
  }

  FarmEntity? _selectedFarm(FarmSelectorState state, WidgetRef ref) {
    final hierarchy = ref.read(hierarchyProvider);
    if (hierarchy.entityId == null) return null;
    return state.farms.cast<FarmEntity?>().firstWhere(
      (f) => f?.id == hierarchy.entityId,
      orElse: () => null,
    );
  }

  /// Open a farm's details — inside the My Farms tab, never as a pushed
  /// route. Selecting the farm also refreshes the Overview dashboard for
  /// it; the tab request makes the details appear in My Farms, where the
  /// back arrow (or re-tapping the My Farms tab) returns to the farm list.
  void _openFarm(WidgetRef ref, FarmEntity? farm) {
    if (farm == null) return;
    ref.read(hierarchyProvider.notifier).selectEntity(farm);
    ref
        .read(farmTabNavigationProvider.notifier)
        .goTo(FarmManagementTab.myFarms);
  }

  Widget _farmOption(FarmEntity farm, WidgetRef ref, String? selectedEntityId) {
    final isSelected = farm.id == selectedEntityId;
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Container(
        decoration: BoxDecoration(borderRadius: BorderRadius.circular(6)),
        child: Row(
          children: [
            // Farm name — selecting it promotes it to the top and refreshes
            // the overview data for that farm (no navigation).
            Expanded(
              child: InkWell(
                onTap: () =>
                    ref.read(hierarchyProvider.notifier).selectEntity(farm),
                borderRadius: BorderRadius.circular(6),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 6,
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.terrain,
                        size: 14,
                        color: isSelected
                            ? Colors.green.shade700
                            : Colors.grey.shade600,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          farm.farmName,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: isSelected
                                ? FontWeight.w600
                                : FontWeight.w400,
                            color: isSelected
                                ? Colors.green.shade800
                                : Colors.grey.shade700,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            // Explicit "Open" action beside the name.
            TextButton(
              onPressed: () => _openFarm(ref, farm),
              style: TextButton.styleFrom(
                visualDensity: VisualDensity.compact,
                padding: const EdgeInsets.symmetric(horizontal: 8),
              ),
              child: const Text('Open'),
            ),
          ],
        ),
      ),
    );
  }
}
