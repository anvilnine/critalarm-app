import 'dart:async';
import 'dart:convert';

import 'package:critalarm/app/di/di_reads.dart';
import 'package:critalarm/core/api/api_session.dart';
import 'package:critalarm/core/api/http_api_client.dart';
import 'package:critalarm/core/paywall/checkout_account.dart';
import 'package:critalarm/core/push/device_token_relay.dart';
import 'package:critalarm/core/push/push_token_provider.dart';
import 'package:critalarm/core/storage/api_session_store.dart';
import 'package:critalarm/core/storage/device_identity_store.dart';
import 'package:critalarm/core/storage/shared_prefs_api_session_store.dart';
import 'package:critalarm/core/store/play_apple/revenuecat_billing.dart';
import 'package:critalarm/core/store/play_apple/revenuecat_service.dart';
import 'package:critalarm/features/onboarding/data/repositories/api_server_repository.dart';
import 'package:critalarm/features/onboarding/data/repositories/shared_prefs_connection_repository.dart';
import 'package:critalarm/features/onboarding/domain/usecases/establish_api_session_usecase.dart';
import 'package:critalarm/features/onboarding/domain/usecases/get_server_info_usecase.dart';
import 'package:critalarm/features/onboarding/domain/usecases/register_device_usecase.dart';
import 'package:critalarm/features/onboarding/domain/usecases/save_connection_usecase.dart';
import 'package:critalarm/features/onboarding/presentation/cubits/onboarding_connect_cubit.dart';
import 'package:critalarm/features/paywall/data/repositories/in_memory_subscription_repository.dart';
import 'package:critalarm/features/paywall/domain/usecases/purchase_package_usecase.dart';
import 'package:critalarm/features/paywall/domain/usecases/restore_purchases_usecase.dart';
import 'package:critalarm/features/paywall/presentation/cubits/paywall_cubit.dart';
import 'package:critalarm/gen/locale_keys.g.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:purchases_flutter/purchases_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../helpers/fake_device_keychain.dart';

