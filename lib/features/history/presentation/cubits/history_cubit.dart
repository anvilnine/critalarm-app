import 'dart:async';

import 'package:critalarm/app/state/app_data_status.dart';
import 'package:critalarm/app/state/held_rows.dart';
import 'package:critalarm/app/state/incidents_cubit.dart';
import 'package:critalarm/core/access/app_feature.dart';
import 'package:critalarm/core/access/feature_access.dart';
import 'package:critalarm/core/account/plan_changes.dart';
import 'package:critalarm/core/models/device_registration.dart';
import 'package:critalarm/core/models/incident.dart';
import 'package:critalarm/core/storage/device_identity_store.dart';
import 'package:critalarm/core/store/local_store.dart';
import 'package:critalarm/features/history/domain/entities/history_entry.dart';
import 'package:critalarm/features/history/domain/entities/history_filter.dart';
import 'package:critalarm/features/history/domain/history_window.dart';
import 'package:critalarm/features/history/presentation/cubits/history_state.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

/// Past alarms, newest first, grouped by the day they started.
///
/// Two things narrow the list, and they are not the same thing. The tier says
/// how far back the app may show ([HistoryWindow]). The filter is the user
/// choosing to see less than that. Neither one deletes anything: the rows sit
/// on the phone either way, so buying Pro unhides the old ones with no
/// download and a plan lapsing hides them again.
///
/// With a [LocalStore] wired the list is read from disk a page at a time, so
/// scrolling never goes to the network. Without one it falls back to whatever
/// the app-level [IncidentsCubit] holds in memory.
class HistoryCubit extends Cubit<HistoryState> {
  HistoryCubit(
    this._incidents, {
    DateTime Function()? now,
    this.identityStore,
    this.featureAccess,
    this.store,
    this.held,
    PlanChanges? planChanges,
  }) : _now = now ?? DateTime.now,
       _planChanges = planChanges ?? appPlanChanges,
       super(const HistoryState()) {
    _planChanges.addListener(_onPlanChanged);
    _accessSub = featureAccess?.changes
        .where((feature) => feature == AppFeature.longHistory)
        .listen((_) => _onPlanChanged());
  }

  /// How many alarms one page of the local read holds.
  static const pageSize = 50;

  final IncidentsCubit _incidents;
  final DateTime Function() _now;
  final DeviceIdentityStore? identityStore;

  /// Says whether this phone has long history: Hosted, or a server of the
  /// user's own, which is never sent a tier and has no window. Null in
  /// tests that do not care, and then the plan's own window applies.
  final FeatureAccess? featureAccess;
  StreamSubscription<AppFeature>? _accessSub;

  /// The phone's own copy. Null in tests that only exercise the grouping.
  final LocalStore? store;

  /// What the phone held at launch. Draws the first frame before the plan and
  /// the disk have been read. Null in tests that do not care.
  final HeldRows? held;

  /// Tells this cubit when the caps may have moved, so a new plan shows
  /// its own window without an app restart.
  final PlanChanges _planChanges;

  /// Whether the whole history shows. Read from [featureAccess] on every
  /// load, so the store saying Hosted and the developer switch count too.
  bool _hasLongHistory = false;

  /// How many pages have been read off disk.
  int _pagesRead = 0;

  // A refresh can replace the list while an earlier page or count is pending.
  int _listVersion = 0;
  Future<void>? _firstPage;

  // ensureLoaded can finish before its stream notification arrives.
  IncidentsState? _archiveReadFor;

  StreamSubscription<IncidentsState>? _incidentsSub;

  /// What the days on screen were built from, so an upstream change that
  /// leaves the incidents alone does not regroup them.
  List<Incident>? _builtFrom;

  AccountCaps _caps = AccountCaps.free;

  bool _outdated(int version) => isClosed || version != _listVersion;

  Future<void> load() async {
    if (isClosed) return;
    _incidentsSub ??= _incidents.stream.listen((_) => _rebuildIfChanged());
    // A refresh keeps whatever is already grouped. Only a first load has
    // nothing to show, and that is the only time the screen says "loading".
    // A phone that held alarms at launch has something to show at once.
    if (!_seedFromHeld()) {
      emit(state.copyWith(status: HistoryStatus.loading));
    }

    final hasPlan = await _readPlan();
    if (isClosed) return;
    if (!hasPlan) {
      emit(
        state.copyWith(
          status: HistoryStatus.failure,
          days: [],
          errorMessage:
              'History limits unavailable. Reconnect to refresh your plan.',
        ),
      );
      return;
    }

    // Show saved alarms while waiting for the server. A ready, idle list
    // already has its answer, so it only needs the read after ensureLoaded.
    // An account change can start a refresh while the list still says ready.
    final shared = _incidents.state;
    if (store != null && (!shared.isReady || shared.isRefreshing)) {
      await _reload(skipEmpty: true);
      if (isClosed) return;
    }

    await _incidents.ensureLoaded();
    if (isClosed) return;
    _builtFrom = null;
    await _reload();
  }

