import 'package:critalarm/core/platform/platform_capabilities.dart';
import 'package:critalarm/features/reliability/domain/entities/reliability_check.dart';
import 'package:critalarm/features/reliability/domain/entities/reliability_state.dart';
import 'package:critalarm/features/reliability/domain/reliability_check_source.dart';
import 'package:critalarm/features/reliability/domain/work_profile_reader.dart';
import 'package:flutter/foundation.dart';

/// Whether the app runs in an Android work profile.
///
/// On-call people often install the app in the work profile of a phone, and
/// alerts from other apps fail to get through Do Not Disturb there. The ring
/// plays on the alarm stream, which Do Not Disturb lets through in a work
/// profile as it does in a personal one. A test on an Android emulator with
/// a managed profile and priority Do Not Disturb rang at full volume. So the
/// row says the app runs there and that alarms still ring.
///
/// - Fine: a work profile.
/// - Not on this phone: a personal profile, an iPhone, the web, and an
///   Android below 11, which has no public read. The row does not show.
///
/// No reasons and no fix.
final class WorkProfileSource implements ReliabilityCheckSource {
  WorkProfileSource({required this.capabilities, required this.reader});

  final PlatformCapabilities capabilities;
  final WorkProfileReader reader;

  @override
  Future<List<ReliabilityCheck>> read() async {
    final isAndroid =
        !capabilities.isWeb && capabilities.platform == TargetPlatform.android;
    if (!isAndroid) return [workProfileCheckFor(isWorkProfile: false)];
    return [workProfileCheckFor(isWorkProfile: await reader.isWorkProfile())];
  }

  /// The state rule. Pure.
  static ReliabilityCheck workProfileCheckFor({required bool isWorkProfile}) {
    const id = ReliabilityCheckIds.workProfile;
    if (!isWorkProfile) return const ReliabilityCheck.notOnThisPhone(id);
    return const ReliabilityCheck(id: id, state: ReliabilityState.fine);
  }
}
