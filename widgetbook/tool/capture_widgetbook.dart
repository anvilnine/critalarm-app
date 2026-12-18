// Draws Widgetbook use cases off the device and lays them out on contact
// sheets, one PNG per sheet. Run from widgetbook/:
//
//   fvm flutter test tool/capture_widgetbook.dart
//
// It pumps the real use case builders, the same functions Widgetbook shows,
// inside a WidgetbookScope whose knob values are set per cell. Around each
// one it sets the device (size, safe areas, a fold for book and tabletop),
// the text scale, light or dark, and the language. Animations are off, so
// every cell is a still.
//
// Defines, all optional:
//   USE_CASE=alarm/today/ringingscreen/ringing  the use case, by its path in
//              Widgetbook (the URL's `path=`). A path that matches nothing
//              prints every path there is.
//   PLAN=matrix       one sheet per device: every alarm look down, light and
//              dark at text 1, 1.3 and 2 across.
//   PLAN=bottom-bars  the matrix for both bars, plus extra sheets: a setup
//              test, a long message on a phone on its side, and the
//              languages with the longest button labels.
//   PLAN=presets      one sheet of single cells in the Standard look at
//              text 1, one per entry in PRESETS, on the first device.
//   PRESETS=disk|checkout@dark|disk@se   the entries for PLAN=presets,
//              split by `|`. Each is a value of the "Report (proposed
//              field)" knob, matched by its start, then `@dark` for the
//              dark theme and `@<device id>` for another device.
//   DEVICES=se,large  only these devices. Ids: se, iphone13, large,
//              sideways, ipad, cover, book, tabletop. Default: all but
//              iphone13.
//   BARS=a,b          one matrix sheet per bottom bar, through the
//              "Bottom bar" knob. Default: none, the use case's own.
//   KNOBS=Title=Disk full;Other open alarms=2   more knob values, by label.
//   CELL_SCALE=0.5    how big a cell is drawn on the sheet, against one
//              logical pixel. Keeps a sheet under about 2 MB.
//   OUT=build/widgetbook_shots   where the sheets go. A `.txt` beside each
//              sheet lists every layout error by cell.
//
// A cell that raised a layout error (an overflow, say) gets a red frame and
// its error under it. The sheet is written either way, and the run fails at
// the end if any cell had one.
//
// The ringing face picks one of its styles at random each time it is drawn,
// so two runs differ in the face and nothing else.
//
// Developer tool, not shipped.
// ignore_for_file: avoid_print, depend_on_referenced_packages
// Reads the use case table and fakes the preferences store, as a test may.
// ignore_for_file: invalid_use_of_internal_member
// ignore_for_file: invalid_use_of_visible_for_testing_member

import 'dart:io';
import 'dart:ui' as ui;

import 'package:critalarm/app/state/topics_cubit.dart';
import 'package:critalarm/core/l10n/app_locales.dart';
import 'package:critalarm/design/design.dart';
import 'package:critalarm/features/incidents/domain/alarm_bar.dart';
import 'package:critalarm/features/incidents/presentation/alarm_style/alarm_styles.dart';
import 'package:critalarm_widgetbook/fakes.dart';
import 'package:critalarm_widgetbook/fixtures/alarm_report_fixture.dart';
import 'package:critalarm_widgetbook/main.directories.g.dart';
import 'package:critalarm_widgetbook/use_cases/alarm_screens.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:easy_localization/src/easy_localization_controller.dart';
import 'package:easy_localization/src/localization.dart';
import 'package:easy_localization/src/translations.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:widgetbook/widgetbook.dart';

import '../../tool/capture_fonts.dart';

const _useCasePath = String.fromEnvironment(
  'USE_CASE',
  defaultValue: 'alarm/today/ringingscreen/ringing',
);
const _plan = String.fromEnvironment('PLAN', defaultValue: 'matrix');
const _devicesDefine = String.fromEnvironment('DEVICES');
const _barsDefine = String.fromEnvironment('BARS');
const _knobsDefine = String.fromEnvironment('KNOBS');
const _cellScaleDefine = String.fromEnvironment(
  'CELL_SCALE',
  defaultValue: '0.5',
);
const _presetsDefine = String.fromEnvironment('PRESETS');
const _out = String.fromEnvironment(
  'OUT',
  defaultValue: 'build/widgetbook_shots',
);