  /// Draws the first page from the alarms the phone held at launch, in this
  /// frame. True when it did. The alarms are the phone's stored answers, so an
  /// alarm shows open only if the last stored answer said so, and the read of
  /// the disk right after replaces the rows with what it holds now.
  bool _seedFromHeld() {
    final snapshot = held?.snapshot;
    if (snapshot == null || store == null) return false;
    if (state.status != HistoryStatus.initial) return false;
    final bound = snapshot.bound;
    final page = <Incident>[
      for (final incident in snapshot.incidents)
        if (incident.openedAt != null &&
            (bound == null || !incident.openedAt!.isBefore(bound)))
          incident,
    ].take(pageSize).toList();
    if (page.isEmpty) return false;

    final entries = toEntries(page, _now());
    _hasLongHistory = snapshot.plan.hasLongHistory;
    _pagesRead = 1;
    emit(
      state.copyWith(
        status: HistoryStatus.success,
        entries: entries,
        days: groupByDay(filterEntries(entries, state.filter, _now())),
        shownDays: snapshot.plan.shownDays,
        olderCount: snapshot.olderCount,
        hasMore: page.length == pageSize,
        clearError: true,
      ),
    );
    return true;
  }

  /// Reads the plan and the server mode again. False when there is an
  /// identity store but no account in it, so no plan to go on.
  Future<bool> _readPlan() async {
    final identity = await identityStore?.readOrCreate();
    if (isClosed) return false;
    if (identityStore != null && identity?.accountId == null) return false;
    _caps = identity?.caps ?? AccountCaps.free;
    _hasLongHistory =
        await featureAccess?.usableOnceReady(AppFeature.longHistory) ?? false;
    if (!isClosed) {
      emit(
        state.copyWith(
          shownDays: HistoryWindow.shownDays(
            hasLongHistory: _hasLongHistory,
            historyDays: _caps.historyDays ?? AccountCaps.freeHistoryDays,
          ),
        ),
      );
    }
    return true;
  }

  /// The plan moved. Read it again and redraw, so older alarms appear and
  /// the upsell footer goes away.
  void _onPlanChanged() {
    if (isClosed || state.status == HistoryStatus.initial) return;
    unawaited(_reloadPlan());
  }

  Future<void> _reloadPlan() async {
    if (!await _readPlan() || isClosed) return;
    _builtFrom = null;
    await _reload();
  }

  /// True when the list loaded, so the face can say so.
  Future<bool> refresh() async {
    if (isClosed) return false;
    await _incidents.refresh(full: true);
    if (isClosed) return false;
    // The plan can move while the tab sits open, so a pull reads it too.
    await _readPlan();
    if (isClosed) return false;
    _builtFrom = null;
    await _reload();
    return _incidents.state.status != AppDataStatus.failure;
  }

  /// The oldest alarm this tier may show, or null for "everything held".
  DateTime? get window => HistoryWindow.lowerBound(
    hasLongHistory: _hasLongHistory,
    historyDays: _caps.historyDays ?? AccountCaps.freeHistoryDays,
    now: _now(),
  );

  /// Reads the next page off disk. The list calls this near its end.
  Future<void> loadMore() async {
    // A replacement can reset the offset while the old list is still visible.
    while (!isClosed && _firstPage != null) {
      await _firstPage;
    }
    if (isClosed) return;
    final local = store;
    if (local == null || !state.hasMore || state.isLoadingMore) return;
    final version = _listVersion;
    emit(state.copyWith(isLoadingMore: true));

    final now = _now();
    final page = await local.incidents.page(
      window: window,
      // Says the page size at the place that decides it, not only in a
      // default two files away.
      // ignore: avoid_redundant_argument_values
      limit: pageSize,
      offset: _pagesRead * pageSize,
      includeMessages: false,
    );
    if (_outdated(version)) return;
    _pagesRead++;

    final entries = [...state.entries, ...toEntries(page, now)];
    emit(
      state.copyWith(
        entries: entries,
        days: groupByDay(filterEntries(entries, state.filter, now)),
        hasMore: page.length == pageSize,
        isLoadingMore: false,
      ),
    );
  }

  /// Reads the first page and the hidden count again.
  Future<void> _reload({bool skipEmpty = false}) async {
    final local = store;
    if (local == null) {
      _rebuildIfChanged();
      return;
    }
    final read = _readFirstPage(local, ++_listVersion, skipEmpty: skipEmpty);
    _firstPage = read;
    try {
      await read;
    } finally {
      if (identical(read, _firstPage)) _firstPage = null;
    }
    // The preliminary read must join the pending request before it finishes.
    // A final read waits for a newer plan or account to replace its rows.
    while (!skipEmpty && !isClosed && _firstPage != null) {
      await _firstPage;
    }
  }

