import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../providers/accounts_providers.dart';
import '../../providers/auth_providers.dart';
import '../../providers/settings_providers.dart';
import '../../services/accounts/accounts_service.dart';
import '../../widgets/app_snack_bar.dart';

/// Saved Google accounts on this phone, each with its own sheet and data.
/// Tap one to switch: Google asks which account to use, and the app then
/// opens the sheet and data saved for it.
class AccountsScreen extends ConsumerStatefulWidget {
  const AccountsScreen({super.key});

  @override
  ConsumerState<AccountsScreen> createState() => _AccountsScreenState();
}

class _AccountsScreenState extends ConsumerState<AccountsScreen> {
  bool _busy = false;

  String _label(String email) =>
      email.isEmpty ? 'This phone (no account)' : email;

  String _sheet(AccountEntry a, bool active) {
    final url = active
        ? ref.read(appSettingsServiceProvider).spreadsheetUrl
        : a.saved['spreadsheet_url'] as String?;
    return url == null || url.isEmpty ? 'No sheet connected yet' : url;
  }

  /// Opens Google's account picker. Whichever account is chosen becomes the
  /// active one, with its own saved sheet and data (see `_RootScreen`).
  Future<void> _signInPicker() async {
    setState(() => _busy = true);
    try {
      final auth = ref.read(googleAuthServiceProvider);
      await auth.signOut();
      await ref.read(authStateProvider.notifier).signInInteractively();
    } catch (e) {
      if (mounted) {
        showAppSnackBar(context, 'Could not sign in: $e', isError: true);
      }
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _remove(AccountEntry a) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Remove ${_label(a.email)}?'),
        content: const Text(
          'It leaves this list, but its data stays on the phone and on its '
          'sheet. Sign in with it again to get everything back.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    await ref.read(accountsServiceProvider).remove(a.email);
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final accounts = ref.watch(accountsServiceProvider);
    final active = accounts.activeEmail;
    final list = accounts.visible;

    return Scaffold(
      appBar: AppBar(title: const Text('Accounts')),
      body: SafeArea(
        top: false,
        child: _busy
            ? const Center(child: CircularProgressIndicator())
            : ListView(
                children: [
                  const Padding(
                    padding: EdgeInsets.all(16),
                    child: Text(
                      'Each Google account keeps its own sheet and data. '
                      'Switch by picking the account: the app opens the '
                      'sheet saved for it.',
                    ),
                  ),
                  for (final a in list)
                    ListTile(
                      leading: Icon(
                        a.email == active
                            ? Icons.check_circle
                            : Icons.swap_horiz,
                      ),
                      title: Text(_label(a.email)),
                      subtitle: Text(
                        '${a.email == active ? 'Active · ' : ''}'
                        '${_sheet(a, a.email == active)}',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      onTap: a.email == active || a.email.isEmpty
                          ? null
                          : _signInPicker,
                      trailing: a.email == active
                          ? null
                          : IconButton(
                              tooltip: 'Remove',
                              icon: const Icon(Icons.remove_circle_outline),
                              onPressed: () => _remove(a),
                            ),
                    ),
                  ListTile(
                    leading: const Icon(Icons.person_add_alt_1),
                    title: const Text('Switch or add account'),
                    subtitle: const Text('Pick a Google account'),
                    onTap: _signInPicker,
                  ),
                ],
              ),
      ),
    );
  }
}
