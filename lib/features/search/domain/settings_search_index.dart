import 'package:critalarm/core/paywall/paywall_source.dart';
import 'package:critalarm/gen/locale_keys.g.dart';
import 'package:flutter/foundation.dart';

/// One thing under Settings that search can take the user to.
///
/// Holds translation keys, not translated text, so this list stays free of
/// Flutter and easy_localization. The cubit translates when it builds results.
@immutable
class SettingsDestination {
  const SettingsDestination({
    required this.id,
    required this.routePath,
    required this.titleKey,
    required this.parentTitleKey,
    this.keywords = const <String>[],
    this.devOnly = false,
    this.hiddenWhenSelfHosted = false,
  });

  final String id;

  /// Where tapping goes. Several rows share a screen, which is fine: search
  /// gets the user to the right page, and the row is in front of them there.
  final String routePath;

  final String titleKey;

  /// The screen this lives on, drawn as the grey line under the title.
  final String parentTitleKey;

  /// Plain words a user might type instead of the row's own wording.
  /// Lowercase. Never shown.
  final List<String> keywords;

  /// Only in a build that skips the paywall, matching the Settings screen.
  final bool devOnly;

  /// Leads to a plan, a purchase or the way off them. A self-hosted server
  /// has no plans, so Settings does not draw the row and search must not
  /// find it.
  final bool hiddenWhenSelfHosted;
}

