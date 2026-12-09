import 'dart:async';

import 'package:critalarm/app/di.dart';
import 'package:critalarm/app/state/topics_cubit.dart';
import 'package:critalarm/core/platform/platform_capabilities.dart';
import 'package:critalarm/features/onboarding/domain/offer/onboarding_offer_rule.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

/// Registers the few services the alarm screens read while they build.
///
/// Widgetbook runs none of the app's composition root: no server, no
/// Firebase, no store. A button that reaches for anything else throws, and
/// that is fine, because no use case wires its buttons to anything.
void registerWidgetbookFakes() {
  getIt
    ..registerSingleton<PlatformCapabilities>(
      PlatformCapabilities(isWeb: kIsWeb, platform: defaultTargetPlatform),
    )
    ..registerSingleton<OnboardingOfferGate>(_NoOfferGate());
}

/// The topics list the acknowledged screen reads its desk timer from. It is
/// always empty, so the screen falls back to the server default.
class FakeTopicsCubit extends Cubit<TopicsState> implements TopicsCubit {
  FakeTopicsCubit() : super(const TopicsState());

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _NoOfferGate implements OnboardingOfferGate {
  @override
  Future<OfferOutlook> outlook() async => OfferOutlook.none;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
