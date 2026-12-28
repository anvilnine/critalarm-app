import 'package:critalarm/app/access/hosted_holding_source.dart';
import 'package:critalarm/app/state/topics_cubit.dart';
import 'package:critalarm/core/access/app_feature.dart';
import 'package:critalarm/core/access/feature_access.dart';
import 'package:critalarm/core/access/holding.dart';
import 'package:critalarm/core/access/holdings.dart';
import 'package:critalarm/core/models/incident.dart';
import 'package:critalarm/core/models/topic.dart';
import 'package:critalarm/core/push/device_token_relay.dart';
import 'package:critalarm/core/storage/api_session_store.dart';
import 'package:critalarm/core/storage/device_identity_store.dart';
import 'package:critalarm/core/usecase/usecase.dart';
import 'package:critalarm/features/incidents/domain/usecases/get_incidents_usecase.dart';
import 'package:critalarm/features/onboarding/domain/usecases/get_connection_usecase.dart';
import 'package:critalarm/features/onboarding/domain/usecases/get_onboarding_completed_usecase.dart';
import 'package:critalarm/features/topics/domain/usecases/get_topics_usecase.dart';
import 'package:critalarm/features/weekly_check/domain/weekly_check_access.dart';
import 'package:get_it/get_it.dart';

/// Whether this install holds Hosted, asked once the sources are current.
/// For the readers that ask once and do not listen: the reminder inputs,
/// the onboarding offer, the Pro badge and the buy flow.
Future<bool> Function() holdsHostedReader(GetIt getIt) =>
    () => getIt<Holdings>().holdsOnceReady(Holding.hosted);

/// Whether the server's own tier says Hosted, leaving out the store and the
/// developer switch: the Hosted source's named read, for the two callers
/// that report what the server did.
Future<bool> Function() hostedByServerReader(GetIt getIt) => () {
  final hosted = getIt<HostedHoldingSource>();
  return hosted.readHeldByServer(); // access-ok: the named read, passed on
};

/// What the access layer says for the weekly check, in the words the
/// weekly check acts on.
WeeklyCheckAccess Function() weeklyCheckAccessReader(GetIt getIt) =>
    () => weeklyCheckAccessFor(
      getIt<FeatureAccess>().decide(AppFeature.weeklyCheck),
    );

Future<String?> Function() deviceAccountIdReader(GetIt getIt) =>
    () async => (await getIt<DeviceIdentityStore>().readOrCreate()).accountId;

/// A synced account can outlive a disconnect or arrive on another phone.
/// Checkout needs this handset's registration on the connected relay.
Future<String?> Function() checkoutAccountIdReader(GetIt getIt) => () async {
  final session = await getIt<ApiSessionStore>().read();
  if (session == null) return null;
  final identity = await getIt<DeviceIdentityStore>().read();
  final trust = deviceTokenRelayTrust(
    identity: identity,
    relay: session.relayUri,
  );
  return trust == DeviceTokenRelayTrust.issuer ? identity?.accountId : null;
};

Future<bool> Function() onboardingCompletedReader(GetIt getIt) =>
    () async =>
        (await getIt<GetOnboardingCompletedUsecase>()(
          const NoParams(),
        )).getOrNull() ??
        false;

Future<String?> Function() serverUrlReader(GetIt getIt) =>
    () async => (await getIt<GetConnectionUsecase>()(
      const NoParams(),
    )).getOrNull()?.serverUrl;

Future<List<Topic>> Function() sharedTopicsReader(GetIt getIt) => () async {
  final topics = getIt<TopicsCubit>();
  await topics.ensureLoaded();
  return topics.state.topics;
};

Future<List<Topic>> Function() refreshedTopicsReader(GetIt getIt) => () async {
  final topics = getIt<TopicsCubit>();
  await topics.refresh();
  return topics.state.topics;
};

Future<List<Topic>?> Function() repositoryTopicsReader(GetIt getIt) =>
    () async => (await getIt<GetTopicsUsecase>()(const NoParams())).getOrNull();

Future<List<Incident>?> Function() reminderIncidentsReader(GetIt getIt) =>
    () async => (await getIt<GetIncidentsUsecase>()(
      const GetIncidentsParams(limit: 50),
    )).getOrNull();
