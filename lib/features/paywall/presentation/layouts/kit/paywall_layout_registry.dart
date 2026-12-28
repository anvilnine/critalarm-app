import 'dart:async';

import 'package:critalarm/app/di.dart';
import 'package:critalarm/core/account/account_identity_changes.dart';
import 'package:critalarm/core/account/plan_changes.dart';
import 'package:critalarm/core/paywall/paywall_ask.dart';
import 'package:critalarm/core/paywall/paywall_headline.dart';
import 'package:critalarm/core/paywall/paywall_layout.dart';
import 'package:critalarm/core/paywall/paywall_outro.dart';
import 'package:critalarm/core/paywall/paywall_source.dart';
import 'package:critalarm/core/telemetry/paywall_layout_analytics.dart';
import 'package:critalarm/core/telemetry/telemetry_gate.dart';
import 'package:critalarm/design/screen_clock.dart';
import 'package:critalarm/features/paywall/domain/entities/paywall_benefit.dart';
import 'package:critalarm/features/paywall/domain/entities/paywall_product.dart';
import 'package:critalarm/features/paywall/domain/history_own.dart';
import 'package:critalarm/features/paywall/domain/paywall_lead.dart';
import 'package:critalarm/features/paywall/domain/paywall_leaving.dart';
import 'package:critalarm/features/paywall/presentation/layouts/bento_paywall_layout.dart';
import 'package:critalarm/features/paywall/presentation/layouts/doors_paywall_layout.dart';
import 'package:critalarm/features/paywall/presentation/layouts/hero_paywall_layout.dart';
import 'package:critalarm/features/paywall/presentation/layouts/kit/demo_paywall_buy_cubit.dart';
import 'package:critalarm/features/paywall/presentation/layouts/kit/hosted_paywall_buy_cubit.dart';
import 'package:critalarm/features/paywall/presentation/layouts/kit/paywall_account_help.dart';
import 'package:critalarm/features/paywall/presentation/layouts/kit/paywall_buy_cubit.dart';
import 'package:critalarm/features/paywall/presentation/layouts/kit/paywall_intro.dart';
import 'package:critalarm/features/paywall/presentation/layouts/kit/paywall_intro_registry.dart';
import 'package:critalarm/features/paywall/presentation/layouts/kit/paywall_layout_reporter.dart';
import 'package:critalarm/features/paywall/presentation/layouts/kit/paywall_layout_scope.dart';
import 'package:critalarm/features/paywall/presentation/layouts/kit/paywall_outro_registry.dart';
import 'package:critalarm/features/paywall/presentation/layouts/kit/paywall_thanks.dart';
import 'package:critalarm/features/paywall/presentation/layouts/kit/paywall_thanks_registry.dart';
import 'package:critalarm/features/paywall/presentation/layouts/proof_paywall_layout.dart';
import 'package:critalarm/features/paywall/presentation/layouts/receipt_paywall_layout.dart';
import 'package:critalarm/features/paywall/presentation/layouts/reel_paywall_layout.dart';
import 'package:critalarm/features/paywall/presentation/layouts/sentence_paywall_layout.dart';
import 'package:critalarm/features/paywall/presentation/layouts/sheet_paywall_layout.dart';
import 'package:critalarm/features/paywall/presentation/layouts/wipe_paywall_layout.dart';
import 'package:critalarm/features/pro_pack/domain/pro_pack_analytics.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

/// Builds one layout. The widget it returns starts with a `PaywallFrame`.
typedef PaywallLayoutBuilder = Widget Function(BuildContext context);

/// Every layout that is built, by id. To add one, add its line here. An id
/// with no line draws [paywallFallbackLayout].
final Map<PaywallLayoutId, PaywallLayoutBuilder> paywallLayoutBuilders = {
  PaywallLayoutId.hero: (_) => const HeroPaywallLayout(),
  PaywallLayoutId.bento: (_) => const BentoPaywallLayout(),
  PaywallLayoutId.doors: (_) => const DoorsPaywallLayout(),
  PaywallLayoutId.proof: (_) => const ProofPaywallLayout(),
  PaywallLayoutId.receipt: (_) => const ReceiptPaywallLayout(),
  PaywallLayoutId.reel: (_) => const ReelPaywallLayout(),
  PaywallLayoutId.sentence: (_) => const SentencePaywallLayout(),
  PaywallLayoutId.sheet: (_) => const SheetPaywallLayout(),
  PaywallLayoutId.wipe: (_) => const WipePaywallLayout(),
};