/// The app's translations, from the critalarm package's own assets.
const _translations = 'packages/critalarm/assets/translations';

/// The knob labels the alarm use cases share.
const _lookKnob = 'Alarm look';
const _barKnob = 'Bottom bar';

/// One screen to draw a use case on.
@immutable
class _Device {
  const _Device(
    this.id,
    this.name,
    this.size, {
    this.insets = EdgeInsets.zero,
    this.foldX,
    this.foldY,
    this.platform = TargetPlatform.iOS,
  });

  final String id;
  final String name;
  final Size size;
  final EdgeInsets insets;

  /// A half-opened fold running top to bottom at this x: book.
  final double? foldX;

  /// A half-opened fold running left to right at this y: tabletop.
  final double? foldY;

  final TargetPlatform platform;

  /// The fold as the platform reports it: a line, in logical pixels.
  List<ui.DisplayFeature> get features {
    final Rect line;
    if (foldX != null) {
      line = Rect.fromLTWH(foldX!, 0, 0, size.height);
    } else if (foldY != null) {
      line = Rect.fromLTWH(0, foldY!, size.width, 0);
    } else {
      return const [];
    }
    return [
      ui.DisplayFeature(
        bounds: line,
        type: ui.DisplayFeatureType.fold,
        state: ui.DisplayFeatureState.postureHalfOpened,
      ),
    ];
  }

  String get title => '$name, ${size.width.round()} x ${size.height.round()}';
}

/// The fold sizes are the ones `tool/capture_responsive_matrix.dart` uses.
const _allDevices = <_Device>[
  _Device(
    'se',
    'iPhone SE',
    Size(375, 667),
    insets: EdgeInsets.only(top: 20),
  ),
  _Device(
    'iphone13',
    'iPhone 13',
    Size(390, 844),
    insets: EdgeInsets.only(top: 47, bottom: 34),
  ),
  _Device(
    'large',
    'Large phone',
    Size(430, 932),
    insets: EdgeInsets.only(top: 59, bottom: 34),
  ),
  _Device(
    'sideways',
    'Phone on its side',
    Size(844, 390),
    insets: EdgeInsets.only(left: 47, right: 47, bottom: 21),
  ),
  _Device(
    'ipad',
    'iPad Pro 11',
    Size(834, 1194),
    insets: EdgeInsets.only(top: 24, bottom: 20),
  ),
  _Device(
    'cover',
    'Flip phone cover',
    Size(384, 412),
    platform: TargetPlatform.android,
  ),
  _Device(
    'book',
    'Galaxy Fold held as a book',
    Size(690, 829),
    foldX: 345,
    platform: TargetPlatform.android,
  ),
  _Device(
    'tabletop',
    'Pixel Fold on a table',
    Size(841, 701),
    foldY: 350,
    platform: TargetPlatform.android,
  ),
];

_Device _device(String id) => _allDevices.firstWhere((d) => d.id == id);

/// One drawing on a sheet.
@immutable
class _Cell {
  const _Cell({
    required this.caption,
    required this.device,
    this.isDark = false,
    this.scale = 1,
    this.knobs = const {},
    this.locale = const Locale('en'),
  });

  final String caption;
  final _Device device;
  final bool isDark;
  final double scale;
  final Map<String, String> knobs;
  final Locale locale;
}

/// One contact sheet: cells in rows of [columns].
@immutable
class _Sheet {
  const _Sheet(this.file, this.title, this.columns, this.cells);

  final String file;
  final String title;
  final int columns;
  final List<_Cell> cells;
}

List<String> _list(String define) =>
    define.split(',').map((s) => s.trim()).where((s) => s.isNotEmpty).toList();

