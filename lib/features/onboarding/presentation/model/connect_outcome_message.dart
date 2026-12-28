import 'package:critalarm/core/access/own_server.dart';
import 'package:critalarm/core/api/api_session.dart';
import 'package:critalarm/core/api/network_failure_message.dart';
import 'package:critalarm/core/models/server_info_validator.dart';
import 'package:critalarm/features/onboarding/domain/usecases/connect_to_server_usecase.dart';
import 'package:critalarm/gen/locale_keys.g.dart';
import 'package:easy_localization/easy_localization.dart';

/// A typed or linked address can end in a slash. After connecting, check
/// the exact base URL the server advertises to the relay.
String? relayAddressHint(
  String? address, {
  ServerMode? serverMode,
  bool beforeConnect = false,
}) {
  if (address == null) return null;
  // Hosted and relay servers dispatch pushes directly.
  if (serverMode != null && !isOwnServerMode(serverMode)) return null;
  final url = beforeConnect
      ? ServerInfoValidation.normalizeBaseUrl(address)
      : address;
  return ServerInfoValidation.needsRelayAddressHint(url)
      ? LocaleKeys.onboarding_connect_relay_address_hint.tr()
      : null;
}

/// The line to show for a connect that did not succeed, or null for one that
/// did or that only needs a token. The setup connect step and a connect link
/// both read it, so a person sees the same words either way.
String? connectOutcomeMessage(ConnectOutcome outcome) => switch (outcome) {
  Connected() || AdminTokenMissing() => null,
  ServerUnreachable(:final failure) ||
  ConnectionNotSaved(:final failure) => failureMessage(failure),
  ServerAddressDiffers(:final host) =>
    LocaleKeys.connect_link_address_differs.tr(namedArgs: {'host': host}),
  ServerDowngrade() => LocaleKeys.connect_link_downgrade.tr(),
  ServerAnswerInvalid() => LocaleKeys.onboarding_connect_answer_invalid.tr(),
  LinkServerNotSelfHosted() => LocaleKeys.connect_link_not_self_hosted.tr(),
  AdminTokenRefused() =>
    LocaleKeys.onboarding_connect_admin_token_error_wrong.tr(),
  RelayDiffers() => LocaleKeys.onboarding_connect_relay_differs.tr(),
  RegisteredElsewhere() =>
    LocaleKeys.onboarding_connect_registered_elsewhere.tr(),
  ServerIncompatible(:final version) =>
    LocaleKeys.onboarding_connect_version_incompatible.tr(
      namedArgs: {'version': version},
    ),
  // Only the kind of transport error is left by now, so this is one of
  // three fixed lines and never the text of an exception.
  ConnectTransportError(:final error) => networkFailureMessage(error),
};