/// What an id with no layout of its own draws.
const PaywallLayoutId paywallFallbackLayout = PaywallLayoutId.hero;

/// The id whose layout is drawn for [layout]: its own when it is built,
/// [paywallFallbackLayout] when it is not.
PaywallLayoutId paywallLayoutDrawnFor(PaywallLayoutId layout) =>
    paywallLayoutIsBuilt(layout) ? layout : paywallFallbackLayout;

/// Whether [layout] has a layout of its own, or falls back.
bool paywallLayoutIsBuilt(PaywallLayoutId layout) =>
    paywallLayoutBuilders.containsKey(layout);

/// The `?benefits=` value that also lists the benefits not in this build.
/// Only a developer build reads it.
const String paywallAllBenefits = 'all';

/// The `?try=` value of the developer picker's "Open it": see
/// `PaywallLayoutScreen.isTryOut`. Only a developer build reads it.
const String paywallTryOut = 'buy';

/// The location that opens [layout] selling [product], after [intro] when
/// one is given, with [thanks] after a confirmed purchase when one is
/// given, and [outro] between the two when one is given. The one place
/// this path is built.
///
/// [sourceWire] replaces [source] for an entry point that is not a
/// [PaywallSource], which is every Pro one. [lead] is the benefit the
/// paywall opens on and [headline] the words for a plan that is ending or
/// ended; both are left out of the location when they say nothing. [own]
/// is the person's own history rows for the history picture; its entries
/// are left out when there are none. [leaving] is what the leaving paywall
/// knows (the end date, the rest flag, the person's numbers); it is left
/// out when null. [ask] marks a paywall the app opened by itself.
/// [showsUnbuilt] asks for the
/// developer view that lists every benefit, built or not, and [isTryOut]
/// for the one where a build that skips the store confirms a purchase at
/// once.
String paywallLayoutLocation(
  PaywallLayoutId layout,
  PaywallProduct product, {
  PaywallIntroId intro = PaywallIntroId.none,
  PaywallThanksId thanks = PaywallThanksId.none,
  PaywallOutroId outro = PaywallOutroId.none,
  PaywallSource source = PaywallSource.direct,
  String? sourceWire,
  PaywallBenefitId? lead,
  PaywallHeadlineVariant headline = PaywallHeadlineVariant.none,
  HistoryOwn? own,
  PaywallLeaving? leaving,
  PaywallAsk? ask,
  bool showsUnbuilt = false,
  bool isTryOut = false,
}) => Uri(
  path: paywallLayoutPathFor(layout.key),
  queryParameters: {
    'product': product.key,
    'source': sourceWire ?? source.wire,
    if (intro != PaywallIntroId.none) 'intro': intro.key,
    if (thanks != PaywallThanksId.none) 'thanks': thanks.key,
    if (outro != PaywallOutroId.none) 'outro': outro.key,
    if (lead != null) 'lead': lead.key,
    if (headline != PaywallHeadlineVariant.none) 'headline': headline.key,
    ...?leaving?.toQuery(),
    ...?own?.toQuery(),
    if (ask != null) 'ask': ask.key,
    if (showsUnbuilt) 'benefits': paywallAllBenefits,
    if (isTryOut) 'try': paywallTryOut,
  },
).toString();

/// One layout with the intro that plays before it and what plays after a
/// purchase, and nothing else: no buy model, no route.
/// `PaywallLayoutScreen` draws one for a user and a picker tile draws one
/// small. Above it there must be a
/// `BlocProvider<PaywallBuyCubit>` and a [PaywallRouteInfo].
class PaywallLayoutView extends StatelessWidget {
  const PaywallLayoutView({
    required this.layout,
    required this.product,
    this.intro = PaywallIntroId.none,
    this.thanks = PaywallThanksId.none,
    this.outro = PaywallOutroId.none,
    this.onThanksDone,
    this.buttonLabel,
    this.hint,
    super.key,
  });