/// `Label=value;Label=value` from KNOBS.
Map<String, String> get _extraKnobs => {
  for (final pair in _knobsDefine.split(';'))
    if (pair.contains('='))
      pair.substring(0, pair.indexOf('=')).trim(): pair
          .substring(pair.indexOf('=') + 1)
          .trim(),
};

AlarmBar _bar(String id) => AlarmBar.values.byName(id);

String _scaleText(double scale) =>
    scale == scale.roundToDouble() ? '${scale.round()}' : '$scale';

/// Every alarm look down, light and dark at text 1, 1.3 and 2 across.
_Sheet _matrix(_Device device, {AlarmBar? bar}) {
  final barKnobs = bar == null
      ? <String, String>{}
      : {_barKnob: alarmBarLabel(bar)};
  return _Sheet(
    '${bar == null ? '' : 'bar-${bar.name}-'}${device.id}',
    [
      if (bar != null) 'Bar ${alarmBarLabel(bar)}',
      device.title,
    ].join('   |   '),
    6,
    [
      for (final style in alarmStyles)
        for (final isDark in [false, true])
          for (final scale in [1.0, 1.3, 2.0])
            _Cell(
              caption:
                  '${style.id.name}, ${isDark ? 'dark' : 'light'}, '
                  'text ${_scaleText(scale)}',
              device: device,
              isDark: isDark,
              scale: scale,
              knobs: {
                ..._extraKnobs,
                ...barKnobs,
                _lookKnob: style.id.name,
              },
            ),
    ],
  );
}

const _longTitle =
    'Primary database in eu-west-1 is not answering and the read replicas '
    'are falling behind';
const _longBody =
    'Health check failed 3 times in a row on db-1. Replication lag is 94 s '
    'and climbing. Writes are queued on the API and the queue is at 12,400 '
    'jobs. The failover to db-2 did not start because the last snapshot is '
    'older than the safety window. Page the on-call database owner and hold '
    'all deploys until the primary answers again. Runbook: db/failover.md, '
    'section 4. Dashboard: grafana prod-db overview.';

/// The extra sheets PLAN=bottom-bars adds after the matrices.
List<_Sheet> _bottomBarExtras() {
  final se = _device('se');
  final sideways = _device('sideways');
  String bar(AlarmBar b) => 'bar ${b.name.toUpperCase()}';
  return [
    _Sheet('extra-setup-test', 'Setup test: no Read message button', 4, [
      for (final b in AlarmBar.values)
        for (final (device, isDark, scale) in [
          (se, false, 1.0),
          (se, true, 2.0),
          (sideways, false, 1.0),
        ])
          _Cell(
            caption:
                '${bar(b)}, ${device.name}, ${isDark ? 'dark' : 'light'}, '
                'text ${_scaleText(scale)}',
            device: device,
            isDark: isDark,
            scale: scale,
            knobs: {_barKnob: alarmBarLabel(b), 'Setup test': 'true'},
          ),
    ]),
    _Sheet(
      'extra-long-message-sideways',
      'Long message, ${sideways.title}',
      3,
      [
        for (final b in AlarmBar.values)
          for (final (isDark, scale) in [
            (false, 1.0),
            (true, 1.3),
            (false, 2.0),
          ])
            _Cell(
              caption:
                  '${bar(b)}, ${isDark ? 'dark' : 'light'}, '
                  'text ${_scaleText(scale)}',
              device: sideways,
              isDark: isDark,
              scale: scale,
              knobs: {
                _barKnob: alarmBarLabel(b),
                'Title': _longTitle,
                'Body': _longBody,
              },
            ),
      ],
    ),
    _Sheet(
      'extra-languages-se',
      'Longest button labels (de, fr, uk), ${se.title}',
      6,
      [
        for (final b in AlarmBar.values)
          for (final language in ['de', 'fr', 'uk'])
            for (final scale in [1.3, 2.0])
              _Cell(
                caption: '${bar(b)}, $language, text ${_scaleText(scale)}',
                device: se,
                scale: scale,
                locale: Locale(language),
                knobs: {_barKnob: alarmBarLabel(b)},
              ),
      ],
    ),
  ];
}

