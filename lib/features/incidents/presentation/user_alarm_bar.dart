import 'package:critalarm/app/di.dart';
import 'package:critalarm/core/telemetry/telemetry_gate.dart';
import 'package:critalarm/features/incidents/domain/alarm_bar.dart';

/// The bottom bar this user's ringing alarm shows, from the value Remote
/// Config already activated. It never waits on the network, and with no
/// gate registered it is [AlarmBar.a].
AlarmBar userAlarmBar() => AlarmBar.fromKey(
  getIt.isRegistered<TelemetryGate>() ? getIt<TelemetryGate>().alarmBar : null,
);
