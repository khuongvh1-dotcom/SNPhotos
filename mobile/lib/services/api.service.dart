import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:device_info_plus/device_info_plus.dart';
import 'package:http/http.dart' as http;
import 'package:immich_mobile/domain/models/store.model.dart';
import 'package:immich_mobile/entities/store.entity.dart';
import 'package:immich_mobile/gallery/gallery_app_header.dart';
import 'package:immich_mobile/gallery/snphotos_login_config.dart';
import 'package:immich_mobile/infrastructure/repositories/network.repository.dart';
import 'package:immich_mobile/infrastructure/repositories/settings.repository.dart';
import 'package:immich_mobile/utils/debug_print.dart';
import 'package:immich_mobile/utils/url_helper.dart';
import 'package:logging/logging.dart';
import 'package:openapi/api.dart';

class ApiService {
  final ApiClient _apiClient = ApiClient(basePath: '');

  late UsersApi usersApi;
  late AuthenticationApi authenticationApi;
  late AuthenticationApi oAuthApi;
  late AlbumsApi albumsApi;
  late AssetsApi assetsApi;
  late SearchApi searchApi;
  late ServerApi serverInfoApi;
  // ignore: unused-code
  late MapApi mapApi;
  late PartnersApi partnersApi;
  late PeopleApi peopleApi;
  late SharedLinksApi sharedLinksApi;
  late SyncApi syncApi;
  // ignore: unused-code
  late SystemConfigApi systemConfigApi;
  late ActivitiesApi activitiesApi;
  // ignore: unused-code
  late DownloadApi downloadApi;
  late TrashApi trashApi;
  late StacksApi stacksApi;
  late ViewsApi viewApi;
  // ignore: unused-code
  late MemoriesApi memoriesApi;
  late SessionsApi sessionsApi;
  late TagsApi tagsApi;
  late SharedSpacesApi sharedSpacesApi;
  late CleanupApi cleanupApi;
  late DuplicatesApi duplicatesApi;
  late TimelineApi timelineApi;
  late PasskeysApi passkeysApi;
  late ConfigPublicApi configPublicApi;

  static Future<ApiService> create() async => ApiService._(await galleryAppHeaders());

  ApiService._(Map<String, String> headers) {
    // The below line ensures that the api clients are initialized when the service is instantiated
    // This is required to avoid late initialization errors when the clients are access before the endpoint is resolved
    setEndpoint('');
    headers.forEach(_apiClient.addDefaultHeader);
  }
  static final _log = Logger("ApiService");

  Future<void> updateHeaders() async {
    await NetworkRepository.setHeaders(getRequestHeaders(), getServerUrls());
    _apiClient.client = NetworkRepository.client;
  }

  void setEndpoint(String endpoint) {
    _apiClient.basePath = endpoint;
    _apiClient.client = NetworkRepository.client;
    usersApi = UsersApi(_apiClient);
    authenticationApi = AuthenticationApi(_apiClient);
    oAuthApi = AuthenticationApi(_apiClient);
    albumsApi = AlbumsApi(_apiClient);
    assetsApi = AssetsApi(_apiClient);
    serverInfoApi = ServerApi(_apiClient);
    searchApi = SearchApi(_apiClient);
    mapApi = MapApi(_apiClient);
    partnersApi = PartnersApi(_apiClient);
    peopleApi = PeopleApi(_apiClient);
    sharedLinksApi = SharedLinksApi(_apiClient);
    syncApi = SyncApi(_apiClient);
    systemConfigApi = SystemConfigApi(_apiClient);
    activitiesApi = ActivitiesApi(_apiClient);
    downloadApi = DownloadApi(_apiClient);
    trashApi = TrashApi(_apiClient);
    stacksApi = StacksApi(_apiClient);
    viewApi = ViewsApi(_apiClient);
    memoriesApi = MemoriesApi(_apiClient);
    sessionsApi = SessionsApi(_apiClient);
    tagsApi = TagsApi(_apiClient);
    sharedSpacesApi = SharedSpacesApi(_apiClient);
    cleanupApi = CleanupApi(_apiClient);
    duplicatesApi = DuplicatesApi(_apiClient);
    timelineApi = TimelineApi(_apiClient);
    passkeysApi = PasskeysApi(_apiClient);
    configPublicApi = ConfigPublicApi(_apiClient);
  }

  Future<String> resolveAndSetEndpoint(String serverUrl) async {
    final endpoint = await resolveEndpoint(serverUrl);
    setEndpoint(endpoint);

    // Save in local database for next startup
    await Store.put(StoreKey.serverEndpoint, endpoint);
    return endpoint;
  }

  /// Takes a server URL and attempts to resolve the API endpoint.
  ///
  /// Input: [schema://]host[:port][/path]
  ///  schema - optional (default: https)
  ///  host   - required
  ///  port   - optional (default: based on schema)
  ///  path   - optional
  Future<String> resolveEndpoint(String serverUrl) => discoverEndpoint(serverUrl, NetworkRepository.client);

