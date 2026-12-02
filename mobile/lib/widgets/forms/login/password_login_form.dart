import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:immich_mobile/generated/translations.g.dart';
import 'package:immich_ui/immich_ui.dart';

class PasswordLoginForm extends HookWidget {
  const PasswordLoginForm({
    super.key,
    required this.emailController,
    required this.passwordController,
    required this.onSubmit,
  });

  final TextEditingController emailController;
  final TextEditingController passwordController;
  final FutureOr<void> Function()? onSubmit;

  String? _validateEmail(String? email) {
    if (email == null || email == '') {
      return null;
    }
    if (email.endsWith(' ')) {
      return StaticTranslations.instance.login_form_err_trailing_whitespace;
    }
    if (email.startsWith(' ')) {
      return StaticTranslations.instance.login_form_err_leading_whitespace;
    }
    if (email.contains(' ') || !email.contains('@')) {
      return StaticTranslations.instance.login_form_err_invalid_email;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final passwordFocusNode = useFocusNode();
    return ImmichForm(
      onSubmit: onSubmit,
      submitText: context.t.login,
      submitIcon: Icons.login_rounded,
      builder: (context, form) => Column(
        spacing: ImmichSpacing.md,
        children: [
          ImmichEmailInput(
            controller: emailController,
            label: context.t.email,
            hintText: context.t.login_form_email_hint,
            validator: _validateEmail,
            keyboardAction: TextInputAction.next,
            onSubmit: (_) => passwordFocusNode.requestFocus(),
          ),
          ImmichPasswordInput(
            controller: passwordController,
            focusNode: passwordFocusNode,
            label: context.t.password,
            hintText: context.t.login_form_password_hint,
            keyboardAction: TextInputAction.go,
            onSubmit: (_) => form.submit(),
          ),
        ],
      ),
    );
  }
}