/// The knob the new alarm layouts read their made-up report from.
const _reportKnob = 'Report (proposed field)';

/// The report preset whose label starts with [start].
String _presetLabel(String start) => AlarmReportPreset.values
    .map((p) => p.label)
    .firstWhere((l) => l.startsWith(start), orElse: () => start);

/// One cell per PRESETS entry, in the Standard look at text 1.
_Sheet _presets(_Device first) {
  final cells = <_Cell>[];
  for (final entry in _presetsDefine.split('|')) {
    if (entry.trim().isEmpty) continue;
    final parts = entry.trim().split('@');
    final name = parts.first;
    var device = first;
    var isDark = false;
    for (final tag in parts.skip(1)) {
      if (tag == 'dark') {
        isDark = true;
      } else {
        device = _device(tag);
      }
    }
    cells.add(
      _Cell(
        caption: [
          name,
          if (isDark) 'dark',
          if (device != first) device.name,
        ].join(', '),
        device: device,
        isDark: isDark,
        knobs: {
          ..._extraKnobs,
          _reportKnob: _presetLabel(name),
          _lookKnob: alarmStyles.first.id.name,
        },
      ),
    );
  }
  return _Sheet('presets-${first.id}', first.title, 4, cells);
}

List<_Sheet> _sheets() {
  final ids = _list(_devicesDefine);
  final devices = ids.isEmpty
      ? _allDevices.where((d) => d.id != 'iphone13').toList()
      : ids.map(_device).toList();
  final bars = _list(_barsDefine).map(_bar).toList();
  switch (_plan) {
    case 'presets':
      return [_presets(devices.first)];
    case 'matrix':
      return [
        for (final device in devices)
          if (bars.isEmpty)
            _matrix(device)
          else
            for (final bar in bars) _matrix(device, bar: bar),
      ];
    case 'bottom-bars':
      return [
        for (final bar in bars.isEmpty ? AlarmBar.values : bars)
          for (final device in devices) _matrix(device, bar: bar),
        ..._bottomBarExtras(),
      ];
  }
  throw ArgumentError(
    'PLAN=$_plan is not one of matrix, bottom-bars, presets',
  );
}

/// The translations of each language a sheet asks for, loaded once.
final _loaded = <Locale, (Translations?, Translations?)>{};

Future<void> _loadLocale(Locale locale) async {
  if (_loaded.containsKey(locale)) return;
  final controller = EasyLocalizationController(
    forceLocale: locale,
    supportedLocales: shippedLocales,
    fallbackLocale: const Locale('en'),
    path: _translations,
    useOnlyLangCode: false,
    useFallbackTranslations: true,
    saveLocale: false,
    assetLoader: const RootBundleAssetLoader(),
    onLoadError: (e) => throw e,
  );
  await controller.loadTranslations();
  _loaded[locale] = (controller.translations, controller.fallbackTranslations);
}

void _useLocale(Locale locale) {
  final (translations, fallback) = _loaded[locale]!;
  Localization.load(
    locale,
    translations: translations,
    fallbackTranslations: fallback,
  );
}

/// The app's families have no Cyrillic, Greek or CJK letters. A phone
/// falls back to its own system fonts for those, through the `sans-serif`
/// and `monospace` fallbacks in the app's text styles. A test has no system
/// fonts, so this registers the Mac's own under those names, when it has
/// them. Elsewhere those letters draw as boxes.
Future<void> _loadSystemFallbacks() async {
  const fallbacks = {
    'sans-serif': '/System/Library/Fonts/Supplemental/Arial Unicode.ttf',
    'monospace': '/System/Library/Fonts/Supplemental/Courier New.ttf',
  };
  for (final MapEntry(key: family, value: path) in fallbacks.entries) {
    final file = File(path);
    if (!file.existsSync()) {
      print('warning: $path is missing, $family letters may draw as boxes');
      continue;
    }
    final bytes = await file.readAsBytes();
    await (FontLoader(
      family,
    )..addFont(Future.value(ByteData.view(bytes.buffer)))).load();
  }
}