  final PaywallLayoutId layout;
  final PaywallProduct product;
  final PaywallIntroId intro;

  /// What plays once a purchase is confirmed. `none` plays nothing.
  final PaywallThanksId thanks;

  /// What plays between a confirmed purchase and [thanks]. `none` plays
  /// nothing.
  final PaywallOutroId outro;

  /// Where the one button of [thanks] goes.
  final VoidCallback? onThanksDone;

  /// What the one button of [thanks] says. Null says the paywall's own
  /// "Continue".
  final String? buttonLabel;

  /// A short line for the foot of [intro], such as how to skip it. Null
  /// draws none.
  final String? hint;

  @override
  Widget build(BuildContext context) => PaywallThanksHost(
    thanks: thanks,
    outro: outro,
    product: product,
    onDone: onThanksDone,
    buttonLabel: buttonLabel,
    child: PaywallIntroHost(
      intro: intro,
      product: product,
      hint: hint,
      child: Builder(
        builder: paywallLayoutBuilders[paywallLayoutDrawnFor(layout)]!,
      ),
    ),
  );
}

/// One paywall on screen: it provides the buy model for [product], plays
/// [intro] once, builds the layout registered for [layout], and plays
/// [thanks] once a purchase is confirmed.
class PaywallLayoutScreen extends StatelessWidget {
  const PaywallLayoutScreen({
    required this.layout,
    required this.product,
    this.intro = PaywallIntroId.none,
    this.thanks = PaywallThanksId.none,
    this.outro = PaywallOutroId.none,
    this.isTryOut = false,
    this.source = PaywallSource.direct,
    this.sourceWire,
    this.demoStatus,
    this.showsUnbuilt = false,
    this.lead,
    this.headline = PaywallHeadlineVariant.none,
    this.historyOwn,
    this.leaving,
    this.ask,
    super.key,
  });

  final PaywallLayoutId layout;
  final PaywallProduct product;

  /// The intro that plays before the layout, once.
  final PaywallIntroId intro;

  /// What plays once a purchase is confirmed. `none`, or an id this build
  /// has no version for, ends the purchase as it always has.
  final PaywallThanksId thanks;

  /// What plays between a confirmed purchase and [thanks]. `none`, or an id
  /// this build has no outro for, goes straight to the thanks.
  final PaywallOutroId outro;

  /// Developer builds only: the picker's "Open it". A build that skips the
  /// store then confirms a purchase at once and a restore finds the
  /// product, so the step after a purchase can be seen and heard, and its
  /// button comes back to the picker.
  final bool isTryOut;
  final PaywallSource source;

  /// The `?source=` value as it arrived. A Pro entry point is not a
  /// [PaywallSource], so [source] reads it as direct and only this still
  /// names it.
  final String? sourceWire;

  /// Developer builds only: opens a build that skips the store in one buy
  /// state, to look at it. A build with a store ignores it.
  final PaywallBuyStatus? demoStatus;

  /// Developer builds only: also lists the benefits not in this build.
  final bool showsUnbuilt;

  /// The benefit the paywall opens on, from `?lead=`. Null lists the
  /// benefits in the product's own order.
  final PaywallLead? lead;

  /// The words for a plan that is ending or ended, from `?headline=`.
  final PaywallHeadlineVariant headline;

  /// The person's own alarms for the history picture, from `?hin=` and
  /// `?hbe=`. Null draws the made-up rows.
  final HistoryOwn? historyOwn;

  /// What the leaving paywall knows, from `?ends=`, `?rest=` and the
  /// numbers. Null on every other paywall. A route that is at rest draws
  /// under [PaywallStill]: no tear, no print.
  final PaywallLeaving? leaving;

  /// Set when the app opened this paywall by itself, from `?ask=`. Its cross
  /// and its "Remind me later" answer the ask.
  final PaywallAsk? ask;