/// Everything under Settings that search can reach.
///
/// Add a row here when you add a row to a settings screen. Nothing generates
/// this, so a new setting is unsearchable until it is listed.
abstract final class SettingsSearchIndex {
  static final List<SettingsDestination> all = <SettingsDestination>[
    // The top level screens.
    const SettingsDestination(
      id: 'reliability',
      routePath: '/settings/reliability',
      titleKey: LocaleKeys.reliability_title,
      parentTitleKey: LocaleKeys.nav_settings,
      keywords: <String>[
        'reliability',
        'health',
        'wake',
        'test',
        'ring a test',
        'push',
        'update',
        'will it wake me',
      ],
    ),
    // The permission rows on the Reliability screen open this screen.
    const SettingsDestination(
      id: 'permissions',
      routePath: '/settings/permissions',
      titleKey: LocaleKeys.device_permissions_title,
      parentTitleKey: LocaleKeys.reliability_title,
      keywords: <String>[
        'permissions',
        'notifications',
        'battery',
        'critical alerts',
        // The screen used to be called Health. Never shown, so someone who
        // remembers the old name still finds it.
        'health',
      ],
    ),
    const SettingsDestination(
      id: 'server',
      routePath: '/settings/server',
      titleKey: LocaleKeys.settings_server_row_title,
      parentTitleKey: LocaleKeys.nav_settings,
      keywords: <String>[
        'server',
        'connection',
        'url',
        'token',
        'disconnect',
        'self hosted',
      ],
    ),
    const SettingsDestination(
      id: 'privacy',
      routePath: '/settings/privacy',
      titleKey: LocaleKeys.settings_privacy_row_title,
      parentTitleKey: LocaleKeys.nav_settings,
      keywords: <String>['privacy', 'analytics', 'crash', 'telemetry', 'data'],
    ),
    // The docs list under Help. The About screen keeps its own docs link.
    const SettingsDestination(
      id: 'docs',
      routePath: '/settings/docs',
      titleKey: LocaleKeys.docs_list_title,
      parentTitleKey: LocaleKeys.settings_help_feedback_title,
      keywords: <String>['docs', 'documentation', 'help', 'guide', 'manual'],
    ),
    const SettingsDestination(
      id: 'about',
      routePath: '/settings/about',
      titleKey: LocaleKeys.settings_about_row_title,
      parentTitleKey: LocaleKeys.nav_settings,
      keywords: <String>['about', 'version', 'licence', 'license', 'github'],
    ),
    const SettingsDestination(
      id: 'developer',
      routePath: '/settings/developer',
      titleKey: LocaleKeys.settings_developer_row_title,
      parentTitleKey: LocaleKeys.settings_about_header,
      keywords: <String>['developer', 'debug'],
      devOnly: true,
    ),
    const SettingsDestination(
      id: 'account_plan',
      routePath: '/settings/account',
      titleKey: LocaleKeys.settings_account_plan_title,
      parentTitleKey: LocaleKeys.nav_settings,
      keywords: <String>[
        'account',
        'sign in',
        'sign out',
        'login',
        'join code',
        'delete account',
        'plan',
      ],
    ),
    const SettingsDestination(
      id: 'ringing',
      routePath: '/settings/ringing',
      titleKey: LocaleKeys.settings_ringing_title,
      parentTitleKey: LocaleKeys.nav_settings,
      keywords: <String>[
        'ringing',
        'ring',
        'vibrate',
        'vibration',
        'bright',
        'brightness',
        'screen',
      ],
    ),
    const SettingsDestination(
      id: 'help_feedback',
      routePath: '/settings/help',
      titleKey: LocaleKeys.settings_help_feedback_title,
      parentTitleKey: LocaleKeys.nav_settings,
      keywords: <String>[
        'help',
        'feedback',
        'feature guides',
        'tour',
        'walkthrough',
        'report',
        'rate',
        'review',
      ],
    ),

    const SettingsDestination(
      id: 'personalize',
      routePath: '/settings/personalize',
      titleKey: LocaleKeys.personalize_title,
      parentTitleKey: LocaleKeys.nav_settings,
      keywords: <String>[
        'personalize',
        'personalise',
        'customize',
        'customise',
        'preview',
        'alarm screen',
        'sound',
        'widgets',
        'app icon',
        'look',
      ],
    ),

    // Rows that live inside one of those screens.
    const SettingsDestination(
      id: 'alarm_sound',
      routePath: '/sounds',
      titleKey: LocaleKeys.settings_alarm_sound_row_title,
      parentTitleKey: LocaleKeys.personalize_title,
      keywords: <String>[
        'sound',
        'ringtone',
        'tone',
        'siren',
        'noise',
        'record',
        'voice memo',
        'alarm',
        'ring',
        'volume',
        // The built-in emergency sounds.
        'emergency',
        'klaxon',
        'sos',
        'beeper',
        'horn',
        'bell',
      ],
    ),
    const SettingsDestination(
      id: 'priorities',
      routePath: '/settings/priorities',
      titleKey: LocaleKeys.settings_priorities_row_title,
      parentTitleKey: LocaleKeys.settings_ringing_title,
      keywords: <String>[
        'priority',
        'priorities',
        'p1',
        'p2',
        'p3',
        'p4',
        'p5',
        'level',
        'critical',
        'alarm',
        'ring',
        'what rings',
        'time sensitive',
      ],
    ),
    // 'quiet_hours', 'critical_rings' and 'escalation_call' are out while
    // their rows are off the alarm settings screen. Searching for them would
    // land on a screen that no longer shows them.
    const SettingsDestination(
      id: 'analytics',
      routePath: '/settings/privacy',
      titleKey: LocaleKeys.settings_analytics_title,
      parentTitleKey: LocaleKeys.settings_privacy_header,
      keywords: <String>['analytics', 'usage', 'tracking', 'opt out'],
    ),
    const SettingsDestination(
      id: 'crash_reports',
      routePath: '/settings/privacy',
      titleKey: LocaleKeys.settings_crash_reports_title,
      parentTitleKey: LocaleKeys.settings_privacy_header,
      keywords: <String>['crash', 'bug', 'reporting', 'diagnostics'],
    ),
    const SettingsDestination(
      id: 'theme',
      routePath: '/settings/appearance',
      titleKey: LocaleKeys.settings_theme_header,
      parentTitleKey: LocaleKeys.settings_appearance_header,
      keywords: <String>[
        'theme',
        'dark',
        'light',
        'dark mode',
        'appearance',
        'colour',
        'color',
      ],
    ),
    const SettingsDestination(
      id: 'app-icon',
      routePath: '/settings/appearance',
      titleKey: LocaleKeys.settings_app_icon_row_title,
      parentTitleKey: LocaleKeys.settings_appearance_header,
      keywords: <String>[
        'icon',
        'app icon',
        'home screen',
        'crown',
        'shades',
        'cloud',
        'hosted',
      ],
    ),
    const SettingsDestination(
      id: 'storage-delete-after',
      routePath: '/settings/alarms',
      titleKey: LocaleKeys.settings_storage_delete_after_title,
      parentTitleKey: LocaleKeys.settings_storage_header,
      keywords: <String>[
        'storage',
        'delete',
        'auto delete',
        'keep',
        'history',
        'space',
      ],
    ),
    const SettingsDestination(
      id: 'storage-keep-critical',
      routePath: '/settings/alarms',
      titleKey: LocaleKeys.settings_storage_keep_critical_title,
      parentTitleKey: LocaleKeys.settings_storage_header,
      keywords: <String>[
        'critical',
        'priority 5',
        'p5',
        'keep forever',
        'storage',
      ],
    ),
    SettingsDestination(
      id: 'plan',
      routePath: paywallLocation(PaywallSource.settingsSearch),
      titleKey: LocaleKeys.settings_plan_header,
      parentTitleKey: LocaleKeys.nav_settings,
      keywords: const <String>[
        'plan',
        'cloud',
        'hosted',
        'free',
        'upgrade',
        'subscription',
        'billing',
        'pay',
      ],
      hiddenWhenSelfHosted: true,
    ),
    // The row under Pro on Account and plan. A phone on its own server does
    // not draw it.
    const SettingsDestination(
      id: 'own_server',
      routePath: '/settings/account',
      titleKey: LocaleKeys.settings_own_server_row_title,
      parentTitleKey: LocaleKeys.settings_account_plan_title,
      keywords: <String>[
        'own server',
        'self host',
        'self-host',
        'selfhost',
        'self hosted',
        'docker',
      ],
      hiddenWhenSelfHosted: true,
    ),
    // The Pro row sits under the plan card on Account and plan. Pro is
    // bought in the app, so an own server finds it too.
    const SettingsDestination(
      id: 'pro',
      routePath: '/settings/account',
      titleKey: LocaleKeys.settings_pro_title,
      parentTitleKey: LocaleKeys.settings_account_plan_title,
      keywords: <String>[
        'pro',
        'looks',
        'own sound',
        'widgets',
        'one time',
        'purchase',
        'buy',
      ],
    ),
    const SettingsDestination(
      id: 'version',
      routePath: '/settings/about',
      titleKey: LocaleKeys.settings_about_version_label,
      parentTitleKey: LocaleKeys.settings_about_header,
      keywords: <String>['version', 'build number'],
    ),
    const SettingsDestination(
      id: 'licence',
      routePath: '/settings/about',
      titleKey: LocaleKeys.settings_about_license_label,
      parentTitleKey: LocaleKeys.settings_about_header,
      keywords: <String>['licence', 'license', 'gpl', 'open source'],
    ),
    const SettingsDestination(
      id: 'docs_link',
      routePath: '/settings/about',
      titleKey: LocaleKeys.settings_about_docs_label,
      parentTitleKey: LocaleKeys.settings_about_header,
      keywords: <String>['docs', 'documentation', 'help', 'guide', 'manual'],
    ),
    const SettingsDestination(
      id: 'github',
      routePath: '/settings/about',
      titleKey: LocaleKeys.settings_about_github_label,
      parentTitleKey: LocaleKeys.settings_about_header,
      keywords: <String>['github', 'source', 'code', 'repo'],
    ),
    const SettingsDestination(
      id: 'issues',
      routePath: '/settings/about',
      titleKey: LocaleKeys.settings_about_issues_label,
      parentTitleKey: LocaleKeys.settings_about_header,
      keywords: <String>['issue', 'bug report', 'feedback', 'support'],
    ),
    const SettingsDestination(
      id: 'developer_pro',
      routePath: '/settings/developer',
      titleKey: LocaleKeys.settings_developer_pro_title,
      parentTitleKey: LocaleKeys.settings_developer_header,
      keywords: <String>['pro toggle', 'fake subscription', 'debug'],
      devOnly: true,
    ),
  ];

  /// The rows a given build should search. A release build never offers the
  /// developer screen, so it must never find it either.
  ///
  /// [isSelfHosted] leaves out the rows that lead to a plan.
  static List<SettingsDestination> forBuild({
    required bool includeDevOnly,
    bool isSelfHosted = false,
  }) {
    return <SettingsDestination>[
      for (final destination in all)
        if ((includeDevOnly || !destination.devOnly) &&
            !(isSelfHosted && destination.hiddenWhenSelfHosted))
          destination,
    ];
  }
}
