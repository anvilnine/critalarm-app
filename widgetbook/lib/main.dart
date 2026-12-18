import 'package:critalarm/app/state/topics_cubit.dart';
import 'package:critalarm/core/l10n/app_locales.dart';
import 'package:critalarm/design/design.dart';
import 'package:critalarm_widgetbook/easy_locale_addon.dart';
import 'package:critalarm_widgetbook/fakes.dart';
import 'package:critalarm_widgetbook/main.directories.g.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:widgetbook/widgetbook.dart';
import 'package:widgetbook_annotation/widgetbook_annotation.dart' as widgetbook;

/// The app's translations, from the critalarm package's own assets.
const _translations = 'packages/critalarm/assets/translations';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  for (final locale in shippedLocales) {
    await initializeDateFormatting(locale.toString());
  }
  await EasyLocalization.ensureInitialized();
  registerWidgetbookFakes();
  runApp(
    EasyLocalization(
      supportedLocales: shippedLocales,
      fallbackLocale: const Locale('en'),
      startLocale: const Locale('en'),
      saveLocale: false,
      path: _translations,
      child: const WidgetbookApp(),
    ),
  );
}

@widgetbook.App()
class WidgetbookApp extends StatelessWidget {
  const WidgetbookApp({super.key});

  @override
  Widget build(BuildContext context) {
    return Widgetbook.material(
      directories: directories,
      appBuilder: _appBuilder,
      addons: [
        // Outermost first: the device sets the screen size and insets, and
        // the text scale then applies inside it.
        ViewportAddon(const [
          IosViewports.iPhone13,
          IosViewports.iPhoneSE,
          IosViewports.iPhone13Mini,
          IosViewports.iPhone13ProMax,
          IosViewports.iPadPro11Inches,
          AndroidViewports.samsungGalaxyS20,
          AndroidViewports.samsungGalaxyA50,
          AndroidViewports.mediumTablet,
          MacosViewports.macbookPro,
          _phoneOnItsSide,
          _coverScreen,
          Viewports.none,
        ]),
        TextScaleAddon(min: 1, max: 3, divisions: 8),
        MaterialThemeAddon(
          themes: [
            WidgetbookTheme(name: 'Light', data: buildLightTheme()),
            WidgetbookTheme(name: 'Dark', data: buildDarkTheme()),
          ],
        ),
        EasyLocaleAddon(locales: shippedLocales),
        InspectorAddon(),
      ],
    );
  }
}

/// A phone held sideways, for the sideways ringing layout.
const _phoneOnItsSide = ViewportData(
  name: 'Phone on its side',
  width: 844,
  height: 390,
  pixelRatio: 3,
  platform: TargetPlatform.iOS,
  safeAreas: EdgeInsets.only(left: 47, right: 47, bottom: 21),
);

/// A flip phone's cover screen, about as tall as it is wide, for the cover
/// ringing layout.
const _coverScreen = ViewportData(
  name: 'Flip phone cover',
  width: 384,
  height: 412,
  pixelRatio: 2.5,
  platform: TargetPlatform.android,
);

/// The app around each use case: the language easy_localization is on, and
/// the topics list the acknowledged screen reads.
Widget _appBuilder(BuildContext context, Widget child) {
  return BlocProvider<TopicsCubit>(
    create: (_) => FakeTopicsCubit(),
    child: MaterialApp(
      debugShowCheckedModeBanner: false,
      localizationsDelegates: context.localizationDelegates,
      supportedLocales: context.supportedLocales,
      locale: context.locale,
      theme: buildLightTheme(),
      home: Material(child: child),
    ),
  );
}
