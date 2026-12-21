import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/common/session_controller.dart';
import 'auth_event.dart';
import 'auth_ui_state.dart';
import 'google_logo_icon.dart';
import 'login_view_model.dart';

/// Connected Login screen listening to [loginViewModelProvider] state and
/// one-shot events.
class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({
    required this.onNavigateToRegister,
    required this.onLoginSuccess,
    this.initialEmail,
    super.key,
  });

  final VoidCallback onNavigateToRegister;
  final VoidCallback onLoginSuccess;
  final String? initialEmail;

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  StreamSubscription<AuthEvent>? _eventSubscription;
  late final TextEditingController _emailController;
  final TextEditingController _passwordController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _emailController = TextEditingController(text: widget.initialEmail ?? '');

    if (widget.initialEmail != null && widget.initialEmail!.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        ref.read(loginViewModelProvider.notifier).setEmail(widget.initialEmail!);
      });
    }

    _eventSubscription =
        ref.read(loginViewModelProvider.notifier).events.listen(_handleEvent);
  }

  @override
  void dispose() {
    _eventSubscription?.cancel();
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  void _handleEvent(AuthEvent event) {
    if (!mounted) return;

    switch (event) {
      case NavigateToRegister():
        widget.onNavigateToRegister();
      case NavigateAfterLogin():
        TextInput.finishAutofillContext();
        widget.onLoginSuccess();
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
      case NavigateToLogin():
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    final uiState = ref.watch(loginViewModelProvider);
    final vm = ref.read(loginViewModelProvider.notifier);
    final terminationMessage =
        ref.watch(sessionControllerProvider).terminationMessage;

    if (terminationMessage != null && terminationMessage.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(SnackBar(content: Text(terminationMessage)));
        ref.read(sessionControllerProvider.notifier).clearTerminationMessage();
      });
    }

    return LoginView(
      uiState: uiState,
      emailController: _emailController,
      passwordController: _passwordController,
      onEmailChanged: vm.setEmail,
      onPasswordChanged: vm.setPassword,
      onTogglePasswordVisibility: vm.togglePasswordVisibility,
      onSubmit: vm.submit,
      onGoogleSignIn: vm.submitGoogleSignIn,
      onRegisterPressed: vm.onRegisterPressed,
    );
  }
}

/// Stateless Login presentation widget (independently testable).
class LoginView extends StatelessWidget {
  const LoginView({
    required this.uiState,
    required this.onEmailChanged,
    required this.onPasswordChanged,
    required this.onTogglePasswordVisibility,
    required this.onSubmit,
    required this.onGoogleSignIn,
    required this.onRegisterPressed,
    this.emailController,
    this.passwordController,
    super.key,
  });

  final LoginUiState uiState;
  final ValueChanged<String> onEmailChanged;
  final ValueChanged<String> onPasswordChanged;
  final VoidCallback onTogglePasswordVisibility;
  final VoidCallback onSubmit;
  final VoidCallback onGoogleSignIn;
  final VoidCallback onRegisterPressed;
  final TextEditingController? emailController;
  final TextEditingController? passwordController;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final textTheme = theme.textTheme;
    final viewInsets = MediaQuery.viewInsetsOf(context);

    return Scaffold(
      resizeToAvoidBottomInset: true,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(16, 24, 16, 24 + viewInsets.bottom * 0.2),
          child: AutofillGroup(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                const SizedBox(height: 16),
                Align(
                  alignment: Alignment.centerLeft,
                  child: Container(
                    width: 56,
                    height: 56,
                    decoration: BoxDecoration(
                      color: colorScheme.primaryContainer,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Icon(
                      Icons.school_rounded,
                      size: 32,
                      color: colorScheme.primary,
                    ),
                  ),
                ),
                const SizedBox(height: 24),
                Text(
                  'Chào mừng trở lại',
                  style: textTheme.headlineMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: colorScheme.onSurface,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'Đăng nhập để tiếp tục học cùng giáo trình của bạn.',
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
                  key: const ValueKey('login_email_field'),
                  controller: emailController,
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
                  key: const ValueKey('login_password_field'),
                  controller: passwordController,
                  enabled: !uiState.isBusy,
                  obscureText: uiState.obscurePassword,
                  enableInteractiveSelection: true,
                  textInputAction: TextInputAction.done,
                  autofillHints: const <String>[AutofillHints.password],
                  onChanged: onPasswordChanged,
                  onSubmitted: (_) => onSubmit(),
                  decoration: InputDecoration(
                    labelText: 'Mật khẩu',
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
                const SizedBox(height: 24),
                FilledButton(
                  key: const ValueKey('login_submit_button'),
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
                      : const Text('Đăng nhập'),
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
                  key: const ValueKey('login_google_button'),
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
                      'Chưa có tài khoản?',
                      style: textTheme.bodyMedium?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                    TextButton(
                      key: const ValueKey('login_go_register_button'),
                      onPressed: uiState.isBusy ? null : onRegisterPressed,
                      style: TextButton.styleFrom(
                        minimumSize: const Size(48, 48),
                      ),
                      child: const Text('Đăng ký'),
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
