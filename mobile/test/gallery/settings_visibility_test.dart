import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:immich_mobile/data/store.dart';
import 'package:immich_mobile/domain/models/config/app_config.dart';
import 'package:immich_mobile/gallery/company_providers.dart';
import 'package:immich_mobile/gallery/video/data_saver_video.dart';
import 'package:immich_mobile/models/auth/auth_state.model.dart';
import 'package:immich_mobile/pages/common/settings.page.dart';
import 'package:immich_mobile/providers/auth.provider.dart';
import 'package:immich_mobile/providers/infrastructure/settings.provider.dart';
import 'package:immich_mobile/widgets/settings/asset_viewer_settings/asset_viewer_settings.dart';
import 'package:mocktail/mocktail.dart';

import '../widget_tester_extensions.dart';

class _Auth extends StateNotifier<AuthState> with Mock implements AuthNotifier {
  _Auth({required bool admin})
    : super(
        AuthState(
          deviceId: 'phone',
          userId: 'user',
          userEmail: '',
          name: '',
          profileImagePath: '',
          isAuthenticated: true,
          isAdmin: admin,
        ),
      );
}

class _DataSaverPreference extends DataSaverVideoPreference {
  @override
  bool build() => true;
}

List<Override> _settingsOverrides({required bool admin}) => [
  authProvider.overrideWith((_) => _Auth(admin: admin)),
  Store.passkeys.enabled().overrideWith((_) async => false),
  businessAccountProvider.overrideWith((_) async => false),
  appConfigProvider.overrideWithValue(const AppConfig()),
  dataSaverVideoEnabledProvider.overrideWithValue(false),
  dataSaverVideoOnMobileDataProvider.overrideWith(_DataSaverPreference.new),
];

void main() {
  for (final admin in [false, true]) {
    testWidgets('phone settings show technical sections only to a server admin (admin=$admin)', (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 1200);
      addTearDown(tester.view.reset);
      await tester.pumpConsumerWidget(const SettingsPage(), overrides: _settingsOverrides(admin: admin));
      expect(find.text('Asset Viewer'), findsOneWidget);
      expect(find.text('Advanced'), admin ? findsOneWidget : findsNothing);
      expect(find.text('Networking'), admin ? findsOneWidget : findsNothing);
    });
  }

  testWidgets('a hidden section opens the first visible settings pane on a tablet', (tester) async {
    await tester.pumpConsumerWidget(
      const SettingsSubPage(SettingSection.advanced),
      overrides: _settingsOverrides(admin: false),
    );
    expect(find.byType(AssetViewerSettings), findsOneWidget);
    expect(find.text('Advanced'), findsNothing);
    expect(find.text('Networking'), findsNothing);
  });
}
