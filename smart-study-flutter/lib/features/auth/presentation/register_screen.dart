import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'auth_event.dart';
import 'auth_ui_state.dart';
import 'google_logo_icon.dart';
import 'register_view_model.dart';

/// Connected Register screen listening to [registerViewModelProvider].
class RegisterScreen extends ConsumerStatefulWidget {
  const RegisterScreen({
    required this.onNavigateToLogin,
    this.onGoogleLoginSuccess,
    super.key,
  });

  final ValueChanged<String?> onNavigateToLogin;
  final VoidCallback? onGoogleLoginSuccess;

  @override
  ConsumerState<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends ConsumerState<RegisterScreen> {
  StreamSubscription<AuthEvent>? _eventSubscription;

  @override
  void initState() {
    super.initState();
    _eventSubscription =
        ref.read(registerViewModelProvider.notifier).events.listen(_handleEvent);
  }

  @override
  void dispose() {
    _eventSubscription?.cancel();
    super.dispose();
  }

  void _handleEvent(AuthEvent event) {
    if (!mounted) return;

    switch (event) {
      case NavigateToLogin(:final prefilledEmail):
        if (prefilledEmail != null) {
          TextInput.finishAutofillContext();
        }
        widget.onNavigateToLogin(prefilledEmail);
      case ShowAuthMessage(:final message, :final isError):
        final colorScheme = Theme.of(context).colorScheme;
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(
              content: Text(message),
              backgroundColor: isError ? colorScheme.error : null,
            ),
          );
      case NavigateAfterLogin():
        widget.onGoogleLoginSuccess?.call();
      case NavigateToRegister():
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    final uiState = ref.watch(registerViewModelProvider);
    final vm = ref.read(registerViewModelProvider.notifier);

    return RegisterView(
      uiState: uiState,
      onFullNameChanged: vm.setFullName,
      onEmailChanged: vm.setEmail,
      onPasswordChanged: vm.setPassword,
      onConfirmPasswordChanged: vm.setConfirmPassword,
      onTogglePasswordVisibility: vm.togglePasswordVisibility,
      onToggleConfirmPasswordVisibility: vm.toggleConfirmPasswordVisibility,
      onSubmit: vm.submit,
      onGoogleSignIn: vm.submitGoogleSignIn,
      onLoginPressed: vm.onLoginPressed,
    );
  }
}

/// Stateless Register presentation widget (independently testable).
class RegisterView extends StatelessWidget {
  const RegisterView({
    required this.uiState,
    required this.onFullNameChanged,
    required this.onEmailChanged,
    required this.onPasswordChanged,
    required this.onConfirmPasswordChanged,
    required this.onTogglePasswordVisibility,
    required this.onToggleConfirmPasswordVisibility,
    required this.onSubmit,
    required this.onGoogleSignIn,
    required this.onLoginPressed,
    super.key,
  });

