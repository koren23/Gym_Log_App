import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../bootstrap.dart';
import '../../providers/accounts_providers.dart';
import '../../providers/auth_providers.dart';
import '../../providers/settings_providers.dart';
import '../../services/accounts/accounts_service.dart';
import '../../widgets/app_snack_bar.dart';

/// Google accounts on this phone. Each has its own data, so switching
/// account switches the data too. Removing one only hides it — add it back
/// and everything returns.
class AccountsScreen extends ConsumerStatefulWidget {
  const AccountsScreen({super.key});

  @override
  ConsumerState<AccountsScreen> createState() => _AccountsScreenState();
}

class _AccountsScreenState extends ConsumerState<AccountsScreen> {
  bool _busy = false;

  AccountsService get _accounts => ref.read(accountsServiceProvider);

  String _label(String email) => email.isEmpty ? 'This phone (no account)' : email;

  Future<void> _switchTo(String email) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Switch to ${_label(email)}?'),
        content: const Text(
          'The app shows that account\'s own workouts and settings. '
          'Nothing is lost — switch back any time.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Switch'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => _busy = true);
    final dbFile = await _accounts.activate(email);
    await ref.read(googleAuthServiceProvider).signOut();
    await AppBootstrap.restart(dbFile);
  }

  Future<void> _remove(String email) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Remove ${_label(email)}?'),
        content: const Text(
          'It disappears from this list but its data stays safe on the '
          'phone. Add the account again to get everything back.',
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
    final wasActive = _accounts.activeEmail == email;
    final next = await _accounts.remove(email);
    if (wasActive && next != null) {
      setState(() => _busy = true);
      await ref.read(googleAuthServiceProvider).signOut();
      await AppBootstrap.restart(_accounts.activeDbFile);
    } else if (mounted) {
      setState(() {});
    }
  }

  /// Which account the data already on the phone belongs to — asked once,
  /// the first time an account is added.
  Future<String?> _askWhoOwnsData(String? previous, String added) {
    return showDialog<String>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => SimpleDialog(
        title: const Text('Whose data is already on this phone?'),
        children: [
          if (previous != null && previous != added)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(ctx, 'previous'),
              child: Text(previous),
            ),
          SimpleDialogOption(
            onPressed: () => Navigator.pop(ctx, 'added'),
            child: Text(added),
          ),
          SimpleDialogOption(
            onPressed: () => Navigator.pop(ctx, 'neither'),
            child: const Text('Neither — start the new account empty'),
          ),
        ],
      ),
    );
  }

  Future<void> _add() async {
    final auth = ref.read(googleAuthServiceProvider);
    final previous = ref
        .read(authStateProvider)
        .account
        ?.email
        .trim()
        .toLowerCase() ??
        ref.read(appSettingsServiceProvider).lastSignedInEmail
            ?.trim()
            .toLowerCase();
    setState(() => _busy = true);
    String? added;
    try {
      await auth.signOut();
      await auth.signInInteractively();
      added = auth.currentAccount?.email.trim().toLowerCase();
    } catch (e) {
      if (mounted) {
        showAppSnackBar(context, 'Could not add the account: $e', isError: true);
      }
    }
    if (!mounted) return;
    if (added == null || added.isEmpty) {
      setState(() => _busy = false);
      return;
    }
    await ref.read(appSettingsServiceProvider).setLastSignedInEmail(added);

    if (!_accounts.hasAccounts) {
      final answer = await _askWhoOwnsData(previous, added);
      if (answer == null || !mounted) {
        setState(() => _busy = false);
        return;
      }
      if (answer == 'added') {
        await _accounts.adoptCurrentData(added);
        setState(() => _busy = false);
        return;
      }
      if (answer == 'previous') {
        await _accounts.adoptCurrentData(previous!);
        final dbFile = await _accounts.create(added);
        await AppBootstrap.restart(dbFile);
        return;
      }
      final dbFile = await _accounts.keepCurrentDataSeparate(added);
      await AppBootstrap.restart(dbFile);
      return;
    }

    final dbFile = await _accounts.create(added);
    await AppBootstrap.restart(dbFile);
  }

  @override
  Widget build(BuildContext context) {
    final accounts = _accounts.visible;
    final active = _accounts.activeEmail;
    final signedIn = ref.watch(authStateProvider).account?.email;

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
                      'Each account keeps its own workouts, plans and '
                      'settings on this phone. Two phones signed into the '
                      'same account share the same data.',
                    ),
                  ),
                  if (accounts.isEmpty)
                    ListTile(
                      leading: const Icon(Icons.check_circle),
                      title: Text(signedIn ?? 'This phone (no account)'),
                      subtitle: const Text('Current data'),
                    ),
                  for (final a in accounts)
                    ListTile(
                      leading: Icon(
                        a.email == active
                            ? Icons.check_circle
                            : Icons.circle_outlined,
                      ),
                      title: Text(_label(a.email)),
                      subtitle: Text(
                        a.email == active ? 'Active' : 'Tap to switch',
                      ),
                      onTap: a.email == active ? null : () => _switchTo(a.email),
                      trailing: IconButton(
                        tooltip: 'Remove',
                        icon: const Icon(Icons.remove_circle_outline),
                        onPressed: () => _remove(a.email),
                      ),
                    ),
                  ListTile(
                    leading: const Icon(Icons.person_add_alt_1),
                    title: const Text('Add account'),
                    subtitle: const Text('Pick a Google account to add'),
                    onTap: _add,
                  ),
                ],
              ),
      ),
    );
  }
}
