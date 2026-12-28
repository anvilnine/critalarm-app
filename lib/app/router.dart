import 'dart:async';

import 'package:critalarm/app/di.dart';
import 'package:critalarm/app/popup_route_tracker.dart';
import 'package:critalarm/app/route_observer.dart';
import 'package:critalarm/app/shell/app_shell.dart';
import 'package:critalarm/core/access/feature_access.dart';
import 'package:critalarm/core/app_icon/app_icon_host.dart';
import 'package:critalarm/core/paywall/paywall_ask.dart';
import 'package:critalarm/core/paywall/paywall_build_mode.dart';
import 'package:critalarm/core/paywall/paywall_headline.dart';
import 'package:critalarm/core/paywall/paywall_intro.dart';
import 'package:critalarm/core/paywall/paywall_layout.dart';
import 'package:critalarm/core/paywall/paywall_outro.dart';
import 'package:critalarm/core/paywall/paywall_source.dart';
import 'package:critalarm/core/paywall/paywall_thanks.dart';
import 'package:critalarm/core/platform/platform_capabilities.dart';
import 'package:critalarm/core/push/push_deep_link.dart';
import 'package:critalarm/core/sound/own_sound_rule.dart';
import 'package:critalarm/core/sound/sound_host.dart';
import 'package:critalarm/design/ambient/ambient.dart';
import 'package:critalarm/design/components/pass_route.dart';
import 'package:critalarm/design/fold.dart';
import 'package:critalarm/design/gallery/gallery_screen.dart';
import 'package:critalarm/design/size_class.dart';
import 'package:critalarm/design/tokens/durations.dart';
import 'package:critalarm/features/account/presentation/account_screen.dart';
import 'package:critalarm/features/account/presentation/delete_account_screen.dart';
import 'package:critalarm/features/account/presentation/sign_in_methods_screen.dart';
import 'package:critalarm/features/history/presentation/history_screen.dart';
import 'package:critalarm/features/in_app_messages/domain/in_app_messages.dart';
import 'package:critalarm/features/incidents/presentation/alarm_loudness_screen.dart';
import 'package:critalarm/features/incidents/presentation/critical_alarm_screen.dart';
import 'package:critalarm/features/incidents/presentation/lock_screen.dart';
import 'package:critalarm/features/language/presentation/language_screen.dart';
import 'package:critalarm/features/local_reminders/presentation/confirm_ring_screen.dart';
import 'package:critalarm/features/local_reminders/presentation/local_reminder_lab_screen.dart';
import 'package:critalarm/features/local_reminders/presentation/local_reminder_settings_screen.dart';
import 'package:critalarm/features/onboarding/domain/flow/developer_onboarding.dart';
import 'package:critalarm/features/onboarding/presentation/cubits/notification_permissions_state.dart';
import 'package:critalarm/features/onboarding/presentation/flow/onboarding_step_registry.dart';
import 'package:critalarm/features/onboarding/presentation/onboarding_permissions_screen.dart';
import 'package:critalarm/features/onboarding/presentation/onboarding_shell.dart';
import 'package:critalarm/features/onboarding/presentation/widgets/onboarding_step_frame.dart';
import 'package:critalarm/features/paywall/domain/entities/paywall_benefit.dart';
import 'package:critalarm/features/paywall/domain/entities/paywall_product.dart';
import 'package:critalarm/features/paywall/domain/history_own.dart';
import 'package:critalarm/features/paywall/domain/paywall_lead.dart';
import 'package:critalarm/features/paywall/domain/paywall_leaving.dart';
import 'package:critalarm/features/paywall/presentation/layouts/kit/paywall_buy_cubit.dart';
import 'package:critalarm/features/paywall/presentation/layouts/kit/paywall_intro_registry.dart';
import 'package:critalarm/features/paywall/presentation/layouts/kit/paywall_layout_registry.dart';
import 'package:critalarm/features/paywall/presentation/layouts/kit/paywall_layouts_dev_screen.dart';
import 'package:critalarm/features/paywall/presentation/paywall_door.dart';
import 'package:critalarm/features/paywall/presentation/pro_welcome_screen.dart';
import 'package:critalarm/features/permissions/presentation/device_permissions_screen.dart';
import 'package:critalarm/features/reliability/domain/maker/maker_guide.dart';
import 'package:critalarm/features/reliability/presentation/maker/maker_guide_screen.dart';
import 'package:critalarm/features/reliability/presentation/reliability_screen.dart';
import 'package:critalarm/features/search/presentation/screens/docs_list_screen.dart';
import 'package:critalarm/features/settings/domain/personalize/pass_scope.dart';
import 'package:critalarm/features/settings/domain/usecases/import_sound_usecase.dart';
import 'package:critalarm/features/settings/presentation/about_screen.dart';
import 'package:critalarm/features/settings/presentation/access_lab_screen.dart';
import 'package:critalarm/features/settings/presentation/account_plan_screen.dart';
import 'package:critalarm/features/settings/presentation/alarm_debug_screen.dart';
import 'package:critalarm/features/settings/presentation/alarm_settings_screen.dart';
import 'package:critalarm/features/settings/presentation/app_icon_screen.dart';
import 'package:critalarm/features/settings/presentation/appearance_settings_screen.dart';
import 'package:critalarm/features/settings/presentation/cubits/alarm_debug_cubit.dart';
import 'package:critalarm/features/settings/presentation/developer_settings_screen.dart';
import 'package:critalarm/features/settings/presentation/dialog_sheet_gallery_screen.dart';
import 'package:critalarm/features/settings/presentation/face_gallery_screen.dart';
import 'package:critalarm/features/settings/presentation/help_feedback_screen.dart';
import 'package:critalarm/features/settings/presentation/personalize/challenge/challenge_pass_screen.dart';
import 'package:critalarm/features/settings/presentation/personalize/look/look_pass_screen.dart';
import 'package:critalarm/features/settings/presentation/personalize/passes/personalize_root_page.dart';
import 'package:critalarm/features/settings/presentation/personalize/personalize_screen.dart';
import 'package:critalarm/features/settings/presentation/personalize/widgets/widgets_pass_screen.dart';
import 'package:critalarm/features/settings/presentation/priorities_screen.dart';
import 'package:critalarm/features/settings/presentation/privacy_settings_screen.dart';
import 'package:critalarm/features/settings/presentation/ringing_faces_screen.dart';
import 'package:critalarm/features/settings/presentation/ringing_settings_screen.dart';
import 'package:critalarm/features/settings/presentation/server_settings_screen.dart';
import 'package:critalarm/features/settings/presentation/settings_screen.dart';
import 'package:critalarm/features/settings/presentation/sound_crop_screen.dart';
import 'package:critalarm/features/settings/presentation/sound_picker_screen.dart';
import 'package:critalarm/features/settings/presentation/sound_recorder_screen.dart';
import 'package:critalarm/features/topics/domain/tool_template.dart';
import 'package:critalarm/features/topics/domain/topic_alarm.dart';
import 'package:critalarm/features/topics/presentation/create_topic_screen.dart';
import 'package:critalarm/features/topics/presentation/home_screen.dart';
import 'package:critalarm/features/topics/presentation/pane_rules.dart';
import 'package:critalarm/features/topics/presentation/topic_detail_screen.dart';
import 'package:critalarm/features/topics/presentation/topic_messages_screen.dart';
import 'package:critalarm/features/topics/presentation/topic_tokens_screen.dart';
import 'package:critalarm/features/topics/presentation/widgets/home_widgets_sheet.dart';
import 'package:critalarm/features/weekly_check/presentation/weekly_check_rounds_screen.dart';
import 'package:fiam_custom_display/fiam_custom_display.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

