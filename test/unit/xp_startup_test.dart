import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gym_tracker/models/body_weight_entry.dart';
import 'package:gym_tracker/models/year_sheet_data.dart';
import 'package:gym_tracker/providers/local_history_providers.dart';
import 'package:gym_tracker/providers/settings_providers.dart';
import 'package:gym_tracker/providers/xp_providers.dart';
import 'package:gym_tracker/services/settings/app_settings_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _NoVisits extends LocalVisitsNotifier {
  @override
  Future<List<MetaRow>> build() async => const [];
}

class _SlowBodyWeight extends LocalBodyWeightNotifier {
  _SlowBodyWeight(this.loaded);
  final Completer<List<BodyWeightEntry>> loaded;

  @override
  Future<List<BodyWeightEntry>> build() => loaded.future;
}

void main() {
  // A partial XP total at startup looked like a demotion followed by a
  // promotion, notifying on every app open.
  test('XP is not published until every input has loaded', () async {
    SharedPreferences.setMockInitialValues({});
    final settings = AppSettingsService(await SharedPreferences.getInstance());
    final bodyWeight = Completer<List<BodyWeightEntry>>();
    final container = ProviderContainer(
      overrides: [
        appSettingsServiceProvider.overrideWithValue(settings),
        localVisitsProvider.overrideWith(_NoVisits.new),
        localBodyWeightProvider.overrideWith(
          () => _SlowBodyWeight(bodyWeight),
        ),
      ],
    );
    addTearDown(container.dispose);
    final seen = <int>[];
    container.listen(xpProvider, (_, next) {
      if (next != null) seen.add(next.xp);
    }, fireImmediately: true);

    await container.read(localVisitsProvider.future);
    await Future<void>.delayed(Duration.zero);
    expect(container.read(xpProvider), isNull);

    bodyWeight.complete(const []);
    await container.read(localBodyWeightProvider.future);
    await Future<void>.delayed(Duration.zero);
    expect(container.read(xpProvider), isNotNull);
    expect(seen, hasLength(1));
  });
}
