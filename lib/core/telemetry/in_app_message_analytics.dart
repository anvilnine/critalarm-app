import 'package:critalarm/core/telemetry/telemetry_gate.dart';

/// Event names for answers given inside an in-app message campaign.
abstract final class InAppMessageEvents {
  static const surveyAnswered = 'iam_survey_answered';
}

/// Thin wrapper so callers name an event instead of building a params map.
/// Nothing is sent unless the user turned analytics on in Settings. Only the
/// question id and the option id go out, both set in the campaign.
final class InAppMessageAnalytics {
  const InAppMessageAnalytics(this._gate);

  final TelemetryGate _gate;

  Future<void> surveyAnswered({
    required String questionId,
    required String option,
  }) => _gate.logEvent(InAppMessageEvents.surveyAnswered, {
    'question_id': questionId,
    'option': option,
  });
}
