import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:immich_mobile/providers/api.provider.dart';
import 'package:immich_mobile/providers/auth.provider.dart';
import 'package:openapi/api.dart';

final companyWorkspacesProvider = FutureProvider.autoDispose<List<CompanyWorkspaceDto>?>((ref) async {
  if (!ref.watch(authProvider).isAuthenticated) {
    return null;
  }
  try {
    return await ref.watch(apiServiceProvider).usersApi.getMyCompanies();
  } on ApiException catch (error) {
    if (error.code == 404) {
      return null;
    }
    rethrow;
  }
});

final businessAccountProvider = FutureProvider.autoDispose<bool>((ref) async {
  final auth = ref.watch(authProvider);
  if (!auth.isAuthenticated) {
    return false;
  }
  final user = await ref.watch(apiServiceProvider).usersApi.getMyUser();
  return user?.accountPlan.orElse(null) == AccountPlanKind.company;
});

final companyInvitationsProvider = FutureProvider.autoDispose.family<List<CompanyEmployeeInvitationDto>, String>(
  (ref, id) async => await ref.watch(apiServiceProvider).usersApi.getCompanyEmployeeInvitations(id) ?? [],
);

final companyManagementProvider = FutureProvider.autoDispose.family<CompanyManagementDto?, String>(
  (ref, id) => ref.watch(apiServiceProvider).usersApi.getCompanyManagement(id),
);
