import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:ta3dia/l10n/app_localizations.dart';
import 'package:ta3dia/screens/register_screen.dart';
import 'package:ta3dia/services/auth_services.dart';
import 'package:ta3dia/services/build_info.dart';
import 'package:ta3dia/widgets/google_logo.dart';
import 'package:ta3dia/widgets/taadia_background.dart';

class LoginScreen extends StatefulWidget {
  final FirebaseAnalytics analytics = FirebaseAnalytics.instance;

  @override
  _LoginScreenState createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _obscurePassword = true;
  BuildInfo _buildInfo = const BuildInfo();

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _signIn() async {
    if (_formKey.currentState!.validate()) {
      widget.analytics.logEvent(
        name: 'sign_in_attempt',
        parameters: {
          'method': 'email_password',
          'email': _emailController.text.trim(),
        },
      );
      final authService = Provider.of<AuthService>(context, listen: false);
      await authService.signIn(
        email: _emailController.text.trim(),
        password: _passwordController.text,
      );
    }
  }

  Future<void> _signInWithGoogle() async {
    widget.analytics.logEvent(
      name: 'sign_in_attempt',
      parameters: {'method': 'google'},
    );
    final authService = Provider.of<AuthService>(context, listen: false);
    final success = await authService.signInWithGoogle();
    if (!success && mounted) {
      final l = AppLocalizations.of(context)!;
      // Prefer the raw exception: the localized string is the same for a
      // missing OAuth client, a rejected signature and a network drop, so it
      // is useless for working out which one just happened.
      final detail = authService.errorDetail ?? authService.errorMessage;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            authService.localizedError(l) ?? detail ?? l.googleSignInFailed,
          ),
          backgroundColor: Colors.red,
          duration: const Duration(seconds: 6),
          action:
              (detail != null && authService.errorCode != 'sign-in-canceled')
              ? SnackBarAction(
                  label: 'Details',
                  onPressed: () {
                    ScaffoldMessenger.of(
                      context,
                    ).showSnackBar(SnackBar(content: Text(detail)));
                  },
                )
              : null,
        ),
      );
    }
  }

  /// The localized sign-in strings are deliberately vague: the same text covers
  /// a rejected signing certificate, a disabled provider and a dropped network,
  /// so they cannot be used to tell those apart. The raw PlatformException
  /// behind them can, but it was only reachable through a transient snackbar
  /// action that is easy to miss and disappears on its own. This panel keeps
  /// the raw code and detail on screen for as long as the failure stands.
  /// Self-contained text for a sign-in failure: the internal code plus the raw
  /// Play services exception, the language the app was running in, the platform
  /// and the time. Copying this is enough to tell an unregistered signing
  /// certificate apart from a disabled provider or a dropped network.
  String _signInReport(String code, String detail) {
    final buffer = StringBuffer()
      ..writeln('Taadia sign-in report')
      ..writeln('code: $code')
      ..writeln('locale: ${Localizations.localeOf(context).languageCode}')
      ..writeln('platform: ${Theme.of(context).platform.name}')
      ..writeln('time: ${DateTime.now().toIso8601String()}');
    for (final line in _buildInfo.toReportLines()) {
      buffer.writeln(line);
    }
    buffer.write('detail: $detail');
    return buffer.toString();
  }

  Widget _buildSignInDiagnostics(ColorScheme cs) {
    return Consumer<AuthService>(
      builder: (context, authService, child) {
        final code = authService.errorCode;
        final detail = authService.errorDetail;
        if (code == null || code.isEmpty || detail == null || detail.isEmpty) {
          return const SizedBox.shrink();
        }
        final l = AppLocalizations.of(context)!;
        return Padding(
          padding: const EdgeInsets.only(top: 10),
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: cs.errorContainer,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: cs.error),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'sign-in failed: $code',
                  style: TextStyle(
                    color: cs.onErrorContainer,
                    fontWeight: FontWeight.bold,
                    fontSize: 12,
                  ),
                ),
                SizedBox(height: 2),
                Text(
                  'v${_buildInfo.versionName ?? '?'} '
                  '(${_buildInfo.versionCode ?? '?'}) '
                  '· ${_buildInfo.signerSha1 ?? '?'}',
                  style: TextStyle(
                    color: cs.onErrorContainer,
                    fontSize: 10,
                    fontFamily: 'monospace',
                  ),
                ),
                SizedBox(height: 4),
                SelectableText(
                  detail,
                  style: TextStyle(
                    color: cs.onErrorContainer,
                    fontSize: 11,
                    fontFamily: 'monospace',
                    height: 1.3,
                  ),
                ),
                Align(
                  alignment: AlignmentDirectional.centerEnd,
                  child: TextButton.icon(
                    onPressed: () async {
                      await Clipboard.setData(
                        ClipboardData(text: _signInReport(code, detail)),
                      );
                      if (!context.mounted) {
                        return;
                      }
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text(l.copied)),
                      );
                    },
                    icon: const Icon(Icons.copy, size: 16),
                    label: Text(l.copy),
                    style: TextButton.styleFrom(
                      foregroundColor: cs.onErrorContainer,
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      visualDensity: VisualDensity.compact,
                      textStyle: const TextStyle(fontSize: 12),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _signInAnonymously() async {
    widget.analytics.logEvent(
      name: 'sign_in_attempt',
      parameters: {'method': 'anonymous'},
    );
    final l = AppLocalizations.of(context)!;

    final nameController = TextEditingController();
    final name = await showDialog<String>(
      context: context,
      barrierDismissible: false,
      useRootNavigator: false,
      builder: (ctx) {
        final dlgCs = Theme.of(ctx).colorScheme;
        String? errorText;
        return StatefulBuilder(
          builder: (context, setDlgState) {
            return AlertDialog(
              title: Text(l.welcomeGuest),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    l.enterNameDesc,
                    style: TextStyle(
                      color: dlgCs.onSurfaceVariant,
                      fontSize: 14,
                    ),
                  ),
                  SizedBox(height: 16),
                  TextField(
                    controller: nameController,
                    autofocus: true,
                    decoration: InputDecoration(
                      labelText: l.yourName,
                      errorText: errorText,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                      filled: true,
                      fillColor: dlgCs.surfaceContainerHighest,
                    ),
                    textCapitalization: TextCapitalization.words,
                    onSubmitted: (v) {
                      final trimmed = v.trim();
                      if (trimmed.isEmpty) {
                        setDlgState(() => errorText = l.enterYourName);
                      } else {
                        Navigator.pop(ctx, trimmed);
                      }
                    },
                  ),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: Text(l.cancel),
                ),
                ElevatedButton(
                  onPressed: () {
                    final trimmed = nameController.text.trim();
                    if (trimmed.isEmpty) {
                      setDlgState(() => errorText = l.enterYourName);
                    } else {
                      Navigator.pop(ctx, trimmed);
                    }
                  },
                  child: Text(l.continueLabel),
                ),
              ],
            );
          },
        );
      },
    );

    if (name == null || name.trim().isEmpty || !mounted) return;

    widget.analytics.setUserProperty(name: 'guest_name', value: name.trim());
    final authService = Provider.of<AuthService>(context, listen: false);
    await authService.signInAnonymously(displayName: name.trim());
  }

  void _resetPassword() {
    final l = AppLocalizations.of(context)!;
    final emailRegex = RegExp(r'^[\w-\.]+@([\w-]+\.)+[\w-]{2,4}$');
    showDialog(
      context: context,
      builder: (ctx) {
        String? emailError;
        bool sending = false;
        return StatefulBuilder(
          builder: (context, setDialogState) {
            final dlgCs = Theme.of(context).colorScheme;
            final resetController = TextEditingController();
            return AlertDialog(
              title: Text(l.resetPassword),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    l.resetPasswordDesc,
                    style: TextStyle(
                      color: dlgCs.onSurfaceVariant,
                      fontSize: 14,
                    ),
                  ),
                  SizedBox(height: 16),
                  TextField(
                    controller: resetController,
                    keyboardType: TextInputType.emailAddress,
                    decoration: InputDecoration(
                      labelText: l.email,
                      errorText: emailError,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                      filled: true,
                      fillColor: dlgCs.surfaceContainerHighest,
                    ),
                  ),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: sending ? null : () => Navigator.pop(ctx),
                  child: Text(l.cancel),
                ),
                ElevatedButton(
                  onPressed: sending
                      ? null
                      : () async {
                          final email = resetController.text.trim();
                          if (email.isEmpty || !emailRegex.hasMatch(email)) {
                            setDialogState(() => emailError = l.invalidEmail);
                            return;
                          }
                          setDialogState(() {
                            emailError = null;
                            sending = true;
                          });
                          final authService = Provider.of<AuthService>(
                            this.context,
                            listen: false,
                          );
                          authService.clearError();
                          final navigator = Navigator.of(ctx);
                          final messenger = ScaffoldMessenger.of(this.context);
                          final success = await authService.resetPassword(
                            email,
                          );
                          if (mounted) {
                            navigator.pop();
                            messenger.showSnackBar(
                              SnackBar(
                                content: Text(
                                  success
                                      ? l.resetLinkSent(email)
                                      : authService.errorMessage ??
                                            l.failedToSendReset,
                                ),
                                backgroundColor: success
                                    ? Colors.green
                                    : Colors.red,
                              ),
                            );
                          }
                        },
                  child: sending
                      ? SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : Text(l.sendResetLink),
                ),
              ],
            );
          },
        );
      },
    );
  }

  @override
  void initState() {
    super.initState();
    BuildInfo.load().then((info) {
      if (mounted) setState(() => _buildInfo = info);
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      widget.analytics.logScreenView(screenName: 'login_screen');
    });
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final cs = Theme.of(context).colorScheme;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) async {
        if (!didPop) {
          final exit = await showDialog<bool>(
            context: context,
            builder: (ctx) => AlertDialog(
              title: Text(l.appName),
              content: Text(l.exitConfirm),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx, false),
                  child: Text(l.cancel),
                ),
                TextButton(
                  onPressed: () => Navigator.pop(ctx, true),
                  child: Text(l.exit, style: TextStyle(color: Colors.red)),
                ),
              ],
            ),
          );
          if (exit == true) {
            SystemNavigator.pop();
          }
        }
      },
      child: Scaffold(
        body: TaadiaBackground(
          child: SafeArea(
            child: Stack(
              children: [
                SingleChildScrollView(
                  padding: EdgeInsets.symmetric(horizontal: 24),
                  child: Column(
                    children: [
                      SizedBox(height: 48),
                      Transform.scale(
                        scale: 1.3,
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(20),
                          child: Image.asset(
                            'assets/images/app logo.png',
                            height: 100,
                            fit: BoxFit.contain,
                          ),
                        ),
                      ),
                      SizedBox(height: 12),
                      TaadiaHeader(
                        title: l.appName,
                        subtitle: l.signUpSubtitle,
                      ),
                      SizedBox(height: 32),
                      TaadiaFormCard(
                        child: Form(
                          key: _formKey,
                          child: Column(
                            children: [
                              TextFormField(
                                controller: _emailController,
                                keyboardType: TextInputType.emailAddress,
                                decoration: InputDecoration(
                                  labelText: l.email,
                                  prefixIcon: Icon(Icons.email_outlined),
                                  border: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                ),
                                validator: (v) {
                                  if (v == null || v.isEmpty)
                                    return l.enterEmail;
                                  if (!RegExp(
                                    r'^[\w-\.]+@([\w-]+\.)+[\w-]{2,4}$',
                                  ).hasMatch(v))
                                    return l.invalidEmail;
                                  return null;
                                },
                              ),
                              SizedBox(height: 14),
                              TextFormField(
                                controller: _passwordController,
                                obscureText: _obscurePassword,
                                decoration: InputDecoration(
                                  labelText: l.password,
                                  prefixIcon: Icon(Icons.lock_outlined),
                                  suffixIcon: IconButton(
                                    icon: Icon(
                                      _obscurePassword
                                          ? Icons.visibility
                                          : Icons.visibility_off,
                                    ),
                                    onPressed: () => setState(
                                      () =>
                                          _obscurePassword = !_obscurePassword,
                                    ),
                                  ),
                                  border: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                ),
                                validator: (v) {
                                  if (v == null || v.isEmpty)
                                    return l.enterPassword;
                                  return null;
                                },
                              ),
                              SizedBox(height: 4),
                              Align(
                                alignment: Alignment.centerRight,
                                child: TextButton(
                                  onPressed: _resetPassword,
                                  child: Text(
                                    l.forgotPassword,
                                    style: TextStyle(
                                      color: cs.primary,
                                      fontSize: 13,
                                    ),
                                  ),
                                ),
                              ),
                              SizedBox(height: 4),
                              Consumer<AuthService>(
                                builder: (context, authService, child) {
                                  final errMsg =
                                      authService.localizedError(l) ??
                                      authService.errorMessage;
                                  return Column(
                                    children: [
                                      SizedBox(
                                        width: double.infinity,
                                        child: ElevatedButton(
                                          style: ElevatedButton.styleFrom(
                                            padding: EdgeInsets.symmetric(
                                              horizontal: 32,
                                              vertical: 16,
                                            ),
                                          ),
                                          onPressed: authService.isLoading
                                              ? null
                                              : _signIn,
                                          child: authService.isLoading
                                              ? Center(
                                                  child: SizedBox(
                                                    width: 24,
                                                    height: 24,
                                                    child:
                                                        CircularProgressIndicator(
                                                          color: Colors.white,
                                                          strokeWidth: 2.5,
                                                        ),
                                                  ),
                                                )
                                              : Text(
                                                  l.signIn,
                                                  style: TextStyle(
                                                    fontSize: 16,
                                                  ),
                                                ),
                                        ),
                                      ),
                                      if (errMsg != null)
                                        Padding(
                                          padding: EdgeInsets.only(top: 10),
                                          child: Text(
                                            errMsg,
                                            style: TextStyle(
                                              color: cs.error,
                                              fontSize: 13,
                                            ),
                                            textAlign: TextAlign.center,
                                          ),
                                        ),
                                    ],
                                  );
                                },
                              ),
                            ],
                          ),
                        ),
                      ),
                      SizedBox(height: 20),
                      Row(
                        children: [
                          Expanded(child: Divider()),
                          Padding(
                            padding: EdgeInsets.symmetric(horizontal: 16),
                            child: Text(
                              l.orContinueWith,
                              style: TextStyle(
                                color: cs.onSurfaceVariant,
                                fontSize: 13,
                              ),
                            ),
                          ),
                          Expanded(child: Divider()),
                        ],
                      ),
                      SizedBox(height: 20),
                      _buildGoogleButton(onTap: _signInWithGoogle, cs: cs),
                      _buildSignInDiagnostics(cs),
                      SizedBox(height: 10),
                      _buildSocialButton(
                        icon: Icons.person_outline,
                        label: l.continueAsGuest,
                        color: cs.onSurfaceVariant,
                        onTap: _signInAnonymously,
                        cs: cs,
                      ),
                      SizedBox(height: 24),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            l.dontHaveAccount + ' ',
                            style: TextStyle(color: cs.onSurfaceVariant),
                          ),
                          TextButton(
                            onPressed: () {
                              widget.analytics.logEvent(
                                name: 'navigate_to_register',
                              );
                              Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => RegisterScreen(),
                                ),
                              );
                            },
                            child: Text(
                              l.signUp,
                              style: TextStyle(fontWeight: FontWeight.bold),
                            ),
                          ),
                        ],
                      ),
                      SizedBox(height: 24),
                    ],
                  ),
                ),
                // Language and theme toggles moved to Settings page
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSocialButton({
    required IconData icon,
    required String label,
    required Color color,
    required VoidCallback onTap,
    required ColorScheme cs,
  }) {
    return SizedBox(
      width: double.infinity,
      height: 48,
      child: OutlinedButton.icon(
        onPressed: onTap,
        icon: Icon(icon, color: color),
        label: Text(label, style: TextStyle(color: cs.onSurface)),
        style: OutlinedButton.styleFrom(
          side: BorderSide(color: cs.outlineVariant),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      ),
    );
  }

  Widget _buildGoogleButton({
    required VoidCallback onTap,
    required ColorScheme cs,
  }) {
    return SizedBox(
      width: double.infinity,
      height: 48,
      child: OutlinedButton(
        onPressed: onTap,
        style: OutlinedButton.styleFrom(
          side: BorderSide(color: cs.outlineVariant),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          backgroundColor: cs.surface,
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            GoogleLogo(),
            SizedBox(width: 12),
            Text('Google', style: TextStyle(color: cs.onSurface)),
          ],
        ),
      ),
    );
  }
}
