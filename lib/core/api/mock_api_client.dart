import 'package:critalarm/core/api/account_results.dart';
import 'package:critalarm/core/api/api_client.dart';
import 'package:critalarm/core/api/cancel_reason_api.dart';
import 'package:critalarm/core/api/management_credential_probe.dart';
import 'package:critalarm/core/api/mock_server.dart';
import 'package:critalarm/core/api/packs_api.dart';
import 'package:critalarm/core/api/weekly_check_api.dart';
import 'package:critalarm/core/models/account_pack.dart';
import 'package:critalarm/core/models/cancel_reason.dart';
import 'package:critalarm/core/models/device_registration.dart';
import 'package:critalarm/core/models/incident.dart';
import 'package:critalarm/core/models/message.dart';
import 'package:critalarm/core/models/send_result.dart';
import 'package:critalarm/core/models/server_info.dart';
import 'package:critalarm/core/models/topic.dart';
import 'package:critalarm/core/models/topic_token.dart';
import 'package:critalarm/core/models/weekly_check.dart';

/// In-memory implementation of [ApiClient] backed by [MockServer].
class MockApiClient
    implements
        ApiClient,
        PacksApi,
        WeeklyCheckApi,
        ManagementCredentialProbe,
        CancelReasonApi {
  MockApiClient([MockServer? server]) : server = server ?? MockServer();

  final MockServer server;

  /// The mock server takes any credential.
  @override
  Future<void> checkManagementCredential(
    Uri baseUri,
    String credential,
  ) async {}

  @override
  Future<void> sendCancelReason({
    required CancelReason reason,
    required String appVersion,
    required String platform,
    String? text,
  }) async => server.recordCancelReason(
    reason: reason,
    text: text,
    appVersion: appVersion,
    platform: platform,
  );

  @override
  Future<ServerInfo> getServerInfo([Uri? candidateBaseUri]) async {
    // The mock states its relay_content, as a current server does.
    final stored = server.getInfo();
    final info = stored.copyWith(statedRelayContent: stored.relayContent);
    // Asked about Crit Alarm Cloud, the mock answers as the Cloud does:
    // hosted, at that address. Any other address is the user's own server.
    // Without this a mock build could never take the Cloud path, because
    // the Cloud would ask for an admin token.
    if (candidateBaseUri?.host == 'api.critalarm.app') {
      return info.copyWith(
        baseUrl: 'https://api.critalarm.app',
        mode: ServerModes.hosted,
      );
    }
    return info;
  }

  @override
  Future<List<Topic>> getTopics() async => server.getTopics();

  @override
  Future<Topic> createTopic({
    required String name,
    bool critical = Topic.defaultCritical,
    int repeatIntervalS = Topic.defaultRepeatIntervalS,
    int maxRingS = Topic.defaultMaxRingS,
    int deskTimerS = Topic.defaultDeskTimerS,
    String relayContent = Topic.defaultRelayContent,
    String? tokenName,
  }) async {
    return server.createTopic(
      name: name,
      critical: critical,
      repeatIntervalS: repeatIntervalS,
      maxRingS: maxRingS,
      deskTimerS: deskTimerS,
      relayContent: relayContent,
      tokenName: tokenName,
    );
  }

  @override
  Future<Topic> updateTopic(
    String name, {
    bool? critical,
    int? repeatIntervalS,
    int? maxRingS,
    int? deskTimerS,
  }) async {
    return server.updateTopic(
      name,
      critical: critical,
      repeatIntervalS: repeatIntervalS,
      maxRingS: maxRingS,
      deskTimerS: deskTimerS,
    );
  }

  @override
  Future<void> deleteTopic(String name) async => server.deleteTopic(name);

  @override
  Future<List<TopicTokenInfo>> getTopicTokens(String name) async =>
      server.getTopicTokens(name);

  @override
  Future<TopicToken> createTopicToken(String name, {String? tokenName}) async =>
      server.createTopicToken(name, tokenName: tokenName);

  @override
  Future<TopicTokenInfo> renameTopicToken(
    String name,
    String tokenId,
    String tokenName,
  ) async => server.renameTopicToken(name, tokenId, tokenName);

  @override
  Future<void> deleteTopicToken(String name, String tokenId) async =>
      server.deleteTopicToken(name, tokenId);

  @override
  Future<List<Incident>> getIncidents({
    required int limit,
    String? state,
    String? topic,
    DateTime? since,
  }) async {
    return server.getIncidents(
      limit: limit,
      state: state,
      topic: topic,
      since: since,
    );
  }

  @override
  Future<Incident> getIncident(String id) async => server.getIncident(id);

  @override
  Future<Incident> ackIncident(String id) async => server.ackIncident(id);

  @override
  Future<Incident> closeIncident(String id) async => server.closeIncident(id);

  @override
  Future<String> triggerTest({required String topic}) async =>
      server.triggerTest(topic: topic);

  @override
  Future<SendResult> publishMessage(
    String topic, {
    required String message,
    String? title,
    int priority = 3,
    List<String>? tags,
  }) async {
    return server.sendMessage(
      topic,
      message: message,
      title: title,
      priority: priority,
      tags: tags,
    );
  }

  @override
  Future<List<Message>> pollMessages(
    String topic, {
    required int poll,
    String? since,
  }) async {
    return server.pollMessages(topic, poll: poll, since: since);
  }

  /// The device token this fake hands to the account routes.
  ///
  /// The real client reads it off the session store, which a widget test has
  /// no reason to set up, so the fake uses whichever device registered last.
  String? deviceToken;

  @override
  Future<AccountLinkResult> linkAccount({
    required String identityToken,
    AccountLinkIntent intent = AccountLinkIntent.signIn,
    String? proofToken,
  }) async {
    return server.linkAccount(
      deviceToken: deviceToken ?? '',
      identityToken: identityToken,
      intent: intent,
      proofToken: intent == AccountLinkIntent.link ? proofToken : null,
    );
  }

  @override
  Future<List<AccountIdentityRow>> listAccountIdentities({
    String? identityToken,
  }) async => server.listAccountIdentities(
    deviceToken: deviceToken ?? '',
    identityToken: identityToken,
  );

  @override
  Future<AccountIdentityRemoveResult> removeAccountIdentity({
    required String identityId,
    required String identityToken,
  }) async => server.removeAccountIdentity(
    deviceToken: deviceToken ?? '',
    identityId: identityId,
    identityToken: identityToken,
  );

  @override
  Future<AccountJoinTokenResult> mintAccountJoinToken() async {
    return server.mintAccountJoinToken(deviceToken: deviceToken ?? '');
  }

  @override
  Future<AccountMergeResult> mergeAccount({
    required String identityToken,
    required String intoAccount,
  }) async {
    return server.mergeAccount(
      deviceToken: deviceToken ?? '',
      identityToken: identityToken,
      intoAccount: intoAccount,
    );
  }

  @override
  Future<AccountSwitchResult> switchAccount({
    required String identityToken,
    required String intoAccount,
  }) async {
    return server.switchAccount(
      deviceToken: deviceToken ?? '',
      identityToken: identityToken,
      intoAccount: intoAccount,
    );
  }

  @override
  Future<AccountDeleteResult> deleteAccount({String? identityToken}) async {
    return server.deleteAccount(
      deviceToken: deviceToken ?? '',
      identityToken: identityToken,
    );
  }

  @override
  Future<void> deleteDevice({
    required String deviceId,
    required String deviceToken,
    Uri? relayUri,
  }) async => server.deleteDevice(
    deviceId: deviceId,
    deviceToken: deviceToken,
  );

  @override
  Future<DeviceRegistrationResponse> registerDevice(
    DeviceRegistration registration, {
    Uri? relayUri,
    String? accountJoinToken,
  }) async {
    final response = server.registerDevice(
      registration,
      accountJoinToken: accountJoinToken,
    );
    deviceToken = response.deviceToken;
    return response;
  }

  @override
  Future<void> subscribeTopic({
    required String deviceId,
    required String deviceToken,
    required String topicHash,
  }) async => server.subscribeTopic(
    deviceId: deviceId,
    deviceToken: deviceToken,
    topicHash: topicHash,
  );

  @override
  Future<void> unsubscribeTopic({
    required String deviceId,
    required String deviceToken,
    required String topicHash,
  }) async => server.unsubscribeTopic(
    deviceId: deviceId,
    deviceToken: deviceToken,
    topicHash: topicHash,
  );

  /// Every token the app has handed over, newest last. The diagnostics test
  /// reads this instead of a real relay.
  final List<Map<String, String?>> activityTokens = [];

  @override
  Future<void> uploadActivityToken({
    required String deviceId,
    required String deviceToken,
    required String kind,
    required String token,
    String? incidentId,
    String? activityId,
  }) async {
    server.uploadActivityToken(
      deviceId: deviceId,
      deviceToken: deviceToken,
      kind: kind,
      token: token,
      activityId: kind == 'la_update' ? activityId : null,
      incidentId: kind == 'la_update' ? incidentId : null,
    );
    activityTokens.add({
      'device_id': deviceId,
      'kind': kind,
      'token': token,
      'incident_id': incidentId,
      if (kind == 'la_update') 'activity_id': activityId,
    });
  }

  @override
  Future<DeviceRegistrationResponse> refreshDevice(
    DeviceRegistration registration,
    String deviceToken, {
    Uri? relayUri,
  }) async {
    // The development fixture is recreated on launch, while identity persists.
    server.registerDevice(registration, deviceToken: deviceToken);
    return server.refreshDevice(registration.deviceId, deviceToken);
  }

  @override
  Future<PacksAnswer> getPacks() async => server.getPacks();

  @override
  Future<PacksRefreshAnswer> refreshPacks() async => server.refreshPacks();

  @override
  Future<WeeklyCheck> setWeeklyCheck({required bool enabled}) async =>
      server.setWeeklyCheck(enabled: enabled);

  @override
  Future<WeeklyCheck> getWeeklyCheck() async => server.getWeeklyCheck();

  @override
  Future<WeeklyCheckReceipt> sendWeeklyCheckReceipt(
    String checkId, {
    int? attempt,
    int? receivedAt,
  }) async => server.receiveWeeklyCheck(
    checkId,
    attempt: attempt,
    receivedAt: receivedAt,
  );

  @override
  Future<List<WeeklyCheckRound>> listWeeklyCheckRounds({int? limit}) async =>
      server.listWeeklyCheckRounds(limit: limit);
}
