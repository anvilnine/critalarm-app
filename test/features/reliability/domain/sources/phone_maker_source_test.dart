import 'package:critalarm/core/device/device_maker.dart';
import 'package:critalarm/core/device/os_version_reader.dart';
import 'package:critalarm/core/platform/platform_capabilities.dart';
import 'package:critalarm/features/reliability/domain/entities/reliability_check.dart';
import 'package:critalarm/features/reliability/domain/entities/reliability_fix.dart';
import 'package:critalarm/features/reliability/domain/entities/reliability_state.dart';
import 'package:critalarm/features/reliability/domain/maker/maker_guide_store.dart';
import 'package:critalarm/features/reliability/domain/sources/phone_maker_source.dart';
import 'package:critalarm/features/reliability/domain/sources/work_profile_source.dart';
import 'package:critalarm/features/reliability/domain/work_profile_reader.dart';
import 'package:critalarm/features/reliability/presentation/reliability_rows.dart';
import 'package:critalarm/gen/locale_keys.g.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

class _MemoryStore implements MakerGuideStore {
  MakerGuideRecord record = MakerGuideRecord.none;

  @override
  MakerGuideRecord read() => record;

  @override
  Future<void> write(MakerGuideRecord next) async => record = next;
}

class _FakeWorkProfileReader implements WorkProfileReader {
  _FakeWorkProfileReader({required this.answer});

  final bool answer;
  int reads = 0;

  @override
  Future<bool> isWorkProfile() async {
    reads++;
    return answer;
  }
}

const _android = PlatformCapabilities(
  isWeb: false,
  platform: TargetPlatform.android,
);

final _done = DateTime.utc(2026, 10, 7, 9);

