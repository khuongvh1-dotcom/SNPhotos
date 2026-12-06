import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:immich_mobile/gallery/company_providers.dart';
import 'package:immich_mobile/gallery/company_settings.dart';
import 'package:immich_mobile/providers/api.provider.dart';
import 'package:immich_mobile/services/api.service.dart';
import 'package:mocktail/mocktail.dart';
import 'package:openapi/api.dart';

import '../widget_tester_extensions.dart';

class _Users extends Mock implements UsersApi {}

class _Api extends Mock implements ApiService {}

void main() {
  final company = CompanyWorkspaceDto.fromJson({
    'id': 'company',
    'albumId': 'company',
    'name': 'Studio',
    'isOwner': true,
    'active': true,
  })!;
  late CompanyBillingProfileDto blank;
  late CompanyManagementDto overview;
  late _Users users;
  late _Api api;
  setUp(() {
    company.isOwner = true;
    company.active = true;
    blank = CompanyBillingProfileDto(legalName: '', taxId: '', billingAddress: '', billingEmail: '');
    overview = CompanyManagementDto(
      allocatedBytes: 0,
      availableBytes: 100,
      quotaBytes: 100,
      usedBytes: 0,
      billingProfile: Optional.present(blank),
    );
    users = _Users();
    api = _Api();
    when(() => api.usersApi).thenReturn(users);
    when(() => users.getCompanyManagement('company')).thenAnswer((_) async => overview);
  });

  Future<void> pump(WidgetTester tester, {bool business = true}) => tester.pumpConsumerWidget(
    const CompanySettings(),
    overrides: [
      apiServiceProvider.overrideWithValue(api),
      businessAccountProvider.overrideWith((_) async => business),
      companyWorkspacesProvider.overrideWith((_) async => [company]),
    ],
  );

  final edit = find.byIcon(Icons.receipt_long_outlined);
  final save = find.widgetWithText(FilledButton, 'Save');

  testWidgets('only the active proprietor sees the billing form on a server advertising a profile', (tester) async {
    // Each visit builds its own dashboard; a cached overview must not grant access.
    for (final state in [(false, true, true), (true, false, true), (true, true, false)]) {
      company.isOwner = state.$2;
      company.active = state.$3;
      await pump(tester, business: state.$1);
      expect(edit, findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
    }
    company.isOwner = true;
    company.active = true;
    overview.billingProfile = const Optional.absent();
    await pump(tester);
    expect(edit, findsNothing);
  });

  testWidgets('an owner edits all four fields, sees saved data after reload and can clear the profile', (tester) async {
    final update = CompanyBillingProfileDto(
      legalName: 'Studio',
      taxId: '001234',
      billingAddress: '18 Main St',
      billingEmail: 'office@example.test',
    );
    for (final profile in [update, blank]) {
      when(() => users.updateCompanyBillingProfile('company', profile)).thenAnswer((_) async {
        overview.billingProfile = Optional.present(profile);
      });
    }
    await pump(tester);
    await tester.tap(edit);
    await tester.pumpAndSettle();
    expect(tester.widget<FilledButton>(save).onPressed, isNull);
    final fields = find.byType(TextFormField);
    for (final entry in [' Studio ', '001234', '18 Main St', 'invalid'].indexed) {
      await tester.enterText(fields.at(entry.$1), entry.$2);
    }
    await tester.tap(save);
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsOneWidget);
    await tester.enterText(fields.at(3), 'office@example.test');
    await tester.tap(save);
    await tester.pumpAndSettle();
    verify(() => users.updateCompanyBillingProfile('company', update)).called(1);
    await tester.tap(edit);
    await tester.pumpAndSettle();
    expect(tester.widget<TextFormField>(fields.at(1)).controller!.text, '001234');
    for (final index in [0, 1, 2, 3]) {
      await tester.enterText(fields.at(index), '');
    }
    await tester.tap(save);
    await tester.pumpAndSettle();
    verify(() => users.updateCompanyBillingProfile('company', blank)).called(1);
    expect(find.byType(AlertDialog), findsNothing);
  });

  testWidgets('a rejected save keeps the draft for an explicit retry', (tester) async {
    final update = CompanyBillingProfileDto(legalName: 'Retry', taxId: '', billingAddress: '', billingEmail: '');
    when(() => users.updateCompanyBillingProfile('company', update)).thenThrow(ApiException(503, 'unavailable'));
    await pump(tester);
    await tester.tap(edit);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).first, 'Retry');
    await tester.tap(save);
    await tester.pumpAndSettle();
    expect(tester.widget<TextFormField>(find.byType(TextFormField).first).controller!.text, 'Retry');
    expect(find.byType(AlertDialog), findsOneWidget);
    when(() => users.updateCompanyBillingProfile('company', update)).thenAnswer((_) async {
      overview.billingProfile = Optional.present(update);
    });
    await tester.tap(save);
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
  });
}