/// Route names, so nothing navigates by a raw string.
abstract final class AppRoute {
  static const home = 'home';
  static const gallery = 'gallery';
  static const onboarding = 'onboarding';
  static const onboardingConnect = 'onboardingConnect';
  static const onboardingPermissions = 'onboardingPermissions';
  static const onboardingDenied = 'onboardingDenied';
  static const onboardingWelcome = 'onboardingWelcome';
  static const onboardingHowItRings = 'onboardingHowItRings';
  static const onboardingWidgets = 'onboardingWidgets';
  static const onboardingUse = 'onboardingUse';
  static const onboardingFirstTopic = 'onboardingFirstTopic';
  static const onboardingRealRing = 'onboardingRealRing';
  static const onboardingOffer = 'onboardingOffer';
  static const onboardingHookUp = 'onboardingHookUp';
  static const onboardingTest = 'onboardingTest';
  static const topics = 'topics';
  static const history = 'history';
  static const topicDetail = 'topicDetail';
  static const topicMessages = 'topicMessages';
  static const topicTokens = 'topicTokens';
  static const createTopic = 'createTopic';
  static const settings = 'settings';
  static const settingsDisconnected = 'settingsDisconnected';
  static const devicePermissions = 'devicePermissions';
  static const reliability = 'reliability';
  static const String makerGuide = makerGuideRouteName;
  static const weeklyCheckRounds = 'weeklyCheckRounds';
  static const soundPicker = 'soundPicker';
  static const soundCrop = 'soundCrop';
  static const soundRecord = 'soundRecord';
  static const alarmSettings = 'alarmSettings';
  static const priorities = 'priorities';
  static const docs = 'docs';
  static const serverSettings = 'serverSettings';
  static const account = 'account';
  static const deleteAccount = 'deleteAccount';
  static const joinCode = 'joinCode';
  static const signInMethods = 'signInMethods';
  static const ringingSettings = 'ringingSettings';
  static const helpFeedback = 'helpFeedback';
  static const privacySettings = 'privacySettings';
  static const appearanceSettings = 'appearanceSettings';
  static const languageSettings = 'languageSettings';
  static const personalize = 'personalize';
  static const personalizeLook = 'personalizeLook';
  static const topicLook = 'topicLook';
  static const topicChallenge = 'topicChallenge';
  static const personalizeChallenge = 'personalizeChallenge';
  static const personalizeWidgets = 'personalizeWidgets';
  static const appIcon = 'appIcon';
  static const localReminderSettings = 'localReminderSettings';
  static const about = 'about';
  static const developerSettings = 'developerSettings';
  static const alarmDebug = 'alarmDebug';
  static const dialogSheetGallery = 'dialogSheetGallery';
  static const faceGallery = 'faceGallery';
  static const ringingFaces = 'ringingFaces';
  static const localReminderLab = 'localReminderLab';
  static const accessLab = 'accessLab';
  static const paywall = 'paywall';
  static const paywallLayout = 'paywallLayout';
  static const paywallLayoutsDev = 'paywallLayoutsDev';
  static const proWelcome = 'proWelcome';
  static const alarm = 'alarm';
  static const incidentDetail = 'incidentDetail';
  static const lockScreen = 'lockScreen';
  static const testRing = 'testRing';
  static const alarmLoudness = 'alarmLoudness';
  static const askPermissions = 'askPermissions';
}

final _rootKey = GlobalKey<NavigatorState>();

/// Whether [matches] put a page on the root navigator, above the tabs: a
/// top-level route such as the ringing alarm, pushed or gone to. The tabs
/// themselves are a shell match, and a page pushed onto a tab is an
/// imperative match that holds a shell match.
bool _hasPageAboveShell(List<RouteMatchBase> matches) {
  for (final match in matches) {
    if (match is ImperativeRouteMatch) {
      if (_hasPageAboveShell(match.matches.matches)) return true;
    } else if (match is RouteMatch) {
      return true;
    }
  }
  return false;
}

/// The card a Personalize pass page grows from: the `PassOrigin` the root
/// passed as `extra`, or null when the page was opened another way (a deep
/// link, a restored route, a topic's own sound).
PassOrigin? _passOriginOf(GoRouterState state) {
  final extra = state.extra;
  return extra is PassOrigin ? extra : null;
}

/// Whether a developer can reach this build's paywall layouts: a debug
/// build, or one with Developer options. Both dart-defines are compile-time
/// constants, so a store build holds no developer page, and its layout
/// route draws only what the remote values send a user to.
const bool _isDeveloperPaywallBuild =
    kDebugMode || buildSkipsPaywall || buildHasPaywallLab;

