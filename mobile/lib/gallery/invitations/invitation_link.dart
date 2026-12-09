import 'package:auto_route/auto_route.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

enum InvitationKind { organization, namedSpace, sharedSpace }

class InvitationLink {
  const InvitationLink._(this.kind, this.code, this.spaceId, this.webBase);

  final InvitationKind kind;
  final String code;
  final String? spaceId;
  final Uri webBase;

  static final _code = RegExp(r'^[A-Za-z0-9_-]{43}$');
  static final _id = RegExp(r'^[0-9a-fA-F]{8}(?:-[0-9a-fA-F]{4}){3}-[0-9a-fA-F]{12}$');
  static const _paths = {'companies/join', 'spaces/join', 'spaces/invitation'};

  static bool _isWeb(Uri uri) =>
      (uri.scheme == 'https' || uri.scheme == 'http') && uri.host.isNotEmpty && uri.userInfo.isEmpty;

  static bool isInvitationUrl(Uri uri) {
    if (!_isWeb(uri)) {
      return false;
    }
    final parts = uri.pathSegments;
    for (var i = 1; i < parts.length; i++) {
      if (_paths.contains('${parts[i - 1]}/${parts[i]}')) {
        return true;
      }
    }
    return false;
  }

  static Uri? _baseForApi(String endpoint) {
    final uri = Uri.tryParse(endpoint);
    if (uri == null || !_isWeb(uri)) {
      return null;
    }
    final parts = [...uri.pathSegments];
    if (parts.isNotEmpty && parts.last.isEmpty) {
      parts.removeLast();
    }
    if (parts.isNotEmpty && parts.last == 'api') {
      parts.removeLast();
    }
    return Uri.parse(uri.origin).replace(pathSegments: parts);
  }

  static InvitationLink? parse(String input, {required String endpoint}) {
    final value = input.trim();
    final server = _baseForApi(endpoint);
    if (_code.hasMatch(value) && server != null) {
      return InvitationLink._(InvitationKind.organization, value, null, server);
    }
    final uri = Uri.tryParse(value);
    if (uri == null || !_isWeb(uri)) {
      return null;
    }
    final parts = [...uri.pathSegments];
    if (parts.isNotEmpty && parts.last.isEmpty) {
      parts.removeLast();
    }
    if (parts.length < 3 || !_code.hasMatch(parts.last)) {
      return null;
    }
    final code = parts.removeLast();
    if (parts.last == 'join' && parts[parts.length - 2] == 'companies') {
      return InvitationLink._(
        InvitationKind.organization,
        code,
        null,
        Uri.parse(uri.origin).replace(pathSegments: parts.take(parts.length - 2)),
      );
    }
    if (parts.length < 3 || !_id.hasMatch(parts.last)) {
      return null;
    }
    final id = parts.removeLast();
    final kind = switch (parts.sublist(parts.length - 2).join('/')) {
      'spaces/join' => InvitationKind.sharedSpace,
      'spaces/invitation' => InvitationKind.namedSpace,
      _ => null,
    };
    if (kind == null) {
      return null;
    }
    return InvitationLink._(kind, code, id, Uri.parse(uri.origin).replace(pathSegments: parts.take(parts.length - 2)));
  }

  bool matchesEndpoint(String endpoint) => _baseForApi(endpoint) == webBase;

  static bool needsOrganizationCode(Uri? uri) {
    if (uri == null || !_isWeb(uri)) {
      return false;
    }
    final path = uri.path.replaceFirst(RegExp(r'/+$'), '');
    return path.endsWith('/companies/join');
  }
}

// Invitation codes stay in memory while the normal splash, sign-in, and password-change flow runs.
final pendingInvitationProvider = StateProvider<Uri?>((_) => null);

const manualInvitationRouteName = 'ManualInvitationRoute';
const receiveInvitationRouteName = 'ReceiveInvitationRoute';
PageRouteInfo invitationRoute([Uri? uri]) => NamedRoute<Uri?>(receiveInvitationRouteName, args: uri);