/// The use case and its app around it, the way Widgetbook's own app
/// builder and addons draw it.
Widget _app({
  required _Cell cell,
  required WidgetbookState state,
  required WidgetbookUseCase useCase,
  required GlobalKey boundary,
}) {
  final theme = (cell.isDark ? buildDarkTheme() : buildLightTheme()).copyWith(
    platform: cell.device.platform,
  );
  return WidgetbookScope(
    state: state,
    child: BlocProvider<TopicsCubit>(
      create: (_) => FakeTopicsCubit(),
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        supportedLocales: shippedLocales,
        locale: cell.locale,
        theme: theme,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: TextScaler.linear(cell.scale),
            disableAnimations: true,
          ),
          child: RepaintBoundary(key: boundary, child: child),
        ),
        home: Material(child: Builder(builder: useCase.builder)),
      ),
    ),
  );
}

/// What a drawn cell left behind.
class _Shot {
  _Shot(this.cell, this.image, this.errors);

  final _Cell cell;
  final ui.Image image;
  final List<String> errors;
}

ui.Paragraph _text(
  String text,
  double width, {
  double size = 15,
  Color color = const Color(0xFF1C1B1A),
  FontWeight weight = FontWeight.w500,
  int maxLines = 2,
}) {
  final builder =
      ui.ParagraphBuilder(
          ui.ParagraphStyle(
            fontFamily: 'Instrument Sans',
            fontSize: size,
            fontWeight: weight,
            maxLines: maxLines,
            ellipsis: '...',
          ),
        )
        ..pushStyle(ui.TextStyle(color: color))
        ..addText(text);
  return builder.build()..layout(ui.ParagraphConstraints(width: width));
}

/// The sheet as a PNG: a title, then the cells in rows, each with its
/// caption under it.
Future<List<int>> _compose(_Sheet sheet, List<_Shot> shots) async {
  const pad = 16.0;
  const gap = 14.0;
  const captionHeight = 44.0;
  const titleHeight = 48.0;
  final cellWidth = shots
      .map((s) => s.image.width.toDouble())
      .reduce((a, b) => a > b ? a : b);
  final cellHeight = shots
      .map((s) => s.image.height.toDouble())
      .reduce((a, b) => a > b ? a : b);
  final columns = sheet.columns.clamp(1, shots.length);
  final rows = (shots.length / columns).ceil();
  final width = pad * 2 + columns * cellWidth + (columns - 1) * gap;
  final height =
      pad * 2 + titleHeight + rows * (cellHeight + captionHeight + gap) - gap;

  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder)
    ..drawRect(
      Rect.fromLTWH(0, 0, width, height),
      Paint()..color = const Color(0xFFF2EFE8),
    )
    ..drawParagraph(
      _text(sheet.title, width - pad * 2, size: 22, weight: FontWeight.w700),
      const Offset(pad, pad),
    );
  for (var i = 0; i < shots.length; i++) {
    final shot = shots[i];
    final x = pad + (i % columns) * (cellWidth + gap);
    final y =
        pad + titleHeight + (i ~/ columns) * (cellHeight + captionHeight + gap);
    final rect = Rect.fromLTWH(
      x,
      y,
      shot.image.width.toDouble(),
      shot.image.height.toDouble(),
    );
    canvas
      ..drawImage(shot.image, rect.topLeft, Paint())
      ..drawRect(
        rect,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = shot.errors.isEmpty ? 1 : 5
          ..color = shot.errors.isEmpty
              ? const Color(0x33000000)
              : const Color(0xFFD7263D),
      );
    final caption = shot.errors.isEmpty
        ? _text(shot.cell.caption, cellWidth)
        : _text(
            '${shot.cell.caption}: ${shot.errors.first}',
            cellWidth,
            color: const Color(0xFFD7263D),
            weight: FontWeight.w700,
          );
    canvas.drawParagraph(caption, Offset(x, y + cellHeight + 6));
  }
  final image = await recorder.endRecording().toImage(
    width.ceil(),
    height.ceil(),
  );
  final png = await image.toByteData(format: ui.ImageByteFormat.png);
  return png!.buffer.asUint8List();
}

