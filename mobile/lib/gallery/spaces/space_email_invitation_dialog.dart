import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:immich_mobile/generated/translations.g.dart';
import 'package:openapi/api.dart';

class SpaceEmailInvitationDialog extends HookWidget {
  const SpaceEmailInvitationDialog({super.key, this.onInvite, this.onCreateLink, required this.roles});

  final Future<void> Function(String email, SpaceEmailInvitationDtoRoleEnum? role)? onInvite;
  final Future<String> Function(String email, SpaceEmailInvitationDtoRoleEnum? role)? onCreateLink;
  final List<SpaceEmailInvitationDtoRoleEnum> roles;

  @override
  Widget build(BuildContext context) {
    final controller = useTextEditingController();
    useListenable(controller);
    final sending = useState(false);
    final error = useState<String?>(null);
    final sendMail = useState(onInvite != null);
    final link = useState<String?>(null);
    final role = useState(
      roles.contains(SpaceEmailInvitationDtoRoleEnum.contributor)
          ? SpaceEmailInvitationDtoRoleEnum.contributor
          : roles.firstOrNull,
    );
    String label(SpaceEmailInvitationDtoRoleEnum role) => switch (role) {
      SpaceEmailInvitationDtoRoleEnum.viewer => context.t.view,
      SpaceEmailInvitationDtoRoleEnum.contributor => context.t.add,
      SpaceEmailInvitationDtoRoleEnum.editor => context.t.edit,
      SpaceEmailInvitationDtoRoleEnum.spaceAdmin => context.t.snphotos_role_space_admin,
    };

    Future<void> send() async {
      if (sending.value) {
        return;
      }
      final email = controller.text.trim();
      if (!RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(email)) {
        error.value = context.t.login_form_err_invalid_email;
        return;
      }
      sending.value = true;
      error.value = null;
      try {
        if (sendMail.value) {
          await onInvite!(email, role.value);
          if (context.mounted) {
            Navigator.of(context).pop(true);
          }
        } else {
          final url = await onCreateLink!(email, role.value);
          if (context.mounted) {
            link.value = url;
            sending.value = false;
          }
        }
      } catch (e) {
        if (context.mounted) {
          error.value = e is ApiException && e.code == 400
              ? context.t.snphotos_space_email_recipient_error
              : sendMail.value
              ? context.t.snphotos_space_email_send_error
              : context.t.snphotos_named_invitation_error;
          sending.value = false;
        }
      }
    }

    return PopScope(
      canPop: !sending.value,
      child: AlertDialog(
        scrollable: true,
        title: Text(context.t.spaces_add_member),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (link.value != null) ...[
              Text(context.t.snphotos_named_invitation_ready(email: controller.text.trim())),
              SelectableText(link.value!),
            ] else ...[
              if (onInvite != null && onCreateLink != null)
                DropdownButtonFormField<bool>(
                  initialValue: sendMail.value,
                  decoration: InputDecoration(labelText: context.t.snphotos_invite_delivery),
                  items: [
                    DropdownMenuItem(value: true, child: Text(context.t.email)),
                    DropdownMenuItem(value: false, child: Text(context.t.link)),
                  ],
                  onChanged: sending.value ? null : (value) => sendMail.value = value ?? true,
                ),
              TextField(
                autofocus: true,
                controller: controller,
                enabled: !sending.value,
                autofillHints: const [AutofillHints.email],
                keyboardType: TextInputType.emailAddress,
                textInputAction: TextInputAction.send,
                autocorrect: false,
                maxLength: 254,
                decoration: InputDecoration(
                  labelText: context.t.email,
                  errorText: error.value,
                  errorMaxLines: 3,
                  counterText: '',
                ),
                onChanged: (_) => error.value = null,
                onSubmitted: (_) => send(),
              ),
              const SizedBox(height: 12),
              if (roles.isNotEmpty)
                DropdownButtonFormField<SpaceEmailInvitationDtoRoleEnum>(
                  initialValue: role.value,
                  decoration: InputDecoration(labelText: context.t.role),
                  items: [for (final item in roles) DropdownMenuItem(value: item, child: Text(label(item)))],
                  onChanged: sending.value ? null : (value) => role.value = value,
                ),
              Text(context.t.snphotos_named_invitation_help),
            ],
          ],
        ),
        actions: [
          TextButton(
            onPressed: sending.value ? null : () => Navigator.of(context).pop(),
            child: Text(link.value == null ? context.t.cancel : context.t.done),
          ),
          if (link.value != null)
            FilledButton(
              onPressed: () async {
                await Clipboard.setData(ClipboardData(text: link.value!));
                if (context.mounted) {
                  Navigator.of(context).pop();
                }
              },
              child: Text(context.t.copy_to_clipboard),
            )
          else
            FilledButton(
              onPressed: sending.value || controller.text.trim().isEmpty ? null : send,
              child: Text(
                sendMail.value ? context.t.snphotos_space_email_send : context.t.snphotos_named_invitation_create,
              ),
            ),
        ],
      ),
    );
  }
}
