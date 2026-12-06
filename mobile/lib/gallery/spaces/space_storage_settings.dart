import 'package:flutter/material.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:immich_mobile/generated/translations.g.dart';
import 'package:immich_mobile/repositories/shared_space_api.repository.dart';
import 'package:immich_mobile/utils/bytes_units.dart';
import 'package:openapi/api.dart';

bool canManageSpaceStorage(SharedSpaceResponseDto space, SharedSpaceRole? role) =>
    space.supportsStorageSettings.orElse(false) == true &&
    (role == SharedSpaceRole.owner || role == SharedSpaceRole.spaceAdmin);

final _storageSettings = FutureProvider.autoDispose.family<SpaceStorageSettingsDto, String>(
  (ref, id) => ref.watch(sharedSpaceApiRepositoryProvider).getStorageSettings(id),
);

class SpaceStorageSettingsPage extends HookConsumerWidget {
  const SpaceStorageSettingsPage({super.key, required this.spaceId, required this.company});

  final String spaceId;
  final bool company;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.t;
    final provider = _storageSettings(spaceId);
    final settings = ref.watch(provider);
    final choice = useState<SpaceStorageSettingsDtoModeEnum?>(null);
    final saving = useState(false);

    Future<void> save(SpaceStorageSettingsDtoModeEnum mode) async {
      if (saving.value) {
        return;
      }
      saving.value = true;
      var message = t.snphotos_space_billing_saved;
      try {
        await ref.read(sharedSpaceApiRepositoryProvider).setStorageMode(spaceId, mode);
        if (context.mounted) {
          final latest = await ref.refresh(provider.future);
          if (context.mounted) {
            choice.value = latest.mode;
          }
        }
      } on ApiException catch (error) {
        message = error.code == 409 ? t.snphotos_space_billing_conflict : t.snphotos_space_billing_error;
        if (context.mounted && [403, 404].contains(error.code)) {
          ref.invalidate(provider);
        }
      } catch (_) {
        message = t.snphotos_space_billing_error;
      } finally {
        if (context.mounted) {
          saving.value = false;
          ScaffoldMessenger.of(context)
            ..hideCurrentSnackBar()
            ..showSnackBar(SnackBar(content: Text(message)));
        }
      }
    }

    return Scaffold(
      appBar: AppBar(title: Text(t.snphotos_space_billing_title)),
      body: settings.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, _) => Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(t.errors.something_went_wrong),
              TextButton(onPressed: () => ref.invalidate(provider), child: Text(t.retry)),
            ],
          ),
        ),
        data: (data) {
          final mode = choice.value ?? data.mode;
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Text(
                t.snphotos_space_billing_used(size: formatBytes(data.usedBytes)),
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<SpaceStorageSettingsDtoModeEnum>(
                key: ValueKey(data.mode),
                initialValue: mode,
                decoration: InputDecoration(labelText: t.snphotos_space_billing_payer),
                items: [
                  DropdownMenuItem(
                    value: SpaceStorageSettingsDtoModeEnum.owner,
                    child: Text(t.snphotos_space_billing_owner),
                  ),
                  DropdownMenuItem(
                    value: SpaceStorageSettingsDtoModeEnum.contributor,
                    child: Text(t.snphotos_space_billing_contributor),
                  ),
                ],
                onChanged: saving.value ? null : (value) => choice.value = value,
              ),
              Text(t.snphotos_space_billing_recalculate),
              if (company) Text(t.snphotos_space_billing_company),
              if (data.unattributedBytes > 0)
                Text(t.snphotos_space_billing_unattributed(size: formatBytes(data.unattributedBytes))),
              Align(
                alignment: AlignmentDirectional.centerEnd,
                child: FilledButton(
                  onPressed: saving.value || mode == data.mode ? null : () => save(mode),
                  child: Text(t.save),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
