import 'package:immich_mobile/gallery/invitations/invitation_link.dart';
import 'package:openapi/api.dart';

enum InvitationState { ready, member, expired, pending, denied, ineligible }

class InvitationResult {
  final InvitationState state;
  final String? name;
  final String? inviter;
  final DateTime? expires;

  const InvitationResult(this.state, {this.name, this.inviter, this.expires});
}

class InvitationServerMismatch implements Exception {}

class InvitationRecipient {
  final ApiClient activeClient;
  const InvitationRecipient(this.activeClient);

  ApiClient _clientFor(InvitationLink link) {
    if (!link.matchesEndpoint(activeClient.basePath)) {
      throw InvitationServerMismatch();
    }
    // The app can change the shared client's basePath during endpoint switching. Pin
    // the destination before the generated SDK's first await.
    final client = ApiClient(basePath: activeClient.basePath, authentication: activeClient.authentication)
      ..client = activeClient.client;
    activeClient.defaultHeaderMap.forEach(client.addDefaultHeader);
    return client;
  }

  Future<void> recordGuestVisit(InvitationLink link) async {
    if (link.kind == InvitationKind.sharedSpace) {
      await SharedSpacesApi(
        _clientFor(link),
      ).previewSpaceJoinLink(link.spaceId!, SpaceJoinVisitDto(code: link.code, opened: const Optional.present(true)));
    }
  }

  Future<InvitationResult> open(InvitationLink link, {bool opened = true}) async {
    final client = _clientFor(link);
    switch (link.kind) {
      case InvitationKind.organization:
        final preview = await UsersApi(client).previewCompanyInvitation(CompanyJoinDto(code: link.code));
        if (preview == null) {
          throw const FormatException();
        }
        return InvitationResult(
          switch (preview.state) {
            CompanyInvitationPreviewDtoStateEnum.ready => InvitationState.ready,
            CompanyInvitationPreviewDtoStateEnum.member => InvitationState.member,
            CompanyInvitationPreviewDtoStateEnum.expired => InvitationState.expired,
          },
          name: preview.companyName,
          expires: preview.expiresAt,
        );
      case InvitationKind.namedSpace:
        await SharedSpacesApi(client).acceptSpaceMemberEmail(link.spaceId!, SpaceInvitationCodeDto(code: link.code));
        return const InvitationResult(InvitationState.member);
      case InvitationKind.sharedSpace:
        final id = link.spaceId!;
        var status = await SharedSpacesApi(
          client,
        ).getSpaceJoinStatus(id, SpaceJoinVisitDto(code: link.code, opened: Optional.present(opened)));
        // Before automatic admission, the status endpoint required a separate join request.
        if (status?.state == SpaceJoinStatusDtoStateEnum.ready) {
          status = await SharedSpacesApi(
            _clientFor(link),
          ).requestSpaceJoin(id, SpaceInvitationCodeDto(code: link.code));
        }
        if (status == null) {
          throw const FormatException();
        }
        return InvitationResult(
          switch (status.state) {
            SpaceJoinStatusDtoStateEnum.member => InvitationState.member,
            SpaceJoinStatusDtoStateEnum.pending => InvitationState.pending,
            SpaceJoinStatusDtoStateEnum.denied => InvitationState.denied,
            SpaceJoinStatusDtoStateEnum.ineligible || SpaceJoinStatusDtoStateEnum.signIn => InvitationState.ineligible,
            SpaceJoinStatusDtoStateEnum.ready => throw const FormatException(),
          },
          name: status.spaceName ?? status.companyName,
          inviter: status.inviterName,
        );
    }
  }

  Future<void> joinOrganization(InvitationLink link) async {
    if (link.kind != InvitationKind.organization) {
      throw ArgumentError();
    }
    await UsersApi(_clientFor(link)).joinCompany(CompanyJoinDto(code: link.code));
  }
}