class _Tokens implements PushTokenProvider {
  @override
  PushTokenKind get kind => PushTokenKind.apns;
  @override
  Future<String> getToken() async => 'apns_test';
  @override
  Stream<String> get tokenRefreshes => const Stream.empty();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const sdkChannel = MethodChannel('purchases_flutter');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  late SharedPreferences prefs;
  late SharedPrefsApiSessionStore sessions;
  late DeviceIdentityStore identity;
  late HttpApiClient api;
  late RevenueCatService revenueCat;
  late RegisterDeviceUsecase register;
  late List<http.Request> requests;
  late List<MethodCall> sdkCalls;
  var mode = 'hosted';
  String? responseToken = 'dv_registered';
  Completer<void>? setupGate;
  var rejectLogin = false;
  // RevenueCat's webhook reaches the relay after the purchase returns, so a
  // re-registration can still read the old tier. This is how many PATCHes
  // answer 'free' before the webhook has landed.
  var freePatches = 0;
  var patches = 0;
  final customerInfo = <String, Object?>{
    'entitlements': {'all': <String, Object?>{}, 'active': <String, Object?>{}},
    'allPurchaseDates': <String, Object?>{},
    'activeSubscriptions': <String>[],
    'allPurchasedProductIdentifiers': <String>[],
    'nonSubscriptionTransactions': <Object>[],
    'firstSeen': '2026-01-01T00:00:00Z',
    'originalAppUserId': 'acc_registered',
    'allExpirationDates': <String, Object?>{},
    'requestDate': '2026-01-01T00:00:00Z',
  };

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    sessions = SharedPrefsApiSessionStore(prefs);
    identity = DeviceIdentityStore(prefs);
    requests = [];
    sdkCalls = [];
    mode = 'hosted';
    responseToken = 'dv_registered';
    setupGate = null;
    rejectLogin = false;
    freePatches = 0;
    patches = 0;
    messenger.setMockMethodCallHandler(sdkChannel, (call) async {
      sdkCalls.add(call);
      if (call.method == 'setupPurchases') await setupGate?.future;
      if (call.method == 'logIn') {
        if (rejectLogin) throw PlatformException(code: 'unavailable');
        return {'customerInfo': customerInfo, 'created': false};
      }
      if (call.method == 'getCustomerInfo') return customerInfo;
      return null;
    });
    revenueCat = RevenueCatService();
    api = HttpApiClient(
      MockClient((request) async {
        requests.add(request);
        if (request.url.path.endsWith('/info')) {
          return http.Response(
            jsonEncode({
              'version': '0.1.0',
              'base_url': 'https://canonical.example',
              'relay_url': 'https://relay.example/prefix',
              'mode': mode,
            }),
            200,
          );
        }
        // The one read that proves an admin token, on the server's own
        // address.
        if (request.url.host == 'canonical.example' &&
            request.url.path == '/v1/incidents') {
          return http.Response('[]', 200);
        }
        expect(request.url.host, 'relay.example');
        expect(request.url.path, startsWith('/prefix/relay/v1/devices'));
        if (request.method == 'PATCH') patches++;
        return http.Response(
          jsonEncode({
            if (request.method == 'POST' || responseToken == '')
              'device_token': responseToken,
            'account_id': 'acc_registered',
            'tier': request.method == 'PATCH' && patches > freePatches
                ? 'hosted'
                : 'free',
            'caps': {'devices': 5, 'critical_topics': 2, 'p4_daily': 1000},
          }),
          request.method == 'POST' ? 201 : 200,
        );
      }),
      sessions,
    );
    register = RegisterDeviceUsecase(
      api,
      identity,
      _Tokens(),
      platform: () => 'ios',
      identifyAccount: revenueCat.identifyAccount,
    );
  });
  tearDown(() async {
    await revenueCat.dispose();
    messenger.setMockMethodCallHandler(sdkChannel, null);
  });

  OnboardingConnectCubit connectCubit() => OnboardingConnectCubit(
    GetServerInfoUsecase(ApiServerRepository(api)),
    SaveConnectionUsecase(SharedPrefsConnectionRepository(prefs)),
    establishSession: EstablishApiSessionUsecase(sessions, register, identity),
  );

  for (final serverMode in ['hosted', 'relay', 'selfhosted']) {
    test(
      '$serverMode probes typed URL and stores canonical URLs '
      'with correct credential',
      () async {
        mode = serverMode;
        final cubit = connectCubit()
          ..serverUrlChanged('https://typed.example/path')
          ..adminTokenChanged('ad_pasted');
        await cubit.connect();
        expect(cubit.state.isConnected, isTrue);
        expect(
          requests.first.url.toString(),
          'https://typed.example/path/v1/info',
        );
        expect(requests.first.headers['authorization'], isNull);
        final session = (await sessions.read())!;
        expect(session.baseUri.toString(), 'https://canonical.example');
        expect(session.relayUri.toString(), 'https://relay.example/prefix');
        expect(session.mode, ServerMode.fromWireValue(serverMode));
        expect(
          session.managementCredential,
          serverMode == 'selfhosted' ? 'ad_pasted' : 'dv_registered',
        );
        await cubit.close();
      },
    );
  }

  test(
    'checkout joins the current login and can retry a failed login',
    () async {
      await revenueCat.initialize(apiKey: 'test');
      rejectLogin = true;
      await expectLater(
        revenueCat.identifyAccount('acc_registered'),
        throwsA(isA<PlatformException>()),
      );
      rejectLogin = false;
      await revenueCat.ensureCheckoutAccount('acc_registered');
      await revenueCat.ensureCheckoutAccount('acc_registered');
      expect(sdkCalls.where((c) => c.method == 'logIn'), hasLength(2));
    },
  );

  test('a synced account needs a registration on this iPhone', () async {
    final keys = FakeDeviceKeychain()..install();
    addTearDown(keys.remove);
    keys.seedAccount(accountId: 'acc_guest', joinToken: 'aj_test');
    final store = KeychainDeviceIdentityStore(prefs);
    final di = GetIt.asNewInstance()
      ..registerSingleton<DeviceIdentityStore>(store)
      ..registerSingleton<ApiSessionStore>(sessions);
    await sessions.write(
      ApiSession(
        baseUri: Uri.parse(hostedServerUrl),
        relayUri: Uri.parse(hostedRelayUrl),
        mode: ServerMode.hosted,
        managementCredential: 'dv_local',
      ),
    );
    var registrations = 0;
    final logins = <String>[];
    final account = CheckoutAccount(
      readAccountId: checkoutAccountIdReader(di),
      register: () async {
        if (++registrations == 2) {
          await store.saveRegistration(
            deviceToken: 'dv_local',
            accountId: 'acc_guest',
            tier: 'free',
            relay: Uri.parse(hostedRelayUrl),
          );
        }
      },
      ensureBilling: (id) async => logins.add(id),
    );
    expect((await store.readOrCreate()).accountId, 'acc_guest');
    expect(await account.ready(), isFalse);
    expect(registrations, 1);
    expect(logins, isEmpty);
    expect(await account.ready(), isTrue);
    expect(registrations, 2);
    expect(logins, ['acc_guest']);
    expect(await account.ready(), isTrue);
    expect(registrations, 2);
    await store.clear();
    expect((await store.readOrCreate()).accountId, 'acc_guest');
    expect(await account.ready(), isFalse);
    expect(registrations, 3);
    expect(logins, ['acc_guest', 'acc_guest']);
  });

  test('hosted connects without asking for an admin token', () async {
    final cubit = connectCubit()..serverUrlChanged('https://typed.example');
    await cubit.connect();
    expect(cubit.state.isConnected, isTrue);
    expect(cubit.state.requiresAdminToken, isFalse);
    expect(cubit.state.adminTokenError, isNull);
    await cubit.close();
  });

  for (final order in ['registration first', 'SDK first', 'during SDK setup']) {
    test('RevenueCat uses stored account_id: $order', () async {
      Future<void>? initialization;
      if (order == 'SDK first') await revenueCat.initialize(apiKey: 'test');
      if (order == 'during SDK setup') {
        setupGate = Completer<void>();
        initialization = revenueCat.initialize(apiKey: 'test');
        await Future<void>.delayed(Duration.zero);
      }
      await register(
        appVersion: '1.0',
        relayUri: Uri.parse('https://relay.example/prefix'),
      );
      expect((await identity.readOrCreate()).accountId, 'acc_registered');
      if (order == 'registration first') {
        await revenueCat.initialize(apiKey: 'test');
      }
      if (initialization != null) {
        setupGate!.complete();
        await initialization;
      }
      final logins = sdkCalls.where((c) => c.method == 'logIn');
      expect(logins, isNotEmpty);
      expect(logins.last.arguments, {'appUserID': 'acc_registered'});
    });
  }

  test(
    'empty response token is rejected and never overwrites a valid token',
    () async {
      await register(
        appVersion: '1.0',
        relayUri: Uri.parse('https://relay.example/prefix'),
      );
      responseToken = '';
      await expectLater(
        register(
          appVersion: '1.0',
          relayUri: Uri.parse('https://relay.example/prefix'),
        ),
        throwsStateError,
      );
      expect((await identity.readOrCreate()).deviceToken, 'dv_registered');
    },
  );

  test('empty first token is rejected without saving account', () async {
    responseToken = '';
    await expectLater(
      register(
        appVersion: '1.0',
        relayUri: Uri.parse('https://relay.example/prefix'),
      ),
      throwsStateError,
    );
    final saved = await identity.readOrCreate();
    expect(saved.deviceToken, isNull);
    expect(saved.accountId, isNull);
  });

  for (final action in ['purchase', 'restore']) {
    test(
      'successful $action invalidates CustomerInfo '
      'and re-registers to read tier',
      () async {
        final connection = connectCubit()
          ..serverUrlChanged('https://typed.example');
        await connection.connect();
        await revenueCat.initialize(apiKey: 'test');
        final repository = InMemorySubscriptionRepository();
        final paywall = PaywallCubit(
          identityStore: identity,
          purchasePackageUsecase: PurchasePackageUsecase(repository),
          restorePurchasesUsecase: RestorePurchasesUsecase(repository),
          refreshRegistration: () async {
            await revenueCat.invalidateCustomerInfoCache();
            await register(appVersion: '1.0');
          },
        );
        if (action == 'purchase') {
          const package = Package(
            'test',
            PackageType.annual,
            StoreProduct('test', 'Test', 'Test', 0, '', 'USD'),
            PresentedOfferingContext('test', null, null),
          );
          await paywall.upgradeToPro(
            storeCatalogEntryOf(package, offeringId: 'test'),
          );
        } else {
          await paywall.restorePurchases();
        }
        expect(
          sdkCalls.where((c) => c.method == 'invalidateCustomerInfoCache'),
          hasLength(1),
        );
        expect(requests.where((r) => r.method == 'PATCH'), hasLength(1));
        expect(requests.last.headers['authorization'], 'Bearer dv_registered');
        expect((await identity.readOrCreate()).tier, 'hosted');
        await paywall.close();
        await connection.close();
        await repository.dispose();
      },
    );
  }

  // How long the user stares at a free tier after paying. The purchase returns
  // before RevenueCat's webhook reaches the relay (api.md 4.3), so the first
  // re-registration reads the old tier and the app has to ask again.
  for (final lateBy in [2, 99]) {
    test(
      lateBy == 2
          ? 'a late webhook is picked up by a retry'
          : 'a webhook that never lands gives up without claiming paid',
      () async {
        freePatches = lateBy;
        final connection = connectCubit()
          ..serverUrlChanged('https://typed.example');
        await connection.connect();
        await revenueCat.initialize(apiKey: 'test');
        final repository = InMemorySubscriptionRepository();
        final paywall = PaywallCubit(
          identityStore: identity,
          purchasePackageUsecase: PurchasePackageUsecase(repository),
          restorePurchasesUsecase: RestorePurchasesUsecase(repository),
          // Four zero waits, so the test runs the real five tries instantly.
          tierRefreshWaits: const [
            Duration.zero,
            Duration.zero,
            Duration.zero,
            Duration.zero,
          ],
          refreshRegistration: () async {
            await revenueCat.invalidateCustomerInfoCache();
            await register(appVersion: '1.0');
          },
        );
        const package = Package(
          'test',
          PackageType.annual,
          StoreProduct('test', 'Test', 'Test', 0, '', 'USD'),
          PresentedOfferingContext('test', null, null),
        );
        await paywall.upgradeToPro(
          storeCatalogEntryOf(package, offeringId: 'test'),
        );

        if (lateBy == 2) {
          // Two PATCHes answered free, the third carried the new tier.
          expect(requests.where((r) => r.method == 'PATCH'), hasLength(3));
          expect(paywall.state.isPro, isTrue);
          expect((await identity.readOrCreate()).tier, 'hosted');
          expect(
            paywall.state.feedbackMessage,
            LocaleKeys.paywall_feedback_upgraded.tr(),
          );
        } else {
          // Five tries and no more, and the app says the plan has not
          // switched over rather than calling it an upgrade.
          expect(requests.where((r) => r.method == 'PATCH'), hasLength(5));
          expect(paywall.state.isPro, isFalse);
          expect((await identity.readOrCreate()).tier, 'free');
          expect(
            paywall.state.feedbackMessage,
            LocaleKeys.paywall_feedback_purchase_completed.tr(),
          );
        }
        await paywall.close();
        await connection.close();
        await repository.dispose();
      },
    );
  }
}
