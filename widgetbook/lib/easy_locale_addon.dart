import 'dart:async';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:widgetbook/widgetbook.dart';

/// Switches the app's language.
///
/// The app's strings come from easy_localization's `.tr()`, which reads one
/// global language. Widgetbook's own LocalizationAddon only wraps the use
/// case in a `Localizations`, which `.tr()` never reads, so this addon calls
/// `setLocale` instead. The app builder hands the same locale to
/// `MaterialApp`, so Material's own words follow too.
class EasyLocaleAddon extends WidgetbookAddon<Locale> {
  EasyLocaleAddon({required this.locales}) : super(name: 'Locale');

  final List<Locale> locales;

  @override
  List<Field> get fields => [
    ObjectDropdownField<Locale>(
      name: 'name',
      values: locales,
      initialValue: locales.first,
      labelBuilder: (locale) => locale.toLanguageTag(),
    ),
  ];

  @override
  Locale valueFromQueryGroup(Map<String, String> group) =>
      valueOf('name', group)!;

  @override
  Widget buildUseCase(BuildContext context, Widget child, Locale setting) =>
      _LocaleSwitch(locale: setting, child: child);
}

class _LocaleSwitch extends StatefulWidget {
  const _LocaleSwitch({required this.locale, required this.child});

  final Locale locale;
  final Widget child;

  @override
  State<_LocaleSwitch> createState() => _LocaleSwitchState();
}

class _LocaleSwitchState extends State<_LocaleSwitch> {
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(_LocaleSwitch oldWidget) {
    super.didUpdateWidget(oldWidget);
    _sync();
  }

  void _sync() {
    if (context.locale == widget.locale) return;
    // Not during build: setLocale rebuilds everything under
    // EasyLocalization, this widget included.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || context.locale == widget.locale) return;
      unawaited(context.setLocale(widget.locale));
    });
  }

  @override
  Widget build(BuildContext context) =>
      // A new key per language, so every string is read again.
      KeyedSubtree(key: ValueKey(widget.locale), child: widget.child);
}
