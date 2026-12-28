import 'package:critalarm/core/access/app_feature.dart';
import 'package:critalarm/core/access/feature_access.dart';
import 'package:critalarm/core/format/number_format.dart';
import 'package:critalarm/core/format/when_label.dart';
import 'package:critalarm/core/models/device_registration.dart';
import 'package:critalarm/core/models/message.dart';
import 'package:critalarm/core/models/topic.dart';
import 'package:critalarm/core/storage/device_identity_store.dart';
import 'package:critalarm/features/history/domain/history_window.dart';
import 'package:critalarm/features/topics/domain/topic_message_order.dart';
import 'package:critalarm/features/topics/presentation/cubits/topic_detail_state.dart';
import 'package:critalarm/features/topics/presentation/cubits/topic_glances.dart';
import 'package:critalarm/gen/locale_keys.g.dart';
import 'package:easy_localization/easy_localization.dart';

/// How far back this phone may show a topic's messages. The Topic screen and
/// the Topics list read it from here, so the rows the list notes for a topic
/// are the rows the screen then draws.
class TopicMessageWindow {
  const TopicMessageWindow({
    this.identityStore,
    this.featureAccess,
    DateTime Function()? now,
  }) : _now = now ?? DateTime.now;

  /// Holds the caps the registration sent. Null in tests, and then nothing is
  /// hidden.
  final DeviceIdentityStore? identityStore;

  /// Says who is past those caps. Null in tests, and then the caps apply.
  final FeatureAccess? featureAccess;

  final DateTime Function() _now;

  /// The oldest message this tier may show, or null for everything held.
  /// Same rule as History (api.md §4.2), read from one place.
  Future<DateTime?> lowerBound() async {
    final identity = await identityStore?.readOrCreate();
    if (identity == null) return null;
    return HistoryWindow.lowerBound(
      hasLongHistory:
          await featureAccess?.usableOnceReady(AppFeature.longHistory) ?? false,
      historyDays: identity.caps.historyDays ?? AccountCaps.freeHistoryDays,
      now: _now(),
    );
  }

  /// [messages] without those older than [bound].
  static List<Message> inside(List<Message> messages, DateTime? bound) {
    if (bound == null) return messages;
    final seconds = bound.toUtc().millisecondsSinceEpoch ~/ 1000;
    return [
      for (final message in messages)
        if (message.time >= seconds) message,
    ];
  }

  /// Only the [messages] older than [bound]: the ones [inside] leaves out.
  /// The phone still holds them, so the Topic screen draws them blurred
  /// under a Cloud prompt instead of saying the topic is empty.
  static List<Message> outside(List<Message> messages, DateTime? bound) {
    if (bound == null) return const [];
    final seconds = bound.toUtc().millisecondsSinceEpoch ~/ 1000;
    return [
      for (final message in messages)
        if (message.time < seconds) message,
    ];
  }
}

/// The rows the Topic screen shows for [newestFirst]. One place, so the rows
/// the list noted and the rows the screen builds cannot differ.
List<TopicDetailMessageItem> topicMessageRows(
  List<Message> messages, {
  required DateTime now,
}) {
  if (messages.isEmpty) return [];
  final format = _timestampAt(now.toLocal());
  return [for (final m in messages) _row(m, _sentAt(m), format: format)];
}

// Keep the clock and the language that applied when the glance was taken.
// This closure holds no messages, topic credentials or repository.
String Function(DateTime) _timestampAt(DateTime now) {
  final locale = currentFormatLocale();
  final yesterday = LocaleKeys.home_card_row_yesterday.tr();
  return (at) => formatCalendarTime(
    local: at,
    today: now,
    yesterday: yesterday,
    locale: locale,
  );
}

DateTime _sentAt(Message m) =>
    DateTime.fromMillisecondsSinceEpoch(m.time * 1000);

TopicDetailMessageItem _row(
  Message m,
  DateTime sentAt, {
  String Function(DateTime)? format,
}) {
  return TopicDetailMessageItem(
    title: m.title ?? m.topic,
    timestamp: format?.call(sentAt) ?? '',
    sentAt: sentAt,
    body: m.message,
    source: m.tags.join(', '),
    isHigh: m.priority == 4,
    messageId: m.id,
    incidentId: m.incidentId,
  );
}

Duration _deviceOffset(DateTime instant) => instant.toLocal().timeZoneOffset;

// Snapshot the display fields now, including the joined tags. The builder
// owns this list and fills in the labels before handing it to the screen.
List<TopicDetailMessageItem> Function() _pendingRows(
  List<Message> messages,
  String Function(DateTime) format,
  Duration Function(DateTime) offsetAt, {
  List<DateTime>? messageTimes,
}) {
  final rows = <TopicDetailMessageItem>[];
  final wallTimes = <int>[];
  for (final message in messages) {
    final at = _sentAt(message);
    messageTimes?.add(at);
    rows.add(_row(message, at));
    // Use the offset on the message date, which can differ from today's
    // across daylight saving changes. Keep sentAt as the actual instant.
    wallTimes.add(at.millisecondsSinceEpoch + offsetAt(at).inMilliseconds);
  }
  return () {
    for (var i = 0; i < rows.length; i++) {
      final local = DateTime.fromMillisecondsSinceEpoch(
        wallTimes[i],
        isUtc: true,
      );
      rows[i] = rows[i].copyWith(timestamp: format(local));
    }
    wallTimes.clear();
    return rows;
  };
}

/// What the app knows of [topic]'s messages once [held] is cut to the window.
TopicGlance topicGlanceOf(
  Topic topic,
  List<Message> held,
  DateTime? lowerBound, {
  required DateTime now,
  Duration Function(DateTime) offsetAt = _deviceOffset,
}) {
  if (held.isEmpty) {
    return TopicGlance(
      topicCreatedAt: topic.createdAt,
      messageTimes: const [],
      hasHighMessage: false,
      messages: const [],
    );
  }
  final inside = newestFirst(TopicMessageWindow.inside(held, lowerBound));
  final older = newestFirst(TopicMessageWindow.outside(held, lowerBound));
  final format = _timestampAt(now.toUtc().add(offsetAt(now)));
  final times = <DateTime>[];
  final messages = _pendingRows(inside, format, offsetAt, messageTimes: times);
  return TopicGlance.deferred(
    topicCreatedAt: topic.createdAt,
    messageTimes: times,
    hasHighMessage: inside.any((m) => m.priority == 4),
    messages: messages,
    olderMessages: _pendingRows(older, format, offsetAt),
  );
}
