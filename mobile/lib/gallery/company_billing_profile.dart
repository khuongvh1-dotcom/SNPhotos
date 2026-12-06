import 'package:flutter/material.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:immich_mobile/gallery/company_providers.dart';
import 'package:immich_mobile/generated/translations.g.dart';
import 'package:immich_mobile/providers/api.provider.dart';
import 'package:openapi/api.dart';

class CompanyBillingProfileTile extends ConsumerWidget {
  const CompanyBillingProfileTile({super.key, required this.companyId});
  final String companyId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final provider = companyManagementProvider(companyId);
    final profile = ref.watch(provider).valueOrNull?.billingProfile.orElse(null);
    if (profile == null) {
      return const SizedBox.shrink();
    }
    return ListTile(
      leading: const Icon(Icons.receipt_long_outlined),
      title: Text(context.t.snphotos_billing_profile),
      subtitle: profile.legalName.isEmpty ? null : Text(profile.legalName),
      trailing: const Icon(Icons.edit_outlined),
      onTap: () async {
        final api = ref.read(apiServiceProvider).usersApi;
        final saved = await showDialog<bool>(
          context: context,
          barrierDismissible: false,
          builder: (_) =>
              _BillingDialog(profile: profile, onSave: (value) => api.updateCompanyBillingProfile(companyId, value)),
        );
        if (context.mounted && saved == true) {
          ref.invalidate(provider);
        }
      },
    );
  }
}

class _BillingDialog extends HookWidget {
  const _BillingDialog({required this.profile, required this.onSave});
  final CompanyBillingProfileDto profile;
  final Future<void> Function(CompanyBillingProfileDto) onSave;

  @override
  Widget build(BuildContext context) {
    final name = useTextEditingController(text: profile.legalName);
    final tax = useTextEditingController(text: profile.taxId);
    final address = useTextEditingController(text: profile.billingAddress);
    final email = useTextEditingController(text: profile.billingEmail);
    final form = useMemoized(GlobalKey<FormState>.new);
    final saving = useState(false);
    final failed = useState(false);
    final changed = useState(false);
    final t = context.t;

    CompanyBillingProfileDto values() => CompanyBillingProfileDto(
      legalName: name.text.trim(),
      taxId: tax.text.trim(),
      billingAddress: address.text.trim(),
      billingEmail: email.text.trim(),
    );

    Future<void> save() async {
      if (saving.value || form.currentState?.validate() != true) {
        return;
      }
      saving.value = true;
      failed.value = false;
      try {
        await onSave(values());
        if (context.mounted) {
          Navigator.of(context).pop(true);
        }
      } catch (_) {
        if (context.mounted) {
          saving.value = false;
          failed.value = true;
        }
      }
    }

    return PopScope(
      canPop: !saving.value,
      child: AlertDialog(
        title: Text(t.snphotos_billing_profile),
        scrollable: true,
        content: Form(
          key: form,
          onChanged: () {
            changed.value = values() != profile;
            failed.value = false;
          },
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                controller: name,
                maxLength: 250,
                enabled: !saving.value,
                decoration: InputDecoration(labelText: t.snphotos_legal_name),
                textInputAction: TextInputAction.next,
              ),
              TextFormField(
                controller: tax,
                maxLength: 64,
                enabled: !saving.value,
                decoration: InputDecoration(labelText: t.snphotos_tax_id),
                textInputAction: TextInputAction.next,
              ),
              TextFormField(
                controller: address,
                maxLength: 1000,
                enabled: !saving.value,
                decoration: InputDecoration(labelText: t.snphotos_billing_address),
                keyboardType: TextInputType.streetAddress,
                maxLines: 2,
              ),
              TextFormField(
                controller: email,
                maxLength: 254,
                enabled: !saving.value,
                decoration: InputDecoration(labelText: t.snphotos_billing_email),
                keyboardType: TextInputType.emailAddress,
                autocorrect: false,
                validator: (raw) {
                  final value = raw?.trim() ?? '';
                  return value.isEmpty || RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(value)
                      ? null
                      : t.login_form_err_invalid_email;
                },
              ),
              if (failed.value)
                Text(t.snphotos_billing_save_error, style: TextStyle(color: Theme.of(context).colorScheme.error)),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: saving.value ? null : () => Navigator.pop(context), child: Text(t.cancel)),
          FilledButton(onPressed: saving.value || !changed.value ? null : save, child: Text(t.save)),
        ],
      ),
    );
  }
}