  final RegisterUiState uiState;
  final ValueChanged<String> onFullNameChanged;
  final ValueChanged<String> onEmailChanged;
  final ValueChanged<String> onPasswordChanged;
  final ValueChanged<String> onConfirmPasswordChanged;
  final VoidCallback onTogglePasswordVisibility;
  final VoidCallback onToggleConfirmPasswordVisibility;
  final VoidCallback onSubmit;
  final VoidCallback onGoogleSignIn;
  final VoidCallback onLoginPressed;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final textTheme = theme.textTheme;
    final viewInsets = MediaQuery.viewInsetsOf(context);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Tạo tài khoản'),
      ),
      resizeToAvoidBottomInset: true,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(16, 16, 16, 24 + viewInsets.bottom * 0.2),
          child: AutofillGroup(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Text(
                  'Bắt đầu cùng Smart Study',
                  style: textTheme.headlineMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: colorScheme.onSurface,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'Tạo tài khoản miễn phí để lưu giáo trình và theo dõi tiến độ học.',
                  style: textTheme.bodyMedium?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 24),
                if (uiState.generalError != null) ...<Widget>[
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: colorScheme.errorContainer,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Icon(
                          Icons.error_outline_rounded,
                          size: 20,
                          color: colorScheme.onErrorContainer,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            uiState.generalError!,
                            style: textTheme.bodyMedium?.copyWith(
                              color: colorScheme.onErrorContainer,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                ],
                TextField(
                  key: const ValueKey('register_fullname_field'),
                  enabled: !uiState.isBusy,
                  textInputAction: TextInputAction.next,
                  textCapitalization: TextCapitalization.words,
                  autofillHints: const <String>[AutofillHints.name],
                  onChanged: onFullNameChanged,
                  decoration: InputDecoration(
                    labelText: 'Họ và tên',
                    hintText: 'Nguyễn Văn A',
                    prefixIcon: const Icon(Icons.person_outline_rounded),
                    errorText: uiState.fullNameError,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                TextField(
                  key: const ValueKey('register_email_field'),
                  enabled: !uiState.isBusy,
                  keyboardType: TextInputType.emailAddress,
                  textInputAction: TextInputAction.next,
                  autofillHints: const <String>[AutofillHints.email],
                  onChanged: onEmailChanged,
                  decoration: InputDecoration(
                    labelText: 'Email',
                    hintText: 'sinhvien@example.com',
                    prefixIcon: const Icon(Icons.email_outlined),
                    errorText: uiState.emailError,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                TextField(
                  key: const ValueKey('register_password_field'),
                  enabled: !uiState.isBusy,
                  obscureText: uiState.obscurePassword,
                  enableInteractiveSelection: true,
                  textInputAction: TextInputAction.next,
                  autofillHints: const <String>[AutofillHints.newPassword],
                  onChanged: onPasswordChanged,
                  decoration: InputDecoration(
                    labelText: 'Mật khẩu',
                    helperText: 'Tối thiểu 6 ký tự',
                    prefixIcon: const Icon(Icons.lock_outline_rounded),
                    errorText: uiState.passwordError,
                    suffixIcon: IconButton(
                      tooltip: uiState.obscurePassword
                          ? 'Hiện mật khẩu'
                          : 'Ẩn mật khẩu',
                      constraints: const BoxConstraints(
                        minWidth: 48,
                        minHeight: 48,
                      ),
                      onPressed: onTogglePasswordVisibility,
                      icon: Icon(
                        uiState.obscurePassword
                            ? Icons.visibility_outlined
                            : Icons.visibility_off_outlined,
                      ),
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                TextField(
                  key: const ValueKey('register_confirm_password_field'),
                  enabled: !uiState.isBusy,
                  obscureText: uiState.obscureConfirmPassword,
                  enableInteractiveSelection: true,
                  textInputAction: TextInputAction.done,
                  autofillHints: const <String>[AutofillHints.newPassword],
                  onChanged: onConfirmPasswordChanged,
                  onSubmitted: (_) => onSubmit(),
                  decoration: InputDecoration(
                    labelText: 'Xác nhận mật khẩu',
                    prefixIcon: const Icon(Icons.lock_reset_rounded),
                    errorText: uiState.confirmPasswordError,
                    suffixIcon: IconButton(
                      tooltip: uiState.obscureConfirmPassword
                          ? 'Hiện mật khẩu xác nhận'
                          : 'Ẩn mật khẩu xác nhận',
                      constraints: const BoxConstraints(
                        minWidth: 48,
                        minHeight: 48,
                      ),
                      onPressed: onToggleConfirmPasswordVisibility,
                      icon: Icon(
                        uiState.obscureConfirmPassword
                            ? Icons.visibility_outlined
                            : Icons.visibility_off_outlined,
                      ),
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
                const SizedBox(height: 24),
                FilledButton(
                  key: const ValueKey('register_submit_button'),
                  onPressed: uiState.isBusy ? null : onSubmit,
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(48),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  child: uiState.isSubmitting
                      ? SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: colorScheme.onPrimary,
                          ),
                        )
                      : const Text('Đăng ký'),
                ),
                const SizedBox(height: 16),
                Row(
                  children: <Widget>[
                    Expanded(
                      child: Divider(color: colorScheme.outlineVariant),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      child: Text(
                        'hoặc',
                        style: textTheme.labelSmall?.copyWith(
                          color: colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                    Expanded(
                      child: Divider(color: colorScheme.outlineVariant),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                OutlinedButton.icon(
                  key: const ValueKey('register_google_button'),
                  onPressed: uiState.isBusy ? null : onGoogleSignIn,
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size.fromHeight(48),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    side: BorderSide(color: colorScheme.outlineVariant),
                  ),
                  icon: uiState.isGoogleSubmitting
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const GoogleLogoIcon(size: 20),
                  label: const Text('Tiếp tục với Google'),
                ),
                const SizedBox(height: 16),
                Wrap(
                  alignment: WrapAlignment.center,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: <Widget>[
                    Text(
                      'Đã có tài khoản?',
                      style: textTheme.bodyMedium?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                    TextButton(
                      key: const ValueKey('register_go_login_button'),
                      onPressed: uiState.isBusy ? null : onLoginPressed,
                      style: TextButton.styleFrom(
                        minimumSize: const Size(48, 48),
                      ),
                      child: const Text('Đăng nhập'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
