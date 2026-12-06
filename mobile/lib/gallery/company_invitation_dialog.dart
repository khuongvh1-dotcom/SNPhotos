import 'package:flutter/material.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:immich_mobile/generated/translations.g.dart';
import 'package:openapi/api.dart';

class CompanyInvitationDialog extends HookWidget {
  const CompanyInvitationDialog({super.key, required this.send, this.email});
  final Future<void> Function(String) send;
  final String? email;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final address = useTextEditingController(text: email);
    useListenable(address);
    final valid = RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(address.text.trim());
    final submitting = useState(false);
    final error = useState<String?>(null);
    Future<void> submit() async {
      if (submitting.value || !valid) {
        return;
      }
      submitting.value = true;
      error.value = null;
      try {
        await send(address.text.trim());
        if (context.mounted) {
          Navigator.pop(context, true);
        }
      } catch (e) {
        if (context.mounted) {
          error.value = switch (e) {
            ApiException(code: 503) => t.snphotos_org_invite_mail_unavailable,
            ApiException(code: 409) => t.snphotos_org_invite_already_member,
            _ => t.snphotos_org_invite_failed,
          };
          submitting.value = false;
        }
      }
    }

    return PopScope(
      canPop: !submitting.value,
      child: AlertDialog(
        scrollable: true,
        title: Text(email == null ? t.snphotos_invite_staff : t.snphotos_org_invite_resend),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              controller: address,
              autofocus: email == null,
              readOnly: email != null,
              enabled: !submitting.value,
              autofillHints: const [AutofillHints.email],
              keyboardType: TextInputType.emailAddress,
              textInputAction: TextInputAction.send,
              onSubmitted: (_) => submit(),
              autocorrect: false,
              maxLength: 254,
              decoration: InputDecoration(labelText: t.email),
            ),
            Text(t.snphotos_org_invite_help),
            if (error.value != null) Text(error.value!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
          ],
        ),
        actions: [
          TextButton(onPressed: submitting.value ? null : () => Navigator.pop(context), child: Text(t.cancel)),
          FilledButton(onPressed: !valid || submitting.value ? null : submit, child: Text(t.snphotos_org_invite_send)),
        ],
      ),
    );
  }
}