/// Whether the page on top of [router] is a paywall. Every paywall is a
/// layout, so this is the layout route and no other.
bool paywallIsOnTop(GoRouter router) {
  final matches = router.routerDelegate.currentConfiguration;
  if (matches.isEmpty) return false;
  return matches.last.route.name == AppRoute.paywallLayout;
}

/// Pushes the paywall at [location], unless a paywall is already up: a
/// second one never stacks on the first. Answers whether it pushed.
bool openPaywallOnce(GoRouter router, String location) {
  if (paywallIsOnTop(router)) return false;
  unawaited(router.push<void>(location));
  return true;
}

GoRouter buildRouter({String initialLocation = '/'}) => GoRouter(
  navigatorKey: _rootKey,
  observers: [appRouteObserver, appPopupRoutes],
  initialLocation: initialLocation,
  // A critalarm:// data URI on a tap intent must never become a location the
  // router cannot match. Android stops Flutter passing it on (see
  // MainActivity.shouldHandleDeeplinking); this catches one that still does.
  redirect: (context, state) => PushDeepLink.fromAppUri(state.uri),
  routes: [
    // Creating a topic covers the display, so it is routed off the root
    // navigator and the tab bar goes with it.
    GoRoute(
      path: '/topics/new',
      parentNavigatorKey: _rootKey,
      name: AppRoute.createTopic,
      pageBuilder: (context, state) => AmbientPage(
        key: state.pageKey,
        // The form lifts up from just below while the tab shell sinks back
        // and fades, so the old screen hands off to the new one. Before, the
        // shell stayed fully drawn under the form until it was opaque, and
        // the two screens showed through each other. The ambient canvas sits
        // outside the navigator and morphs on under both.
        entrance: AmbientEntrance.lift,
        leavesTabBehind: true,
        transitionDuration: AppDurations.lift,
        reverseTransitionDuration: AppDurations.lift,
        // Opaque, so the shell is not drawn at all once it has faded out.
        opaque: true,
        child: CreateTopicScreen(
          initialTool: ToolTemplate.fromId(state.uri.queryParameters['tool']),
        ),
      ),
    ),
    // One screen, two jobs. No `topic` sets the default sound;
    // `?topic=<name>` sets that topic only. Neither ever reaches the server.
    // It covers the display and both Settings and a topic open it, so it sits
    // on the root navigator. Nested under `/settings` it dragged the shell to
    // the Settings tab, which swallowed the next Settings tap and left the
    // page alive in the inactive branch with its preview still playing.
    GoRoute(
      path: '/sounds',
      parentNavigatorKey: _rootKey,
      name: AppRoute.soundPicker,
      // The Sound pass grows into it from its card when the root pushes it
      // with the card's `PassOrigin` as `extra`. Any other way in (a deep
      // link, a topic's own sound) carries none and takes the shell's slide.
      pageBuilder: (context, state) {
        final topic = state.uri.queryParameters['topic'];
        return PassPage(
          key: state.pageKey,
          name: state.name,
          origin: _passOriginOf(state),
          child: SoundPickerScreen(
            topicName: topic != null && topic.isNotEmpty ? topic : null,
          ),
        );
      },
    ),
    // The cropper for a file the user just picked. The file travels as
    // `extra`, so a refresh on the web or a stray link arrives with none,
    // and the screen goes straight back. It also leaves when the platform
    // cannot import sounds. While own sounds are locked it never opens: the
    // sound list does, where every way in opens the paywall.
    GoRoute(
      path: '/sounds/crop',
      parentNavigatorKey: _rootKey,
      name: AppRoute.soundCrop,
      redirect: (context, state) => ownSoundsRouteRedirect(
        getIt<FeatureAccess>(),
        soundList: '/sounds',
      ),
      pageBuilder: (context, state) {
        final file = state.extra;
        return AmbientPage(
          key: state.pageKey,
          // Opaque, because a shared file opens it straight over the tab
          // shell, which does not fade out under an ambient page the way the
          // sound list does. The ambient backdrop sits outside the navigator,
          // so it still shows.
          opaque: true,
          child: SoundCropScreen(file: file is PickedSoundFile ? file : null),
        );
      },
    ),
    // The recorder. Once a clip is recorded the same route shows the
    // cropper for it, so back from the cropper lands on the sound list.
    // Leaves at once where the platform cannot import sounds, and while
    // own sounds are locked.
    GoRoute(
      path: '/sounds/record',
      parentNavigatorKey: _rootKey,
      name: AppRoute.soundRecord,
      redirect: (context, state) async =>
          (await getIt<SoundHost>().capabilities()).canImportSounds
          ? ownSoundsRouteRedirect(
              getIt<FeatureAccess>(),
              soundList: '/sounds',
            )
          : '/sounds',
      pageBuilder: (context, state) => AmbientPage(
        key: state.pageKey,
        opaque: true,
        child: const SoundRecorderScreen(),
      ),
    ),
    // The Look and Wake-up challenge pages for one topic: the Personalize
    // pages with the scope of `?topic=<name>`. Without a topic they are the
    // pages Personalize opens, for the whole phone. A topic is reached from
    // two tabs, so these sit on the root navigator like `/sounds`, and the
    // page grows out of the card that pushes it with a `PassOrigin`.
    GoRoute(
      path: '/look',
      parentNavigatorKey: _rootKey,
      name: AppRoute.topicLook,
      pageBuilder: (context, state) => PassPage(
        key: state.pageKey,
        name: state.name,
        origin: _passOriginOf(state),
        child: LookPassScreen(
          scope: passScopeFromQuery(state.uri.queryParameters['topic']),
        ),
      ),
    ),
    GoRoute(
      path: '/challenge',
      parentNavigatorKey: _rootKey,
      name: AppRoute.topicChallenge,
      pageBuilder: (context, state) => PassPage(
        key: state.pageKey,
        name: state.name,
        origin: _passOriginOf(state),
        child: ChallengePassScreen(
          scope: passScopeFromQuery(state.uri.queryParameters['topic']),
        ),
      ),
    ),
    // The icon picker covers the display like creating a topic, so the tab
    // bar goes away. It sits on the root navigator at the top level, not under
    // `/settings/appearance`, for the reason given above `/sounds`. Only where
    // the platform can change its icon: the web cannot, so Appearance has no
    // row for it there and a typed URL lands back on Appearance.
    GoRoute(
      path: '/app-icon',
      parentNavigatorKey: _rootKey,
      name: AppRoute.appIcon,
      redirect: (context, state) async =>
          await getIt<AppIconHost>().canChangeAppIcon()
          ? null
          : '/settings/appearance',
      // The App icon pass grows into it from its card, as /sounds does.
      pageBuilder: (context, state) => PassPage(
        key: state.pageKey,
        name: state.name,
        origin: _passOriginOf(state),
        child: const AppIconScreen(),
      ),
    ),
    // The three root destinations live inside the shell, so the floating tab
    // bar stays on screen and each tab keeps its own back stack. Anything that
    // must cover the whole display is routed outside it.
    StatefulShellRoute.indexedStack(
      // The shell fades and drifts out under a Settings screen the way the
      // Topics list does under a Topic. See `TabShellPage`.
      pageBuilder: (context, state, navigationShell) => TabShellPage(
        key: state.pageKey,
        child: AppShell(navigationShell: navigationShell),
      ),
      branches: [
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: '/',
              name: AppRoute.home,
              pageBuilder: (context, state) => AmbientPage(
                key: state.pageKey,
                child: const HomeScreen(),
              ),
              routes: [
                GoRoute(
                  path: 'topics/:name',
                  name: AppRoute.topicDetail,
                  pageBuilder: (context, state) {
                    final name = state.pathParameters['name'] ?? '';
                    // `?curl=1` comes from the silent topic reminder's "Get
                    // curl line": the token sheet opens as the screen does.
                    final startCurlFlow =
                        state.uri.queryParameters['curl'] == '1';
                    // On an expanded window the topic opens in Home's detail
                    // pane, beside the list: this page is a see-through
                    // stand-in that hands the topic to the pane once it is
                    // the page in front (at once, or on the way back from
                    // Messages or Tokens). With a page over the tabs, such
                    // as the ringing alarm, the topic opens as a page of its
                    // own and the alarm stays put.
                    final isCurlTopic =
                        startCurlFlow &&
                        state.uri.path == state.matchedLocation;
                    if (!isCurlTopic &&
                        opensTopicInHomePane(
                          AppSize.of(context),
                          AppFold.of(context),
                          hasPageAboveShell: _hasPageAboveShell(
                            GoRouter.of(
                              context,
                            ).routerDelegate.currentConfiguration.matches,
                          ),
                        )) {
                      return PaneHandOffPage<void>(
                        key: state.pageKey,
                        child: HomePaneHandOff(topicName: name),
                      );
                    }
                    return AmbientPage(
                      key: state.pageKey,
                      child: TopicDetailScreen(
                        topicName: name,
                        startCurlFlow: startCurlFlow,
                      ),
                    );
                  },
                  routes: [
                    // The pages under a topic are opaque: on a wide window a
                    // link opens them over the hand-off page, which leaves
                    // Home and its pane drawn behind them.
                    //
                    // The topic screen shows only the newest message so its
                    // acknowledge button stays on screen. The rest are here.
                    GoRoute(
                      path: 'messages',
                      name: AppRoute.topicMessages,
                      pageBuilder: (context, state) {
                        final name = state.pathParameters['name'] ?? '';
                        return AmbientPage(
                          key: state.pageKey,
                          opaque: true,
                          child: TopicMessagesScreen(topicName: name),
                        );
                      },
                    ),
                    // The topic's tokens. `?curl=1` is the silent topic
                    // reminder's "Get curl line": the New token sheet opens
                    // as the page does, with the name filled in.
                    GoRoute(
                      path: 'tokens',
                      name: AppRoute.topicTokens,
                      pageBuilder: (context, state) {
                        final name = state.pathParameters['name'] ?? '';
                        return AmbientPage(
                          key: state.pageKey,
                          opaque: true,
                          child: TopicTokensScreen(
                            topicName: name,
                            startCurlFlow:
                                state.uri.queryParameters['curl'] == '1',
                          ),
                        );
                      },
                    ),
                    GoRoute(
                      path: 'sounds',
                      name: 'homeTopicSounds',
                      pageBuilder: (context, state) {
                        final name = state.pathParameters['name'] ?? '';
                        return AmbientPage(
                          key: state.pageKey,
                          opaque: true,
                          child: SoundPickerScreen(topicName: name),
                        );
                      },
                    ),
                  ],
                ),
              ],
            ),
          ],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: '/history',
              name: AppRoute.history,
              pageBuilder: (context, state) => AmbientPage(
                key: state.pageKey,
                child: const HistoryScreen(),
              ),
              routes: [
                GoRoute(
                  path: 'topics/:name',
                  name: 'historyTopicDetail',
                  pageBuilder: (context, state) {
                    final name = state.pathParameters['name'] ?? '';
                    // The alarm that was tapped. A link carries none, and
                    // the page is then the topic's own.
                    final alarm = state.extra;
                    return AmbientPage(
                      key: state.pageKey,
                      child: TopicDetailScreen(
                        topicName: name,
                        alarm: alarm is TopicAlarm ? alarm : null,
                      ),
                    );
                  },
                  routes: [
                    GoRoute(
                      path: 'messages',
                      name: 'historyTopicMessages',
                      pageBuilder: (context, state) {
                        final name = state.pathParameters['name'] ?? '';
                        return AmbientPage(
                          key: state.pageKey,
                          opaque: true,
                          child: TopicMessagesScreen(topicName: name),
                        );
                      },
                    ),
                    GoRoute(
                      path: 'tokens',
                      name: 'historyTopicTokens',
                      pageBuilder: (context, state) {
                        final name = state.pathParameters['name'] ?? '';
                        return AmbientPage(
                          key: state.pageKey,
                          opaque: true,
                          child: TopicTokensScreen(
                            topicName: name,
                            startCurlFlow:
                                state.uri.queryParameters['curl'] == '1',
                          ),
                        );
                      },
                    ),
                    GoRoute(
                      path: 'sounds',
                      name: 'historyTopicSounds',
                      pageBuilder: (context, state) {
                        final name = state.pathParameters['name'] ?? '';
                        return AmbientPage(
                          key: state.pageKey,
                          opaque: true,
                          child: SoundPickerScreen(topicName: name),
                        );
                      },
                    ),
                  ],
                ),
              ],
            ),
          ],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: '/settings',
              name: AppRoute.settings,
              pageBuilder: (context, state) {
                final isDisconnected =
                    state.uri.queryParameters['disconnected'] == 'true';
                return AmbientPage(
                  key: state.pageKey,
                  child: SettingsScreen(forceDisconnected: isDisconnected),
                );
              },
              // Every sub-page sits on the root navigator, above the floating
              // tab bar, so its + and search buttons are gone. Opaque, for the
              // reason given on `/app-icon`. Create-topic and search do not
              // belong on a page like Delete account. Each one sets
              // `leavesTabBehind`, so the shell under it fades and drifts out
              // as a Topic does over the Topics list. Without it the shell
              // stood fully drawn until the page was opaque.
              routes: [
                GoRoute(
                  path: 'disconnected',
                  name: AppRoute.settingsDisconnected,
                  pageBuilder: (context, state) => AmbientPage(
                    key: state.pageKey,
                    child: const SettingsScreen(
                      forceDisconnected: true,
                    ),
                  ),
                ),
                GoRoute(
                  path: 'permissions',
                  parentNavigatorKey: _rootKey,
                  name: AppRoute.devicePermissions,
                  pageBuilder: (context, state) => AmbientPage(
                    key: state.pageKey,
                    opaque: true,
                    leavesTabBehind: true,
                    child: const DevicePermissionsScreen(),
                  ),
                ),
                GoRoute(
                  path: 'reliability',
                  parentNavigatorKey: _rootKey,
                  name: AppRoute.reliability,
                  pageBuilder: (context, state) => AmbientPage(
                    key: state.pageKey,
                    opaque: true,
                    leavesTabBehind: true,
                    child: const ReliabilityScreen(),
                  ),
                  routes: [
                    GoRoute(
                      path: 'maker',
                      parentNavigatorKey: _rootKey,
                      name: AppRoute.makerGuide,
                      pageBuilder: (context, state) => AmbientPage(
                        key: state.pageKey,
                        opaque: true,
                        child: const MakerGuideScreen(),
                      ),
                    ),
                    GoRoute(
                      path: 'checks',
                      parentNavigatorKey: _rootKey,
                      name: AppRoute.weeklyCheckRounds,
                      pageBuilder: (context, state) => AmbientPage(
                        key: state.pageKey,
                        opaque: true,
                        child: const WeeklyCheckRoundsScreen(),
                      ),
                    ),
                  ],
                ),
                GoRoute(
                  path: 'alarms',
                  parentNavigatorKey: _rootKey,
                  name: AppRoute.alarmSettings,
                  pageBuilder: (context, state) => AmbientPage(
                    key: state.pageKey,
                    opaque: true,
                    leavesTabBehind: true,
                    child: const AlarmSettingsScreen(),
                  ),
                ),
                // What priorities 1 to 5 do on this phone. A browser has no
                // push and no alarm, so a typed URL there lands on Settings.
                GoRoute(
                  path: 'priorities',
                  parentNavigatorKey: _rootKey,
                  name: AppRoute.priorities,
                  redirect: (context, state) =>
                      getIt<PlatformCapabilities>().canRunAlarm
                      ? null
                      : '/settings',
                  pageBuilder: (context, state) => AmbientPage(
                    key: state.pageKey,
                    opaque: true,
                    leavesTabBehind: true,
                    child: const PrioritiesScreen(),
                  ),
                ),
                // The bundled docs index as a list. Settings > Help opens it,
                // and search can link here.
                GoRoute(
                  path: 'docs',
                  parentNavigatorKey: _rootKey,
                  name: AppRoute.docs,
                  pageBuilder: (context, state) => AmbientPage(
                    key: state.pageKey,
                    opaque: true,
                    leavesTabBehind: true,
                    child: const DocsListScreen(),
                  ),
                ),
                GoRoute(
                  path: 'server',
                  parentNavigatorKey: _rootKey,
                  name: AppRoute.serverSettings,
                  pageBuilder: (context, state) => AmbientPage(
                    key: state.pageKey,
                    opaque: true,
                    leavesTabBehind: true,
                    child: const ServerSettingsScreen(),
                  ),
                ),
                // Account and plan, which the card on top of Settings opens.
                // The plan and Pro show on every server. The account part
                // shows only where the server has accounts, so a self-hosted
                // server gets the plan alone. A Local Reminder that asks to
                // sign in still lands here.
                GoRoute(
                  path: 'account',
                  parentNavigatorKey: _rootKey,
                  name: AppRoute.account,
                  pageBuilder: (context, state) => AmbientPage(
                    key: state.pageKey,
                    opaque: true,
                    leavesTabBehind: true,
                    child: const AccountPlanScreen(),
                  ),
                  routes: [
                    GoRoute(
                      path: 'join-code',
                      parentNavigatorKey: _rootKey,
                      name: AppRoute.joinCode,
                      pageBuilder: (context, state) => AmbientPage(
                        key: state.pageKey,
                        opaque: true,
                        child: const JoinCodeScreen(),
                      ),
                    ),
                    GoRoute(
                      path: 'sign-in-methods',
                      parentNavigatorKey: _rootKey,
                      name: AppRoute.signInMethods,
                      pageBuilder: (context, state) => AmbientPage(
                        key: state.pageKey,
                        opaque: true,
                        child: const SignInMethodsScreen(),
                      ),
                    ),
                    // Its own route rather than a dialog: there is too much
                    // to read before erasing an account.
                    GoRoute(
                      path: 'delete',
                      parentNavigatorKey: _rootKey,
                      name: AppRoute.deleteAccount,
                      pageBuilder: (context, state) => AmbientPage(
                        key: state.pageKey,
                        opaque: true,
                        child: const DeleteAccountScreen(),
                      ),
                    ),
                  ],
                ),
                GoRoute(
                  path: 'personalize',
                  parentNavigatorKey: _rootKey,
                  name: AppRoute.personalize,
                  pageBuilder: (context, state) => PersonalizeRootPage(
                    key: state.pageKey,
                    name: state.name,
                    child: const PersonalizeScreen(),
                  ),
                  // The pass pages. The root pushes one with the tapped
                  // card's `PassOrigin` as `extra`, and the page grows out of
                  // the card. Sound and App icon are `/sounds` and
                  // `/app-icon`. A deep link has no origin and the page
                  // takes the shell's slide. None of these redirects for a
                  // plan: a tag never closes a door.
                  routes: [
                    GoRoute(
                      path: 'look',
                      parentNavigatorKey: _rootKey,
                      name: AppRoute.personalizeLook,
                      pageBuilder: (context, state) => PassPage(
                        key: state.pageKey,
                        name: state.name,
                        origin: _passOriginOf(state),
                        child: const LookPassScreen(),
                      ),
                    ),
                    GoRoute(
                      path: 'challenge',
                      parentNavigatorKey: _rootKey,
                      name: AppRoute.personalizeChallenge,
                      pageBuilder: (context, state) => PassPage(
                        key: state.pageKey,
                        name: state.name,
                        origin: _passOriginOf(state),
                        child: const ChallengePassScreen(),
                      ),
                    ),
                    GoRoute(
                      path: 'widgets',
                      parentNavigatorKey: _rootKey,
                      name: AppRoute.personalizeWidgets,
                      // Web and desktop have no home screen widgets.
                      redirect: (context, state) =>
                          homeWidgetsStepsFor(
                                getIt<PlatformCapabilities>().platform,
                              ) ==
                              null
                          ? '/settings/personalize'
                          : null,
                      pageBuilder: (context, state) => PassPage(
                        key: state.pageKey,
                        name: state.name,
                        origin: _passOriginOf(state),
                        child: const WidgetsPassScreen(),
                      ),
                    ),
                  ],
                ),
                // The ring switches, with links to the default sound and to
                // Priorities.
                GoRoute(
                  path: 'ringing',
                  parentNavigatorKey: _rootKey,
                  name: AppRoute.ringingSettings,
                  pageBuilder: (context, state) => AmbientPage(
                    key: state.pageKey,
                    opaque: true,
                    leavesTabBehind: true,
                    child: const RingingSettingsScreen(),
                  ),
                ),
                // Feature Guides, the docs, the forms, a problem report and
                // the store listing.
                GoRoute(
                  path: 'help',
                  parentNavigatorKey: _rootKey,
                  name: AppRoute.helpFeedback,
                  pageBuilder: (context, state) => AmbientPage(
                    key: state.pageKey,
                    opaque: true,
                    leavesTabBehind: true,
                    child: const HelpFeedbackScreen(),
                  ),
                ),
                GoRoute(
                  path: 'appearance',
                  parentNavigatorKey: _rootKey,
                  name: AppRoute.appearanceSettings,
                  pageBuilder: (context, state) => AmbientPage(
                    key: state.pageKey,
                    opaque: true,
                    leavesTabBehind: true,
                    child: const AppearanceSettingsScreen(),
                  ),
                ),
                GoRoute(
                  path: 'language',
                  parentNavigatorKey: _rootKey,
                  name: AppRoute.languageSettings,
                  pageBuilder: (context, state) => AmbientPage(
                    key: state.pageKey,
                    opaque: true,
                    leavesTabBehind: true,
                    child: const LanguageScreen(),
                  ),
                ),
                GoRoute(
                  path: 'privacy',
                  parentNavigatorKey: _rootKey,
                  name: AppRoute.privacySettings,
                  pageBuilder: (context, state) => AmbientPage(
                    key: state.pageKey,
                    opaque: true,
                    leavesTabBehind: true,
                    child: const PrivacySettingsScreen(),
                  ),
                ),
                GoRoute(
                  path: 'local-reminders',
                  parentNavigatorKey: _rootKey,
                  name: AppRoute.localReminderSettings,
                  pageBuilder: (context, state) => AmbientPage(
                    key: state.pageKey,
                    opaque: true,
                    leavesTabBehind: true,
                    child: const LocalReminderSettingsScreen(),
                  ),
                ),
                GoRoute(
                  path: 'about',
                  parentNavigatorKey: _rootKey,
                  name: AppRoute.about,
                  pageBuilder: (context, state) => AmbientPage(
                    key: state.pageKey,
                    opaque: true,
                    leavesTabBehind: true,
                    child: const AboutScreen(),
                  ),
                ),
                // Only reachable in builds made with
                // --dart-define=SKIP_PAYWALL=true, where Settings shows the
                // row that leads here.
                GoRoute(
                  path: 'developer',
                  parentNavigatorKey: _rootKey,
                  name: AppRoute.developerSettings,
                  pageBuilder: (context, state) => AmbientPage(
                    key: state.pageKey,
                    opaque: true,
                    leavesTabBehind: true,
                    child: const DeveloperSettingsScreen(),
                  ),
                  routes: [
                    // The page that lists every layout. A store build holds
                    // no such route.
                    if (_isDeveloperPaywallBuild)
                      GoRoute(
                        path: 'paywall-layouts',
                        parentNavigatorKey: _rootKey,
                        name: AppRoute.paywallLayoutsDev,
                        pageBuilder: (context, state) => AmbientPage(
                          key: state.pageKey,
                          opaque: true,
                          child: const PaywallLayoutsDevScreen(),
                        ),
                      ),
                    // The Plans and features lab. It writes the developer
                    // plan switches, which only a build that skips the
                    // store has, so a store build holds no such route.
                    if (buildSkipsPaywall)
                      GoRoute(
                        path: 'access',
                        parentNavigatorKey: _rootKey,
                        name: AppRoute.accessLab,
                        pageBuilder: (context, state) => AmbientPage(
                          key: state.pageKey,
                          opaque: true,
                          child: const AccessLabScreen(),
                        ),
                      ),
                    GoRoute(
                      path: 'dialog-sheet',
                      parentNavigatorKey: _rootKey,
                      name: AppRoute.dialogSheetGallery,
                      pageBuilder: (context, state) => AmbientPage(
                        key: state.pageKey,
                        opaque: true,
                        child: const DialogSheetGalleryScreen(),
                      ),
                    ),
                    GoRoute(
                      path: 'faces',
                      parentNavigatorKey: _rootKey,
                      name: AppRoute.faceGallery,
                      pageBuilder: (context, state) => AmbientPage(
                        key: state.pageKey,
                        opaque: true,
                        child: const FaceGalleryScreen(),
                      ),
                    ),
                    GoRoute(
                      path: 'ringing-faces',
                      parentNavigatorKey: _rootKey,
                      name: AppRoute.ringingFaces,
                      pageBuilder: (context, state) => AmbientPage(
                        key: state.pageKey,
                        opaque: true,
                        child: const RingingFacesScreen(),
                      ),
                    ),
                    GoRoute(
                      path: 'local-reminders',
                      parentNavigatorKey: _rootKey,
                      name: AppRoute.localReminderLab,
                      pageBuilder: (context, state) => AmbientPage(
                        key: state.pageKey,
                        opaque: true,
                        child: const LocalReminderLabScreen(),
                      ),
                    ),
                    GoRoute(
                      path: 'alarm',
                      parentNavigatorKey: _rootKey,
                      name: AppRoute.alarmDebug,
                      pageBuilder: (context, state) => AmbientPage(
                        key: state.pageKey,
                        opaque: true,
                        child: BlocProvider(
                          create: (_) => getIt<AlarmDebugCubit>(),
                          child: const AlarmDebugScreen(),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ],
        ),
      ],
    ),
    GoRoute(
      path: '/home',
      redirect: (context, state) => '/',
    ),
    GoRoute(
      path: '/topics',
      name: AppRoute.topics,
      redirect: (context, state) => '/',
    ),
    GoRoute(
      path: paywallPath,
      name: AppRoute.paywall,
      // The path reminders, the settings search index and a locked home
      // screen widget build raw. It draws nothing of its own: it always
      // opens the layout for its `?source=`. A missing or unknown source
      // reads as direct.
      redirect: (context, state) =>
          resolvePaywallLocation(state.uri.toString()),
    ),
    // One paywall layout, selling Hosted or Pro. Every opener asks the
    // paywall door for its location. Developer options and the capture tool
    // open any layout.
    GoRoute(
      path: paywallLayoutPath,
      name: AppRoute.paywallLayout,
      parentNavigatorKey: _rootKey,
      pageBuilder: (context, state) {
        final query = state.uri.queryParameters;
        final intro =
            PaywallIntroId.fromKey(query['intro']) ??
            paywallIntroInLayoutValue(state.pathParameters['layout']) ??
            PaywallIntroId.none;
        // An intro that plays cuts in: no slide, so its first frame is on
        // screen at once. Going back keeps the slow slide.
        final cutsIn = paywallRouteCutsIn(
          intro,
          isBuilt: paywallIntroIsBuilt(intro),
        );
        return AmbientPage(
          key: state.pageKey,
          opaque: true,
          transitionDuration: cutsIn ? Duration.zero : AppDurations.slow,
          child: PaywallLayoutScreen(
            // An unknown key draws the fallback layout. The key the false
            // alarm had as a layout opens that one, with the intro.
            layout:
                PaywallLayoutId.fromKey(state.pathParameters['layout']) ??
                paywallFallbackLayout,
            intro: intro,
            lead: paywallLeadFromQuery(query),
            headline: PaywallHeadlineVariant.parse(query['headline']),
            leaving: PaywallLeaving.fromQuery(query),
            ask: PaywallAsk.parse(query['ask']),
            // The person's own rows are read only for a history lead.
            historyOwn:
                paywallLeadFromQuery(query)?.benefit == PaywallBenefitId.history
                ? HistoryOwn.fromQuery(query)
                : null,
            thanks:
                PaywallThanksId.fromKey(query['thanks']) ??
                PaywallThanksId.none,
            outro:
                PaywallOutroId.fromKey(query['outro']) ?? PaywallOutroId.none,
            // The developer picker's "Open it". A store build never reads it.
            isTryOut: _isDeveloperPaywallBuild && query['try'] == paywallTryOut,
            product: PaywallProduct.parse(query['product']),
            source: PaywallSource.parse(query['source']),
            sourceWire: query['source'],
            // The two developer views. A store build reads neither.
            demoStatus: _isDeveloperPaywallBuild
                ? PaywallBuyStatus.values.asNameMap()[query['state']]
                : null,
            // A user sees what this build has. Only the developer page and
            // the capture tool ask for the list with what is not built yet.
            showsUnbuilt:
                _isDeveloperPaywallBuild &&
                query['benefits'] == paywallAllBenefits,
          ),
        );
      },
    ),
    // Where a purchase lands. Replaces the paywall so Back never returns to
    // it.
    GoRoute(
      path: '/paywall/success',
      name: AppRoute.proWelcome,
      pageBuilder: (context, state) => AmbientPage(
        key: state.pageKey,
        child: const ProWelcomeScreen(),
      ),
    ),
    // Health's "Turn on" for a permission the user was never asked. The
    // onboarding prompt screen, on its own, outside the onboarding flow.
    GoRoute(
      path: '/permissions/ask',
      name: AppRoute.askPermissions,
      pageBuilder: (context, state) => AmbientPage(
        key: state.pageKey,
        // A tab opens it, so the tab leaves with it. See `/ring`.
        opaque: true,
        leavesTabBehind: true,
        child: const OnboardingPermissionsScreen(standalone: true),
      ),
    ),
    // Both "Ring me now" paths land here: the fire drill reminder and the
    // quick action. It covers the display, so it sits on the root navigator.
    GoRoute(
      path: '/ring',
      name: AppRoute.testRing,
      pageBuilder: (context, state) => AmbientPage(
        key: state.pageKey,
        // Home and Settings push it over their tab. The page has no ground of
        // its own (the ambient canvas is outside the navigator), so without
        // these the tab stays drawn behind it.
        opaque: true,
        leavesTabBehind: true,
        child: const ConfirmRingScreen(),
      ),
    ),
    // "No" under "Loud enough?" after a test alarm. iPhone only: Android
    // sets the alarm volume itself, so anywhere else a typed URL goes Home.
    GoRoute(
      path: '/alarm-loudness',
      name: AppRoute.alarmLoudness,
      redirect: (context, state) =>
          getIt<PlatformCapabilities>().isIos ? null : '/',
      pageBuilder: (context, state) => AmbientPage(
        key: state.pageKey,
        // It opens over the alarm screen, which must not show through.
        opaque: true,
        child: const AlarmLoudnessScreen(),
      ),
    ),
    // Debug builds only. Nothing in the shipping UI links here, and a store
    // reviewer who finds a reachable screen the app never mentions calls it a
    // hidden feature.
    if (kDebugMode)
      GoRoute(
        path: '/gallery',
        name: AppRoute.gallery,
        pageBuilder: (context, state) => AmbientPage(
          key: state.pageKey,
          child: GalleryScreen(
            showInAppMessage: getIt.isRegistered<InAppMessages>()
                ? FiamCustomDisplay.instance.displayMessage
                : null,
          ),
        ),
      ),
    ShellRoute(
      builder: (context, state, child) => OnboardingShell(
        state: state,
        child: child,
      ),
      routes: [
        // One route per setup step that has a screen. The registry holds
        // the path and the screen, so a new step is added there.
        for (final step in OnboardingStepRegistry.entries)
          if (step.route != null && step.screen != null)
            GoRoute(
              path: step.route!,
              name: step.routeName,
              // The gate holds a step that needs the server back while a
              // connect is still running behind the user. The frame makes
              // the system back gesture follow the Back rule.
              //
              // The shell slides and fades one step out and the next one
              // in, both ways, so the page itself changes at once.
              pageBuilder: (context, state) => AmbientPage(
                key: state.pageKey,
                transitionDuration: Duration.zero,
                reverseTransitionDuration: Duration.zero,
                child: OnboardingStepFrame(
                  child: OnboardingStepGate(
                    builder: (context) => step.screen!(context, state),
                  ),
                ),
              ),
            ),
        // Two more doors into the permissions screen.
        GoRoute(
          path: '/onboarding/denied',
          name: AppRoute.onboardingDenied,
          pageBuilder: (context, state) => AmbientPage(
            key: state.pageKey,
            transitionDuration: Duration.zero,
            reverseTransitionDuration: Duration.zero,
            child: const OnboardingStepFrame(
              child: OnboardingPermissionsScreen(
                initialStep: NotificationPermissionStep.denied,
              ),
            ),
          ),
        ),
        GoRoute(
          path: '/onboarding/permissions',
          name: AppRoute.onboardingPermissions,
          pageBuilder: (context, state) => AmbientPage(
            key: state.pageKey,
            transitionDuration: Duration.zero,
            reverseTransitionDuration: Duration.zero,
            child: const OnboardingStepFrame(
              child: OnboardingPermissionsScreen(),
            ),
          ),
        ),
      ],
    ),
    GoRoute(
      path: '/alarm',
      name: AppRoute.alarm,
      pageBuilder: (context, state) => AmbientPage(
        key: state.pageKey,
        opaque: true,
        child: const CriticalAlarmScreen(),
      ),
    ),
    GoRoute(
      path: '/incidents/:id',
      name: AppRoute.incidentDetail,
      pageBuilder: (context, state) {
        final id = state.pathParameters['id'];
        return AmbientPage(
          key: state.pageKey,
          opaque: true,
          child: CriticalAlarmScreen(
            incidentId: id,
            // A native Done button opened it. See `PushDeepLink.fromDone`.
            cameFromDone: PushDeepLink.cameFromDone(state.uri),
            // A developer build can look at one screen with made-up values.
            previewsFirstToolAcked:
                buildHasOnboardingDeveloperTools &&
                state.uri.queryParameters[CriticalAlarmScreen.previewParam] ==
                    CriticalAlarmScreen.previewFirstToolAcked,
          ),
        );
      },
    ),
    GoRoute(
      path: '/lockscreen',
      name: AppRoute.lockScreen,
      pageBuilder: (context, state) => AmbientPage(
        key: state.pageKey,
        opaque: true,
        child: const LockScreen(),
      ),
    ),
  ],
);

