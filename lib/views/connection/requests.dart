import 'dart:async';

import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/core/controller.dart';
import 'package:fl_clash/core/method.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/features/features.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/providers.dart';
import 'package:fl_clash/state.dart';
import 'package:fl_clash/widgets/widgets.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'connection_poller.dart';
import 'http_capture.dart';
import 'requests_detail_pane.dart';

export 'requests_detail_pane.dart' show RequestsSegment;

/// Every connection of this run, open or closed, newest first, and in a
/// segment of their own the DNS queries. The log the Core's events keep is
/// shown as it changes; polling the open connections adds their speeds and
/// settles what the events missed.
class RequestsView extends ConsumerStatefulWidget {
  final ScrollController? scrollController;
  final RequestsSegment segment;
  final ConnectionStatus status;
  final Future<List<TrackerInfo>> Function()? connectionsReader;
  final MitmQuery? httpQuery;

  const RequestsView({
    super.key,
    this.scrollController,
    this.segment = RequestsSegment.connections,
    this.status = ConnectionStatus.all,
    @visibleForTesting this.connectionsReader,
    @visibleForTesting this.httpQuery,
  });

  @override
  ConsumerState<RequestsView> createState() => _RequestsViewState();
}

class _RequestsViewState extends ConsumerState<RequestsView>
    with
        WidgetsBindingObserver,
        ActivePollingMixin<RequestsView>,
        RouteMotionHoldMixin<RequestsView> {
  final _rows = ConnectionRows();
  var _query = '';
  var _rowsQuery = '';
  final _filters = connectionFilters();
  final _selected = ValueNotifier<String?>(null);
  late var _segment = widget.segment;

  /// Each segment shown so far, kept as it was left while another shows.
  final _bodies = <RequestsSegment, Widget>{};
  final _kept = <RequestsSegment, Offstage>{};
  final _scrollControllers = <RequestsSegment, ScrollController>{};

  /// Hidden segments that missed a change, brought up to date when shown.
  final _behind = <RequestsSegment>{};
  final _dnsFeed = DnsQueryFeed();
  final _dnsFilters = dnsFilters();
  final _dnsSelected = ValueNotifier<DnsQuery?>(null);
  List<DnsQuery>? _dnsOffered;
  final _httpFeed = HttpRequestFeed();
  final _httpFilters = httpFilters();
  final _httpSelected = ValueNotifier<int?>(null);
  List<MitmExchangeSummary>? _httpOffered;
  var _httpRuns = 0;

  BuildContext? _sheet;

  /// Whether the detail stands beside the list rather than in a sheet.
  var _split = false;
  late final _menuActions = TrackerMenuActions(
    close: _closeConnection,
    onlyApp: _onlyApp,
    hideHost: _hideHost,
  );
  final _poller = ConnectionPoller();

  CoreController get _core => ref.read(coreHandlerProvider);

  /// The dashboard's sheet can show over this page, each refreshing its own.
  late final _refreshTag = (FunctionTag.requests, this);
  late final _dnsRefreshTag = (FunctionTag.dnsQueries, this);

  @override
  void initState() {
    super.initState();
    _rows
      ..addListener(_offerCounts)
      ..addListener(_dropGone);
    _dnsFeed.addListener(_offerDns);
    _httpFeed.addListener(_offerHttp);
    _follow();
    _filters
      ..status = widget.status
      ..addListener(_showWhere);
    if (_segment == RequestsSegment.http &&
        !_showsHttp(ref.read(patchClashConfigProvider))) {
      _segment = RequestsSegment.connections;
    }
    ref.listenManual(patchClashConfigProvider.select(_showsHttp), (_, shows) {
      if (!shows && _segment == RequestsSegment.http) {
        _setSegment(RequestsSegment.connections);
      }
    });
    ref.listenManual(requestsProvider.select((state) => state.revision), (
      _,
      _,
    ) {
      _dropGone();
      _scheduleRefresh();
    });
    ref.listenManual(patchClashConfigProvider.select(httpCapturing), (
      _,
      capturing,
    ) {
      if (!capturing) {
        _httpSelected.value = null;
        _httpFeed.hovered = false;
      }
    });
    ref.listenManual(coreStatusProvider, (previous, next) {
      if (previous == CoreStatus.connected && next != CoreStatus.connected) {
        _httpFeed.reset();
        _httpSelected.value = null;
      }
    });
    _setDnsQueries(ref.read(dnsQueriesProvider).list);
    ref.listenManual(dnsQueriesProvider.select((state) => state.revision), (
      _,
      _,
    ) {
      throttler.call(_dnsRefreshTag, () {
        if (!mounted) {
          return;
        }
        updateWhenRouteSettled(
          () => _setDnsQueries(ref.read(dnsQueriesProvider).list),
        );
      }, duration: renderThrottleDuration);
    });
  }

  void _followDns() {
    _dnsFeed.following = true;
    _setDnsQueries(ref.read(dnsQueriesProvider).list);
  }

  void _setDnsQueries(List<DnsQuery> dnsQueries) {
    if (_segment != RequestsSegment.dns) {
      _behind.add(RequestsSegment.dns);
      return;
    }
    _dnsFeed.offer(dnsQueries);
  }

  void _offerDns() {
    final shown = _dnsFeed.items;
    if (identical(shown, _dnsOffered)) {
      return;
    }
    _dnsOffered = shown;
    _dnsFilters.offer(shown);
    final selected = _dnsSelected.value;
    if (selected != null && !shown.any((query) => identical(query, selected))) {
      _dnsSelected.value = null;
    }
  }

  List<IconButtonData> _buildActions() {
    if (_feed != RequestFeed.live) {
      return const [];
    }
    return [
      IconButtonData(
        glyph: AppGlyphs.clearAll,
        tooltip: context.appLocalizations.closeConnections,
        onPressed: () => _liveFeed.currentState?.closeAll(),
      ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final body = RecordFilterScope(
      onFilter: _filters.add,
      child: ListenableBuilder(
        listenable: _filters,
        builder: (_, _) => _buildBody(),
      ),
    );
    return ListenableBuilder(
      listenable: Listenable.merge([_filters, _filters.options]),
      child: body,
      builder: (context, body) {
        final pinned = !ViewScope.isMobileOf(context);
        return Scaffold(
          title: _labelOf(_feed),
          titleMenuItems: _buildFeedMenu(),
          searchState: AppBarSearchState(onSearch: _search),
          keywords: _filters.keywordsOf(pinned: pinned),
          iconActions: _buildActions(),
          menuItems: _filters.menuItems(context, pinned: pinned),
          body: body!,
        );
      },
    );
  }

  String _labelOf(RequestFeed feed) => switch (feed) {
    RequestFeed.recent => context.appLocalizations.recentRequests,
    RequestFeed.live => context.appLocalizations.running,
  };

  List<PopupMenuItem> _buildFeedMenu() {
    return [
      for (final feed in RequestFeed.values)
        PopupMenuItem(
          label: _labelOf(feed),
          checked: feed == _feed,
          onPressed: () => _selectFeed(feed),
        ),
    ];
  }

  Widget _buildBody() {
    return switch (_feed) {
      RequestFeed.recent => _RecentFeed(
        listController: _recent,
        filters: _filters,
        scrollController: widget.scrollController,
        onResumeToEnd: _showLatestRequests,
      ),
      RequestFeed.live => _LiveFeed(
        key: _liveFeed,
        listController: _live,
        filters: _filters,
        scrollController: widget.scrollController,
        connectionsReader: widget.connectionsReader,
      ),
    };
  }
}

class _RecentFeed extends StatefulWidget {
  final TrackerInfoListController listController;
  final RecordFilterController<TrackerInfo> filters;
  final ScrollController? scrollController;
  final VoidCallback onResumeToEnd;

  const _RecentFeed({
    required this.listController,
    required this.filters,
    required this.scrollController,
    required this.onResumeToEnd,
  });

  @override
  State<_RecentFeed> createState() => _RecentFeedState();
}

class _RecentFeedState extends State<_RecentFeed> {
  late final ScrollController _scrollController;
  late final _physics = FollowEndScrollPhysics(
    isFollowing: () => widget.listController.value.autoScrollToEnd,
  );

  @override
  void initState() {
    super.initState();
    _scrollController =
        widget.scrollController ?? sheetScrollController(context);
  }

  @override
  void dispose() {
    throttler.cancel(_refreshTag);
    throttler.cancel(_dnsRefreshTag);
    for (final controller in _scrollControllers.values) {
      if (controller != widget.scrollController) {
        controller.dispose();
      }
    }
    _rows.dispose();
    _filters.dispose();
    _selected.dispose();
    _dnsFeed.dispose();
    _dnsFilters.dispose();
    _dnsSelected.dispose();
    _httpFeed.dispose();
    _httpFilters.dispose();
    _httpSelected.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final appLocalizations = context.appLocalizations;
    return ValueListenableBuilder<TrackerInfosState>(
      valueListenable: widget.listController,
      builder: (context, state, _) {
        final requests = widget.filters.apply(state.list);
        return NullStatusSwitcher(
          isEmpty: requests.isEmpty,
          isSearching: state.isSearching || widget.filters.isFiltering,
          nullStatus: NullStatus(
            label: appLocalizations.nullTip(appLocalizations.requests),
            illustration: NullStatusIllustration.requests,
          ),
          child: RecordTableFrame<TrackerInfo>(
            tableId: 'requests',
            items: requests,
            reverse: true,
            columnsOf: (width) =>
                trackerInfoColumns(context, width: width, isLive: false),
            builder: (context, table, requests) {
              final padding = EdgeInsets.only(
                top: context.contentTopPadding,
                bottom: 16 + context.bottomInset,
              );
              final detailTitle = appLocalizations.details(
                appLocalizations.request,
              );
              final groups = widget.filters.groupsOf(requests, reverse: true);
              if (groups != null) {
                return FloatingScrollbar(
                  controller: _scrollController,
                  hintBuilder: (fraction) {
                    final index = (fraction * (groups.length - 1)).round();
                    return groups[index].items.first.start.showFull;
                  },
                  child: TrackerInfoGroupedList(
                    groups: groups,
                    grouping: widget.filters.value.grouping!,
                    isLive: false,
                    controller: _scrollController,
                    padding: padding,
                    table: table,
                    detailTitle: detailTitle,
                  ),
                );
              }
              return Align(
                alignment: Alignment.topCenter,
                child: FloatingScrollbar(
                  controller: _scrollController,
                  hintBuilder: (fraction) {
                    final index = (fraction * (requests.length - 1)).round();
                    return requests[index].start.showFull;
                  },
                  child: ScrollToEndBox(
                    controller: _scrollController,
                    enable: state.autoScrollToEnd,
                    onCancelToEnd: () {
                      widget.listController.setAutoScrollToEnd(false);
                    },
                    onResumeToEnd: () {
                      widget.onResumeToEnd();
                    },
                    child: TrackerInfoList(
                      reverse: true,
                      shrinkWrap: true,
                      physics: _physics,
                      controller: _scrollController,
                      padding: padding,
                      trackerInfos: requests,
                      table: table,
                      detailTitle: detailTitle,
                    ),
                  ),
                ),
              );
            },
          ),
        );
      },
    );
  }
}

class _LiveFeed extends ConsumerStatefulWidget {
  final TrackerInfoListController listController;
  final RecordFilterController<TrackerInfo> filters;
  final ScrollController? scrollController;
  final Future<List<TrackerInfo>> Function()? connectionsReader;

  const _LiveFeed({
    super.key,
    required this.listController,
    required this.filters,
    required this.scrollController,
    required this.connectionsReader,
  });

  @override
  ConsumerState<_LiveFeed> createState() => _LiveFeedState();
}

class _LiveFeedState extends ConsumerState<_LiveFeed>
    with
        WidgetsBindingObserver,
        ActivePollingMixin<_LiveFeed>,
        RouteMotionHoldMixin<_LiveFeed> {
  CoreController get _core => ref.read(coreHandlerProvider);

  var _ranking = TrackerRanking.empty;
  var _reads = 0;
  var _shownRead = 0;
  late final ScrollController _scrollController;
  var _loaded = false;

  @override
  void initState() {
    super.initState();
    _scrollController =
        widget.scrollController ?? sheetScrollController(context);
  }

  @override
  Duration get pollInterval => const Duration(seconds: 1);

  @override
  Future<void> poll(PollGuard isCurrent) async {
    await Future.wait([
      _readConnections(),
      if (_segment == RequestsSegment.http) _readHttp(),
    ]);
  }

  Future<void> _readHttp() async {
    final query =
        widget.httpQuery ??
        (ref.read(coreStatusProvider) == CoreStatus.connected
            ? _core.queryMitmExchanges
            : null);
    if (query == null || !httpCapturing(ref.read(patchClashConfigProvider))) {
      return;
    }
    try {
      await _httpFeed.read(query);
    } catch (error) {
      commonPrint.log(
        'queryMitmExchanges error: $error',
        logLevel: coreFailureLogLevel(error),
      );
    }
    if (!mounted) {
      return;
    }
    final restarted = _httpFeed.runs != _httpRuns;
    _httpRuns = _httpFeed.runs;
    final selected = _httpSelected.value;
    if (selected != null &&
        (restarted || !_httpFeed.items.any((item) => item.id == selected))) {
      _httpSelected.value = null;
    }
  }

  Future<List<TrackerInfo>?> _readConnections() async {
    final read = ++_reads;
    final rank = rankAfter(_ranking);
    try {
      final connectionsReader = widget.connectionsReader;
      final ranked = connectionsReader != null
          ? rank(await connectionsReader())
          : ref.read(coreStatusProvider) == CoreStatus.connected
          ? await _core.getConnectionsWith(rank)
          : rank(const []);
      // A refresh after closing a connection can overlap a poll.
      if (read < _shownRead) {
        return null;
      }
      _shownRead = read;
      _ranking = ranked.ranking;
      return ranked.trackerInfos;
    } catch (error) {
      commonPrint.log(
        'clearDnsCache error: $error',
        logLevel: coreFailureLogLevel(error),
      );
    }
  }

  void _showConnections(List<TrackerInfo>? trackerInfos) {
    if (!_loaded) {
      showFirstContent(() {
        setState(() => _loaded = true);
        // A failed read must not leave the controller's list from the last visit.
        _applyConnections(trackerInfos ?? const []);
      });
      return;
    }
    updateWhenRouteSettled(() => _applyConnections(trackerInfos));
  }

  void _applyConnections(List<TrackerInfo>? trackerInfos) {
    if (trackerInfos == null) {
      return;
    }
    widget.listController.setTrackerInfos(trackerInfos);
    widget.filters.offer(widget.listController.value.trackerInfos);
  }

  Future<void> _closeConnection(TrackerInfo trackerInfo) =>
      _close(() => _core.closeConnection(trackerInfo.id));

  Future<void> _closeActiveConnections() async {
    final count = ref.read(requestsProvider).activeCount;
    if (count == 0) {
      return;
    }
    final appLocalizations = context.appLocalizations;
    final confirmed = await dialogs.showMessage(
      title: appLocalizations.closeActiveConnections,
      message: TextSpan(
        text: appLocalizations.closeActiveConnectionsTip(count),
      ),
      confirmText: appLocalizations.close,
      destructive: true,
    );
    if (confirmed == true && mounted) {
      await _close(_core.closeConnections);
    }
  }

  List<PopupMenuItem> _buildMenuItems({
    required bool hasActive,
    required bool offersCapture,
  }) {
    final appLocalizations = context.appLocalizations;
    final section = offersCapture ? const PopupMenuSection() : null;
    return [
      if (offersCapture)
        ...httpCaptureMenuItems(
          ref,
          appLocalizations,
          mitm: ref.watch(
            patchClashConfigProvider.select((state) => state.mitm),
          ),
          isAndroid: system.isAndroid,
        ),
      ...switch (_segment) {
        RequestsSegment.connections => [
          PopupMenuItem(
            label: appLocalizations.closeActiveConnections,
            danger: true,
            section: section,
            onPressed: hasActive ? _closeActiveConnections : null,
          ),
        ],
        RequestsSegment.http => const <PopupMenuItem>[],
        RequestsSegment.dns => [
          PopupMenuItem(
            label: appLocalizations.clearDnsCache,
            section: section,
            onPressed: _clearDnsCache,
          ),
        ],
      },
    ];
  }

  @override
  Widget build(BuildContext context) {
    final hasActive = ref.watch(
      requestsProvider.select((log) => log.activeCount > 0),
    );
    final showsHttp = ref.watch(patchClashConfigProvider.select(_showsHttp));
    final offersCapture = ref.watch(
      patchClashConfigProvider.select(_offersCapture),
    );
    final body = Stack(
      fit: StackFit.passthrough,
      children: [
        for (final segment in RequestsSegment.values)
          if (segment == _segment || _bodies.containsKey(segment))
            _keptSegment(segment),
      ],
    );
    final mobile = ViewScope.isMobileOf(context);
    return TrackerMenuScope(
      actions: _menuActions,
      child: TrackerClock(
        child: WidthBuilder(
          builder: (context, width) {
            final split = !mobile && width >= _splitMinWidth;
            if (split != _split) {
              _split = split;
              WidgetsBinding.instance.addPostFrameCallback(
                (_) => _settleDetail(),
              );
            }
            return _buildPage(
              body,
              split: split,
              hasActive: hasActive,
              showsHttp: showsHttp,
              offersCapture: offersCapture,
            );
          },
        ),
      ),
    );
  }

  /// A hidden segment's list keeps its place and does no work: its clock
  /// stops and the changes it misses wait for it to show.
  Widget _keptSegment(RequestsSegment segment) {
    final shown = segment == _segment;
    if (_kept[segment] case final kept? when kept.offstage != shown) {
      return kept;
    }
    return _kept[segment] = Offstage(
      key: ValueKey(segment),
      offstage: !shown,
      child: ExcludeFocus(
        excluding: !shown,
        child: TickerMode(
          enabled: shown,
          child: _bodies[segment] ??= _buildSegment(segment),
        ),
      ),
    );
  }

  Widget _buildSegment(RequestsSegment segment) {
    final scrollController = _scrollControllers[segment] =
        segment == widget.segment
        ? widget.scrollController ?? sheetScrollController(context)
        : sheetScrollController(context);
    return switch (segment) {
      RequestsSegment.connections => TrackerClock(
        child: RecordFilterScope(
          onFilter: _filters.add,
          child: ListenableBuilder(
            listenable: _rows,
            builder: (context, _) => _buildBody(context, scrollController),
          ),
        ),
      ),
      RequestsSegment.http => _buildHttp(scrollController),
      RequestsSegment.dns => DnsQueryList(
        feed: _dnsFeed,
        filters: _dnsFilters,
        scrollController: scrollController,
        selected: _dnsSelected,
        onSelect: _selectDns,
        onFollow: _followDns,
      ),
    };
  }

  /// The selection moves between the sheet and the pane as the page's width
  /// crosses where the pane fits.
  void _settleDetail() {
    if (!mounted) {
      return;
    }
    if (_split) {
      _closeSheet();
      return;
    }
    _dropSelectionsBut(_segment);
    if (_hasSelection && _sheet == null) {
      _openSheet();
    }
  }

  Widget _buildPage(
    Widget body, {
    required bool split,
    required bool hasActive,
    required bool showsHttp,
    required bool offersCapture,
  }) {
    final mobile = ViewScope.isMobileOf(context);
    final list = mobile
        ? body
        : TrackerSelection(selected: _selected, onSelect: _select, child: body);
    final header = _buildHeader(showsHttp: showsHttp);
    return Scaffold(
      title: PageLabel.requests.label,
      searchState: AppBarSearchState(onSearch: _search),
      header: split ? null : header,
      menuItems: _buildMenuItems(
        hasActive: hasActive,
        offersCapture: offersCapture,
      ),
      body: split ? _buildSplit(header, list) : list,
    );
  }

  /// The bar spans both panes; the list keeps its header to itself, and the
  /// pane beside it starts level with the header.
  Widget _buildSplit(Widget header, Widget list) {
    return Builder(
      builder: (context) {
        final barInset = MediaQuery.paddingOf(context).top;
        return Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              width: _listWidth,
              child: Padding(
                padding: EdgeInsets.only(top: barInset),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    header,
                    Expanded(
                      child: MediaQuery.removePadding(
                        context: context,
                        removeTop: true,
                        child: FloatingBarScope(
                          inset: 0,
                          child: TopInsetScope(inset: 0, child: list),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            Expanded(
              child: RequestsDetailPane(
                segment: _segment,
                selected: _selected,
                rows: _rows,
                dnsSelected: _dnsSelected,
                httpSelected: _httpSelected,
                detailTitle: _detailTitle,
                top: _headerTop,
                onOpenConnection: _openConnection,
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildHeader({required bool showsHttp}) {
    return Padding(
      padding: const EdgeInsets.only(top: _headerTop, bottom: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 12,
        children: [
          Padding(
            padding: EdgeInsets.symmetric(
              horizontal: context.listInsets.margin,
            ),
            child: ConnectedButtonBar<RequestsSegment>(
              segments: [
                (
                  RequestsSegment.connections,
                  context.appLocalizations.connections,
                ),
                if (showsHttp) (RequestsSegment.http, 'HTTP'),
                (RequestsSegment.dns, 'DNS'),
              ],
              value: _segment,
              onChanged: _setSegment,
            ),
          ),
          switch (_segment) {
            RequestsSegment.connections => ConditionFilterRow(
              controller: _filters,
            ),
            RequestsSegment.http => ConditionFilterRow(
              controller: _httpFilters,
            ),
            RequestsSegment.dns => ConditionFilterRow(controller: _dnsFilters),
          },
        ],
      ),
    );
  }

  Widget _buildHttp(ScrollController scrollController) {
    return Consumer(
      builder: (context, ref, _) {
        final appLocalizations = context.appLocalizations;
        final hasModule = ref.watch(
          mitmModulesProvider.select(
            (state) => state.value?.any((module) => module.enabled) == true,
          ),
        );
        final noHost = ref.watch(
          patchClashConfigProvider.select(
            (state) => httpCaptureHasNoHost(state, hasModule),
          ),
        );
        return HttpRequestList(
          feed: _httpFeed,
          filters: _httpFilters,
          scrollController: scrollController,
          selected: _httpSelected,
          onSelect: _selectHttp,
          emptyDescription: noHost ? appLocalizations.httpCaptureNoHosts : null,
        );
      },
    );
  }

  Widget _buildBody(BuildContext context, ScrollController scrollController) {
    final appLocalizations = context.appLocalizations;
    return TrackerRepeats(
      counts: _rows.repeats,
      child: RecordFeedView<String>(
        rows: _rows,
        isEmpty: _rows.shownCount == 0,
        isSearching:
            SearchQuery(_query).isNotEmpty || _filters.narrowsPastStatus,
        nullStatus: NullStatus(
          label: _filters.status.emptyLabel(appLocalizations),
          illustration: NullStatusIllustration.connections,
        ),
        controller: scrollController,
        timeAt: (fraction) => _rows.atFraction(fraction)?.start,
        following: _rows.following,
        onStopFollowing: () => _rows.following = false,
        onFollow: _follow,
        onHover: (hovered) => _rows.hovered = hovered,
        itemBuilder: trackerInfoRows(
          _rows,
          detailTitle: _detailTitleOf(context),
          onClose: _closeConnection,
        ),
        addAutomaticKeepAlives: false,
      ),
    );
  }
}

bool _showsHttp(PatchClashConfig state) => rsFeature && httpCapturing(state);

bool _offersCapture(PatchClashConfig state) => rsFeature && state.mitm.enable;

const _listWidth = 392.0;
const _headerTop = 4.0;
final _splitMinWidth = _listWidth + RequestsDetailPane.minWidth;