void main() {
  late _MemoryStore store;
  late FixedOsVersionReader os;

  PhoneMakerSource build({
    PlatformCapabilities capabilities = _android,
    DeviceMaker maker = const DeviceMaker(
      manufacturer: 'samsung',
      brand: 'samsung',
    ),
  }) => PhoneMakerSource(
    capabilities: capabilities,
    makerReader: FixedDeviceMakerReader(maker),
    os: os,
    store: store,
    guideRouteName: 'makerGuide',
  );

  setUp(() {
    store = _MemoryStore();
    os = const FixedOsVersionReader(15);
  });

  group('state rule', () {
    test('nothing marked needs a look and opens the guide', () {
      final check = PhoneMakerSource.phoneMakerCheckFor(
        record: MakerGuideRecord.none,
        osMajor: 15,
        guideRouteName: 'makerGuide',
      );
      expect(check.state, ReliabilityState.needsLook);
      expect(check.reason, 'maker_unchecked');
      expect(check.fix, const OpenRouteFix('makerGuide'));
      expect(check.id, ReliabilityCheckIds.phoneMaker);
    });

    test('marked done on this OS version is fine, with nothing to offer', () {
      final check = PhoneMakerSource.phoneMakerCheckFor(
        record: MakerGuideRecord(doneAt: _done, osMajor: 15),
        osMajor: 15,
        guideRouteName: 'makerGuide',
      );
      expect(check.state, ReliabilityState.fine);
      expect(check.fix, isNull);
      expect(check.reason, isNull);
      // The user's word is not a time the setting was known to work.
      expect(check.lastKnownGood, isNull);
    });

    test('a different OS version voids the word', () {
      final check = PhoneMakerSource.phoneMakerCheckFor(
        record: MakerGuideRecord(doneAt: _done, osMajor: 14),
        osMajor: 15,
        guideRouteName: 'makerGuide',
      );
      expect(check.state, ReliabilityState.needsLook);
      expect(check.reason, 'maker_os_changed');
      expect(check.fix, const OpenRouteFix('makerGuide'));
    });

    test('a phone that cannot say its version is compared as unknown', () {
      final same = PhoneMakerSource.phoneMakerCheckFor(
        record: MakerGuideRecord(doneAt: _done),
        osMajor: null,
        guideRouteName: 'makerGuide',
      );
      expect(same.state, ReliabilityState.fine);
      final later = PhoneMakerSource.phoneMakerCheckFor(
        record: MakerGuideRecord(doneAt: _done),
        osMajor: 15,
        guideRouteName: 'makerGuide',
      );
      expect(later.state, ReliabilityState.needsLook);
    });

    test('there is no way to be fine without the user marking it', () {
      for (final major in [null, 9, 15]) {
        final check = PhoneMakerSource.phoneMakerCheckFor(
          record: MakerGuideRecord.none,
          osMajor: major,
          guideRouteName: 'makerGuide',
        );
        expect(check.state, isNot(ReliabilityState.fine));
      }
    });
  });

  group('read', () {
    test('a listed maker with nothing marked needs a look', () async {
      final checks = await build().read();
      expect(checks.single.state, ReliabilityState.needsLook);
    });

    test(
      'a listed maker whose word was given on this version is fine',
      () async {
        store.record = MakerGuideRecord(doneAt: _done, osMajor: 15);
        expect((await build().read()).single.state, ReliabilityState.fine);
      },
    );

    test('a sub-brand counts: a Redmi on a Xiaomi manufacturer', () async {
      final checks = await build(
        maker: const DeviceMaker(manufacturer: 'Xiaomi', brand: 'Redmi'),
      ).read();
      expect(checks.single.state, ReliabilityState.needsLook);
    });

    test('a maker with no guide is not on this phone', () async {
      for (final name in ['google', 'motorola', 'vivo']) {
        final checks = await build(
          maker: DeviceMaker(manufacturer: name, brand: name),
        ).read();
        expect(
          checks.single.state,
          ReliabilityState.notOnThisPhone,
          reason: name,
        );
      }
    });

    test(
      'an iPhone is not on this phone, even with a listed maker name',
      () async {
        final checks = await build(
          capabilities: const PlatformCapabilities(
            isWeb: false,
            platform: TargetPlatform.iOS,
          ),
        ).read();
        expect(checks.single.state, ReliabilityState.notOnThisPhone);
      },
    );

    test('the web is not on this phone', () async {
      final checks = await build(
        capabilities: const PlatformCapabilities(
          isWeb: true,
          platform: TargetPlatform.android,
        ),
      ).read();
      expect(checks.single.state, ReliabilityState.notOnThisPhone);
    });

    test('an unreadable maker is not on this phone', () async {
      final checks = await build(maker: DeviceMaker.unknown).read();
      expect(checks.single.state, ReliabilityState.notOnThisPhone);
    });
  });

  // The work profile check sits beside the maker check: both answer for how
  // this Android phone is set up.
  group('work profile', () {
    test('a work profile is fine, titled to say alarms still ring', () async {
      final reader = _FakeWorkProfileReader(answer: true);
      final checks = await WorkProfileSource(
        capabilities: _android,
        reader: reader,
      ).read();
      final check = checks.single;
      expect(check.id, ReliabilityCheckIds.workProfile);
      expect(check.state, ReliabilityState.fine);
      expect(check.fix, isNull);
      expect(
        reliabilityRowTitleKey(check),
        LocaleKeys.reliability_check_work_profile_fine,
      );
      expect(reliabilityLineKey(check), isNull);
    });

    test('a personal profile shows no row', () async {
      final checks = await WorkProfileSource(
        capabilities: _android,
        reader: _FakeWorkProfileReader(answer: false),
      ).read();
      expect(checks.single.state, ReliabilityState.notOnThisPhone);
      expect(orderReliabilityChecks(checks), isEmpty);
    });

    test('an iPhone shows no row and is never asked', () async {
      final reader = _FakeWorkProfileReader(answer: true);
      final checks = await WorkProfileSource(
        capabilities: const PlatformCapabilities(
          isWeb: false,
          platform: TargetPlatform.iOS,
        ),
        reader: reader,
      ).read();
      expect(checks.single.state, ReliabilityState.notOnThisPhone);
      expect(reader.reads, 0);
    });

    test('the web on Android shows no row', () async {
      final reader = _FakeWorkProfileReader(answer: true);
      final checks = await WorkProfileSource(
        capabilities: const PlatformCapabilities(
          isWeb: true,
          platform: TargetPlatform.android,
        ),
        reader: reader,
      ).read();
      expect(checks.single.state, ReliabilityState.notOnThisPhone);
      expect(reader.reads, 0);
    });
  });
}