  Future<void> _readFirstPage(
    LocalStore local,
    int version, {
    required bool skipEmpty,
  }) async {
    final shared = _incidents.state;
    _archiveReadFor = shared;
    if ((skipEmpty || shared.status == AppDataStatus.failure) &&
        !await local.incidents.hasAny()) {
      if (_outdated(version) || skipEmpty) return;
      _pagesRead = 0;
      emit(
        HistoryState(
          status: HistoryStatus.failure,
          filter: state.filter,
          shownDays: state.shownDays,
          errorMessage: shared.errorMessage,
        ),
      );
      return;
    }

    if (_outdated(version)) return;
    final now = _now();
    final bound = window;
    final page = await local.incidents.page(
      window: bound,
      // Keep the page size in sync with loadMore.
      // ignore: avoid_redundant_argument_values
      limit: pageSize,
      includeMessages: false,
    );
    if (_outdated(version)) return;
    final older = await local.incidents.countOlderThan(bound);
    if (_outdated(version)) return;
    _pagesRead = 1;

    final entries = toEntries(page, now);
    emit(
      state.copyWith(
        status: HistoryStatus.success,
        entries: entries,
        days: groupByDay(filterEntries(entries, state.filter, now)),
        olderCount: older,
        hasMore: page.length == pageSize,
        isLoadingMore: false,
        clearError: true,
      ),
    );
  }

  @override
  Future<void> close() async {
    _planChanges.removeListener(_onPlanChanged);
    final closing = super.close();
    await _accessSub?.cancel();
    await _incidentsSub?.cancel();
    return closing;
  }

  void _rebuildIfChanged() {
    if (isClosed) return;
    if (store != null) {
      if (!identical(_archiveReadFor, _incidents.state)) unawaited(_reload());
      return;
    }
    final incidents = _incidents.state;

    if (incidents.status == AppDataStatus.failure) {
      _builtFrom = null;
      emit(
        state.copyWith(
          status: HistoryStatus.failure,
          errorMessage: incidents.errorMessage,
        ),
      );
      return;
    }
    if (!incidents.isReady) return;
    if (identical(incidents.incidents, _builtFrom)) return;
    _builtFrom = incidents.incidents;

    final now = _now();
    final bound = window;
    final all = toEntries(incidents.incidents, now);
    final entries = bound == null
        ? all
        : [
            for (final entry in all)
              if (!entry.startedAt.isBefore(bound.toLocal())) entry,
          ];
    emit(
      state.copyWith(
        status: HistoryStatus.success,
        entries: entries,
        days: groupByDay(filterEntries(entries, state.filter, now)),
        olderCount: all.length - entries.length,
        hasMore: false,
        clearError: true,
      ),
    );
  }

  /// Narrows the list down. Re-derives from what is already loaded, so this
  /// never goes back to the server.
  void applyFilter(HistoryFilter filter) {
    emit(
      state.copyWith(
        filter: filter,
        days: groupByDay(filterEntries(state.entries, filter, _now())),
      ),
    );
  }

  void clearFilter() => applyFilter(HistoryFilter.none);

  /// Keeps the entries that match [filter]. Order is preserved, so the result
  /// is still newest first and ready for [groupByDay].
  ///
  /// The filter can only narrow what the tier already allowed through, so a
  /// 30 day window on a free plan still shows 7 days. The sheet locks those
  /// chips, so this only guards a filter that was set before a plan lapsed.
  static List<HistoryEntry> filterEntries(
    List<HistoryEntry> entries,
    HistoryFilter filter,
    DateTime now,
  ) {
    final cutoff = now.subtract(filter.window);
    return <HistoryEntry>[
      for (final entry in entries)
        if (!entry.startedAt.isBefore(cutoff) &&
            (filter.states.isEmpty || filter.states.contains(entry.state)))
          entry,
    ];
  }

  /// Turns incidents into rows, newest first. Nothing is dropped here: the
  /// window has already been applied by the query that read them.
  static List<HistoryEntry> toEntries(
    List<Incident> incidents,
    DateTime now,
  ) {
    final entries = <HistoryEntry>[];

    for (final incident in incidents) {
      final startedAt = incident.openedAt;
      if (startedAt == null) continue;

      final stoppedAt =
          incident.ackedAt ?? incident.closedAt ?? incident.lastMessageAt;

      entries.add(
        HistoryEntry(
          id: incident.id,
          topic: incident.topic,
          // The model keeps UTC, which is right for a model. Everything the
          // user reads is local, and History was the one screen that forgot:
          // the same incident read 05:31 here and 13:31 on topic detail.
          startedAt: startedAt.toLocal(),
          state: incident.incidentState,
          ringDuration: stoppedAt == null
              ? (incident.isOpen ? now.difference(startedAt) : null)
              : stoppedAt.difference(startedAt),
        ),
      );
    }

    entries.sort((a, b) => b.startedAt.compareTo(a.startedAt));
    return entries;
  }

  /// Groups sorted entries into days, keeping the newest day first.
  static List<HistoryDay> groupByDay(List<HistoryEntry> entries) {
    final days = <HistoryDay>[];
    for (final entry in entries) {
      if (days.isNotEmpty && days.last.day == entry.day) {
        days.last.entries.add(entry);
      } else {
        days.add(HistoryDay(day: entry.day, entries: [entry]));
      }
    }
    return days;
  }
}
