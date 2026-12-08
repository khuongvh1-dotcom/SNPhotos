import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:immich_mobile/domain/services/user.service.dart';
import 'package:immich_mobile/models/server_info/server_info.model.dart';
import 'package:immich_mobile/models/server_info/server_version.model.dart';
import 'package:immich_mobile/providers/infrastructure/user.provider.dart';
import 'package:immich_mobile/providers/locale_provider.dart';
import 'package:immich_mobile/providers/server_info.provider.dart';
import 'package:immich_mobile/services/server_info.service.dart';
import 'package:immich_mobile/widgets/common/app_bar_dialog/app_bar_server_info.dart';
import 'package:immich_mobile/widgets/common/app_bar_dialog/server_update_notification.dart';
import 'package:mocktail/mocktail.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../widget_tester_extensions.dart';

class _MockServerInfoService extends Mock implements ServerInfoService {}

class _MockUserService extends Mock implements UserService {}

class _OutOfDateServerInfoNotifier extends ServerInfoNotifier {
  _OutOfDateServerInfoNotifier(super.serverInfoService) {
    state = state.copyWith(
      serverVersion: const ServerVersion(major: 3, minor: 0, patch: 1),
      latestVersion: const ServerVersion(major: 3, minor: 0, patch: 2),
      versionStatus: VersionStatus.serverOutOfDate,
    );
  }
}

// url_launcher's default platform under test is its method channel; record what it is asked to open.
const _urlLauncherChannel = MethodChannel('plugins.flutter.io/url_launcher');

void main() {
  final launched = <String>[];

  setUp(() {
    launched.clear();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(_urlLauncherChannel, (
      call,
    ) async {
      if (call.method == 'launch') {
        launched.add((call.arguments as Map)['url'] as String);
      }
      return true;
    });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      _urlLauncherChannel,
      null,
    );
  });

  testWidgets('the account panel shows the app build and hides server details', (tester) async {
    PackageInfo.setMockInitialValues(
      appName: 'SNPhotos',
      packageName: 'snphotos',
      version: '1.2.3',
      buildNumber: '42',
      buildSignature: '',
    );
    final users = _MockUserService();
    when(users.watchMyUser).thenAnswer((_) => const Stream.empty());
    await tester.pumpConsumerWidget(
      const AppBarServerInfo(),
      locale: const Locale('vi'),
      overrides: [
        localeProvider.overrideWithValue(const Locale('vi')),
        userServiceProvider.overrideWithValue(users),
        serverInfoProvider.overrideWith((_) => _OutOfDateServerInfoNotifier(_MockServerInfoService())),
      ],
    );
    expect(find.text('Phiên bản ứng dụng'), findsOneWidget);
    expect(find.text('1.2.3 build.42'), findsOneWidget);
    expect(find.text('URL máy chủ'), findsNothing);
    expect(find.text('Phiên bản máy chủ'), findsNothing);
    expect(find.textContaining('3.0.1'), findsNothing);
    expect(find.textContaining('3.0.2'), findsNothing);
  });

  // Discussion #1199: "View" on the server-update notice opened Immich's releases.
  testWidgets('View on an out-of-date server opens the Gallery releases page', (tester) async {
    await tester.pumpConsumerWidget(
      const ServerUpdateNotification(),
      overrides: [serverInfoProvider.overrideWith((ref) => _OutOfDateServerInfoNotifier(_MockServerInfoService()))],
    );

    await tester.tap(find.text('View'));
    await tester.pumpAndSettle();

    expect(launched, ['https://github.com/open-noodle/gallery/releases/latest']);
  });
}