  static Future<String> discoverEndpoint(String serverUrl, http.Client client) async {
    final base = normalizeServerUrl(serverUrl);
    final advertised = await _getWellKnownEndpoint(base, client);
    final fallback = base.endsWith('/api') ? base : '$base/api';
    for (final endpoint in {if (advertised.isNotEmpty) normalizeServerUrl(advertised), fallback}) {
      if (await _isEndpointAvailable(endpoint, client)) {
        return endpoint;
      }
    }
    throw ApiException(503, "Server is not reachable");
  }

  static Future<bool> _isEndpointAvailable(String endpoint, http.Client client) async {
    final probeClient = ApiClient(basePath: endpoint)..client = client;
    try {
      final response = await ServerApi(probeClient).pingServer().timeout(const Duration(seconds: 5));
      return response?.res == 'pong';
    } on TimeoutException catch (_) {
      return false;
    } on SocketException catch (_) {
      return false;
    } catch (error, stackTrace) {
      _log.severe("Error while checking server availability", error, stackTrace);
      return false;
    }
  }

  static Future<String> _getWellKnownEndpoint(String baseUrl, http.Client client) async {
    try {
      final res = await client.get(Uri.parse("$baseUrl/.well-known/immich")).timeout(const Duration(seconds: 5));

      if (res.statusCode == 200) {
        final data = jsonDecode(res.body);
        final endpoint = data['api']['endpoint'] as String;

        if (endpoint.isEmpty) {
          return '';
        }
        // A self-hosted instance can advertise "/api" relative to its mount path.
        if (endpoint.startsWith('/')) {
          return '$baseUrl$endpoint';
        }
        return Uri.parse('$baseUrl/').resolve(endpoint).toString();
      }
    } catch (e) {
      dPrint(() => "Could not locate /.well-known/immich at $baseUrl");
    }

    return "";
  }

  Future<void> setDeviceInfoHeader() async {
    final DeviceInfoPlugin deviceInfoPlugin = DeviceInfoPlugin();

    if (Platform.isIOS) {
      final iosInfo = await deviceInfoPlugin.iosInfo;
      authenticationApi.apiClient.addDefaultHeader('deviceModel', iosInfo.utsname.machine);
      authenticationApi.apiClient.addDefaultHeader('deviceType', 'iOS');
    } else if (Platform.isAndroid) {
      final androidInfo = await deviceInfoPlugin.androidInfo;
      authenticationApi.apiClient.addDefaultHeader('deviceModel', androidInfo.model);
      authenticationApi.apiClient.addDefaultHeader('deviceType', 'Android');
    } else {
      authenticationApi.apiClient.addDefaultHeader('deviceModel', 'Unknown');
      authenticationApi.apiClient.addDefaultHeader('deviceType', 'Unknown');
    }
  }

  static Future<String?> restoreSessionEndpoint() async {
    if (!snphotosHasFixedServer) {
      return Store.tryGet(StoreKey.serverEndpoint);
    }
    if (Store.tryGet(StoreKey.accessToken) == null) {
      return null;
    }
    // Login stores the discovered primary API here. Switching only overwrote serverEndpoint.
    final primary = Store.tryGet(StoreKey.serverUrl);
    final configured = punycodeEncodeUrl(normalizeServerUrl(snphotosServerUrl));
    final loginServer = Store.tryGet(StoreKey.managedLoginServer);
    // Older builds only saved the resolved URL. The staging server uses the standard /api path.
    final sameServer = loginServer == null
        ? (primary == configured || primary == '$configured/api')
        : loginServer == configured;
    if (primary == null || primary.isEmpty || !sameServer) {
      if (Store.tryGet(StoreKey.serverEndpoint) != null) {
        // A different deployment needs its own login. Splash handles a missing endpoint.
        await Store.delete(StoreKey.serverEndpoint);
      }
      return null;
    }
    await Store.put(StoreKey.serverEndpoint, primary);
    return primary;
  }

  static List<String> getServerUrls() {
    final urls = <String>[];
    final serverEndpoint = Store.tryGet(StoreKey.serverEndpoint);
    if (serverEndpoint != null && serverEndpoint.isNotEmpty) {
      urls.add(serverEndpoint);
    }
    if (snphotosHasFixedServer) {
      return urls;
    }
    final network = SettingsRepository.instance.appConfig.network;
    final localEndpoint = network.localEndpoint;
    if (localEndpoint != null && localEndpoint.isNotEmpty) {
      urls.add(localEndpoint);
    }
    for (final url in network.externalEndpointList) {
      if (url.isNotEmpty) {
        urls.add(url);
      }
    }
    return urls;
  }

  static Map<String, String> getRequestHeaders() {
    return SettingsRepository.instance.appConfig.network.customHeaders;
  }

  ApiClient get apiClient => _apiClient;
}
