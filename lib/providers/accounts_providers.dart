import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../services/accounts/accounts_service.dart';

/// Overridden in `bootstrap.dart` with the phone's saved account list.
final accountsServiceProvider = Provider<AccountsService>(
  (ref) =>
      throw UnimplementedError('accountsServiceProvider must be overridden'),
);