  /// What reports this paywall, or null in a build with no telemetry.
  PaywallLayoutReporter? _reporter() {
    if (!getIt.isRegistered<TelemetryGate>()) return null;
    final isHosted = product == PaywallProduct.hosted;
    return PaywallLayoutReporter(
      PaywallLayoutAnalytics(
        getIt<TelemetryGate>(),
        layout: layout,
        isHosted: isHosted,
        intro: paywallIntroIsBuilt(intro) ? intro : PaywallIntroId.none,
        thanks: paywallThanksIsBuilt(thanks) ? thanks : PaywallThanksId.none,
        outro: paywallOutroIsBuilt(outro) ? outro : PaywallOutroId.none,
      ),
      source: isHosted
          ? source.wire
          : ProPackSheetSource.parse(sourceWire).wire,
    );
  }

  static bool _wasBuying(PaywallBuyState state) =>
      state.status == PaywallBuyStatus.purchasing ||
      state.status == PaywallBuyStatus.checking;

  /// Where the one button after a purchase goes: where the purchase went
  /// before there was a step. Hosted starts the app over at home, telling
  /// every screen the plan changed. Pro closes the paywall.
  Future<void> _afterThanks(BuildContext context) async {
    if (previewsPurchaseSignIn && source != PaywallSource.onboardingOffer) {
      final open = await previewPurchaseSignIn(
        context,
        context.read<PaywallBuyCubit>(),
      );
      if (!context.mounted || ModalRoute.isCurrentOf(context) != true) return;
      if (open) {
        await context.push<void>('/settings/account');
        if (!context.mounted || ModalRoute.isCurrentOf(context) != true) return;
      }
    }
    if (ask == PaywallAsk.stay) {
      appPlanChanges.bump();
      appAccountIdentityChanges.bump();
      // Not maybePop: the step after the purchase holds back a plain one.
      context.pop();
      return;
    }
    if (isTryOut || product == PaywallProduct.pro) {
      unawaited(Navigator.maybePop(context));
      return;
    }
    appPlanChanges.bump();
    appAccountIdentityChanges.bump();
    context.go('/');
  }

  @override
  Widget build(BuildContext context) {
    final takesOver = paywallThanksTakesOver(thanks);
    return BlocProvider<PaywallBuyCubit>(
      create: (_) {
        final cubit = getIt<PaywallBuyCubit>(
          param1: product,
          param2: demoStatus,
        );
        if (isTryOut && cubit is DemoPaywallBuyCubit) cubit.isTryOut = true;
        // The source too: when the leaving layout could not be worked out,
        // the plain paywall opens in its place, with no headline.
        final isLeaving =
            headline == PaywallHeadlineVariant.leaving ||
            source == PaywallSource.planSheetEnding;
        if (isLeaving && cubit is HostedPaywallBuyCubit) {
          cubit.keepHeldPlan();
        }
        final reporter = _reporter();
        cubit.reporter = reporter;
        reporter?.viewed();
        unawaited(cubit.load());
        return cubit;
      },
      child: BlocListener<PaywallBuyCubit, PaywallBuyState>(
        // A Hosted purchase lands where it always has. Pro stays here and
        // the buy block says it is on. With a step of its own after the
        // purchase, that step has the screen and its button goes on.
        listenWhen: (before, after) =>
            !takesOver &&
            // Stays on the block, whose Done button closes onto the screen
            // the ask was made over.
            ask != PaywallAsk.stay &&
            product == PaywallProduct.hosted &&
            _wasBuying(before) &&
            after.status == PaywallBuyStatus.done,
        listener: (context, _) => context.pushReplacement('/paywall/success'),
        child: PaywallRouteInfo(
          layout: layout,
          source: source,
          lead: lead,
          headline: headline,
          historyOwn: historyOwn,
          leaving: leaving,
          ask: ask,
          showsUnbuilt: showsUnbuilt,
          child: Builder(
            builder: (context) {
              final view = PaywallLayoutView(
                layout: layout,
                product: product,
                intro: intro,
                thanks: thanks,
                outro: outro,
                onThanksDone: () => unawaited(_afterThanks(context)),
              );
              // The sad opening was shown for this end date: open at rest.
              return leaving?.atRest ?? false
                  ? PaywallStill(child: view)
                  : view;
            },
          ),
        ),
      ),
    );
  }
}