/// The page `/topics/<name>` puts on the Home branch while it hands the topic
/// to Home's detail pane: see-through, with no transition of its own, and
/// one Home never transitions to. See [PaneHandOffRoute].
class PaneHandOffPage<T> extends Page<T> {
  const PaneHandOffPage({required this.child, super.key});

  final Widget child;

  @override
  Route<T> createRoute(BuildContext context) =>
      PaneHandOffRoute<T>(settings: this, child: child);
}

/// The route of a [PaneHandOffPage]. It lives for a frame or two and draws
/// nothing, so the page under it must not move for it. A page route under
/// a new page route runs its exit transition (Home's fade and drift) on the
/// new route's clock, and with no transition that clock jumps to the end
/// for a frame: Home would blink out. Saying no to [canTransitionFrom] keeps
/// that clock at rest for the route below.
class PaneHandOffRoute<T> extends PageRoute<T> {
  PaneHandOffRoute({required this.child, super.settings});

  final Widget child;

  @override
  bool get opaque => false;

  @override
  Color? get barrierColor => null;

  @override
  String? get barrierLabel => null;

  @override
  bool get maintainState => true;

  @override
  Duration get transitionDuration => Duration.zero;

  @override
  Duration get reverseTransitionDuration => Duration.zero;

  @override
  bool canTransitionFrom(TransitionRoute<dynamic> previousRoute) => false;

  @override
  bool canTransitionTo(TransitionRoute<dynamic> nextRoute) => false;

  @override
  Widget buildPage(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
  ) => child;
}