void main() {
  final cellScale = double.parse(_cellScaleDefine);
  final sheets = _sheets();
  late final WidgetbookRoot root;
  late final WidgetbookUseCase useCase;
  final failures = <String>[];

  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await EasyLocalization.ensureInitialized();
    registerWidgetbookFakes();
    root = WidgetbookRoot(children: directories);
    final found = root.table[_useCasePath];
    if (found == null) {
      throw ArgumentError(
        'USE_CASE=$_useCasePath matches no use case. Paths:\n'
        '${root.table.keys.join('\n')}',
      );
    }
    useCase = found;
    final locales = {for (final s in sheets) ...s.cells.map((c) => c.locale)};
    for (final locale in locales) {
      await initializeDateFormatting(locale.toString());
      await _loadLocale(locale);
    }
    await loadAppFonts();
    await _loadSystemFallbacks();
  });

  for (final sheet in sheets) {
    testWidgets('sheet ${sheet.file}', (tester) async {
      final shots = <_Shot>[];
      for (final cell in sheet.cells) {
        final errors = <String>[];
        final oldHandler = FlutterError.onError;
        FlutterError.onError = (details) =>
            errors.add(details.exceptionAsString().split('\n').first);

        const dpr = 2.0;
        final device = cell.device;
        tester.view
          ..physicalSize = device.size * dpr
          ..devicePixelRatio = dpr
          ..padding = FakeViewPadding(
            left: device.insets.left * dpr,
            top: device.insets.top * dpr,
            right: device.insets.right * dpr,
            bottom: device.insets.bottom * dpr,
          )
          ..viewPadding = FakeViewPadding(
            left: device.insets.left * dpr,
            top: device.insets.top * dpr,
            right: device.insets.right * dpr,
            bottom: device.insets.bottom * dpr,
          )
          ..displayFeatures = device.features;
        _useLocale(cell.locale);

        final state = WidgetbookState(
          root: root,
          path: _useCasePath,
          previewMode: true,
          queryParams: {'knobs': FieldCodec.encodeQueryGroup(cell.knobs)},
        );
        final boundary = GlobalKey();
        debugDisableShadows = false;
        try {
          await tester.pumpWidget(
            _app(
              cell: cell,
              state: state,
              useCase: useCase,
              boundary: boundary,
            ),
          );
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 300));
          await tester.pump(const Duration(milliseconds: 300));
          final image = await tester.runAsync(
            () =>
                (boundary.currentContext!.findRenderObject()!
                        as RenderRepaintBoundary)
                    .toImage(pixelRatio: cellScale),
          );
          shots.add(_Shot(cell, image!, errors));
          // Drop the tree, and let any timer it started run out.
          await tester.pumpWidget(const SizedBox.shrink());
          await tester.pump(const Duration(seconds: 5));
        } finally {
          debugDisableShadows = true;
          FlutterError.onError = oldHandler;
          state.dispose();
        }
        if (errors.isNotEmpty) {
          failures.add(
            '${sheet.file} / ${cell.caption}: ${errors.join(' | ')}',
          );
        }
      }
      tester.view.reset();

      await tester.runAsync(() async {
        await Directory(_out).create(recursive: true);
        final png = await _compose(sheet, shots);
        await File('$_out/${sheet.file}.png').writeAsBytes(png);
        final report = [
          for (final shot in shots)
            if (shot.errors.isNotEmpty)
              '${shot.cell.caption}\n  ${shot.errors.join('\n  ')}',
        ];
        await File(
          '$_out/${sheet.file}.txt',
        ).writeAsString(
          report.isEmpty ? 'no layout errors\n' : report.join('\n'),
        );
        final kb = (png.length / 1024).round();
        print(
          '${report.isEmpty ? 'FIT' : 'BAD'}  $_out/${sheet.file}.png '
          '(${shots.length} cells, $kb KB)',
        );
      });
    });
  }

  tearDownAll(() {
    if (failures.isEmpty) return;
    print('Layout errors:\n${failures.join('\n')}');
    fail('${failures.length} cells had layout errors');
  });
}
