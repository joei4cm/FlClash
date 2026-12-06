import 'package:collection/collection.dart';
import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/ui/icons/icons.dart';
import 'package:fl_clash/widgets/widgets.dart';
import 'package:flutter/widgets.dart';

import 'detail_tabs.dart';
import 'mitm_exchanges.dart';

String _endpointText(String ip, String port) {
  if (ip.isEmpty) {
    return '';
  }
  if (port.isNotEmpty) {
    return '$ip:$port';
  }
  return ip;
}

void showTrackerInfoDetail(
  BuildContext context,
  TrackerInfo trackerInfo,
  String title,
) {
  showNestedSheet<void>(
    context,
    builder: (_) => Scaffold(
      body: TrackerInfoDetailView(trackerInfo: trackerInfo),
      title: title,
    ),
  );
}

List<PopupMenuItem> trackerInfoMenuItems(
  BuildContext context,
  TrackerInfo trackerInfo, {
  ValueChanged<TrackerInfo>? onClose,
}) {
  final appLocalizations = context.appLocalizations;
  final metadata = trackerInfo.metadata;
  final destination = trackerEndpointText(
    metadata.destinationIP,
    metadata.destinationPort,
  );
  final menuActions = TrackerMenuScope.of(context);
  final close = onClose ?? menuActions?.close;
  final onlyApp = menuActions?.onlyApp;
  final hideHost = menuActions?.hideHost;
  // The row that opened the menu can leave the list before its sheet opens.
  final formHost = Navigator.of(context).overlay!.context;
  return [
    if (close != null && trackerInfo.isActive)
      PopupMenuItem(
        glyph: AppGlyphs.block,
        label: appLocalizations.closeConnection,
        danger: true,
        onPressed: () => close(trackerInfo),
      ),
    if (metadata.host.isNotEmpty)
      copyMenuItem(
        appLocalizations.copyHost,
        trackerCopyText(trackerInfo),
        section: const PopupMenuSection(),
      ),
    if (metadata.host.isEmpty && destination.isNotEmpty)
      copyMenuItem(
        appLocalizations.copyDestination,
        trackerCopyText(trackerInfo),
        section: const PopupMenuSection(),
      ),
    if (onlyApp != null && metadata.process.isNotEmpty)
      PopupMenuItem(
        glyph: AppGlyphs.filter,
        label: appLocalizations.onlyThisApp,
        section: const PopupMenuSection(),
        onPressed: () => onlyApp(trackerInfo),
      ),
    if (hideHost != null && trackerInfo.title.isNotEmpty)
      PopupMenuItem(
        glyph: AppGlyphs.eyeOff,
        label: appLocalizations.hideThisHost,
        section: onlyApp == null || metadata.process.isEmpty
            ? const PopupMenuSection()
            : null,
        onPressed: () => hideHost(trackerInfo),
      ),
    if (rsFeature && metadata.mitm)
      PopupMenuItem(
        glyph: AppGlyphs.eye,
        label: appLocalizations.viewHttp,
        section: const PopupMenuSection(),
        onPressed: () => showTrackerInfoDetail(
          formHost,
          trackerInfo,
          appLocalizations.details(appLocalizations.connection),
          opensRequests: true,
        ),
      ),
  ];
}

class TrackerInfoItem extends StatelessWidget {
  final TrackerInfo trackerInfo;
  final ValueChanged<TrackerInfo>? onClose;
  final String detailTitle;

  /// With its latest traffic, which [traffic] tells of.
  final ValueGetter<TrackerInfo>? latest;
  final Listenable? traffic;

  const TrackerInfoItem({
    super.key,
    required this.trackerInfo,
    this.onClose,
    required this.detailTitle,
    this.latest,
    this.traffic,
  });

  @override
  Widget build(BuildContext context) {
    return ContextMenuRegion(
      menuItems: trackerInfoMenuItems(context, trackerInfo, onClose: onClose),
      child: RecordListItem(
        onTap: () => showTrackerInfoDetail(
          context,
          latest?.call() ?? trackerInfo,
          detailTitle,
        ),
        header: _buildHeader(context),
        body: _TrackerInfoBody(trackerInfo: trackerInfo),
      ),
    );
  }

  Widget _buildRow(BuildContext context, {required bool selected}) {
    final colorScheme = context.colorScheme;
    final metadata = trackerInfo.metadata;
    final secondary = colorScheme.onSurfaceVariant;
    final failure = trackerInfo.failure;
    final row = DecorationListItem(
      isSelected: selected,
      leading: TrackerAppWell(trackerInfo: trackerInfo, size: 40),
      title: Text(
        metadata.host.isNotEmpty
            ? metadata.host
            : trackerEndpointText(
                metadata.destinationIP,
                metadata.destinationPort,
              ),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: AppTextStyle.subheadline.of(context),
      ),
      subtitle: DefaultTextStyle.merge(
        style: AppTextStyle.caption1
            .of(context)
            .toTabular
            .copyWith(color: secondary),
        child: failure != null
            ? RecordLabelLine(
                labels: trackerLabels(context, trackerInfo),
                underTitle: true,
              )
            : TrackerLifetime(
                trackerInfo: trackerInfo,
                builder: (lifetime) => RecordLabelLine(
                  underTitle: true,
                  labels: [
                    if (trackerInfo.chains.lastOrNull case final node?
                        when node.isNotEmpty)
                      RecordLabel(label: node),
                    RecordLabel(label: lifetime),
                    ...trackerLabels(context, trackerInfo, failure: false),
                  ],
                ),
              ),
      ),
      trailing: switch ((traffic, latest)) {
        (final traffic?, final latest?) => ListenableBuilder(
          listenable: traffic,
          builder: (context, _) {
            final trackerInfo = latest();
            return MemoBuilder(
              inputs: [trackerInfo],
              builder: (_) => TrackerTraffic(trackerInfo: trackerInfo),
            );
          },
        ),
        _ => TrackerTraffic(trackerInfo: trackerInfo),
      },
      onPressed: () =>
          openTrackerInfo(context, latest?.call() ?? trackerInfo, detailTitle),
    );
    return ContextMenuRegion(
      menuBuilder: (context) => trackerInfoMenuItems(
        context,
        latest?.call() ?? trackerInfo,
        onClose: onClose,
      ),
      child: selected ? RecordSelectedRow(child: row) : row,
    );
  }
}

class TrackerTraffic extends StatelessWidget {
  final TrackerInfo trackerInfo;

  const _TrackerInfoBody({required this.trackerInfo});

  Widget _buildTitle(BuildContext context, RecordTextStyles styles) {
    final metadata = trackerInfo.metadata;
    final title = Text.rich(
      TextSpan(
        children: [
          TextSpan(
            text: _endpointText(trackerInfo.title, metadata.destinationPort),
            style: styles.title,
          ),
          if (metadata.host.isNotEmpty && metadata.destinationIP.isNotEmpty)
            TextSpan(
              text: '  ${metadata.destinationIP}',
              style: styles.secondary,
            ),
        ],
      ),
    );
    final process = metadata.process;
    if (process.isEmpty) {
      return title;
    }
    return OwnPackageIcon(
      packageName: process,
      size: 24,
      builder: (context, icon) => icon == null
          ? title
          : Row(
              spacing: 8,
              children: [
                GestureDetector(
                  onTap: () => RecordFilterScope.add(
                    context,
                    RecordFilter(RecordFacetKind.app, process),
                  ),
                  child: icon,
                ),
                Flexible(child: title),
              ],
            ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = context.colorScheme;
    final secondary = colorScheme.onSurfaceVariant;
    final total = (trackerInfo.upload + trackerInfo.download).traffic.show;
    final active = trackerInfo.isActive;
    return PlainTextLines(spacing: 2, [
      (
        text: active ? trackerSpeedText(trackerInfo) : total,
        style: AppTextStyle.footnote
            .of(context, emphasized: active)
            .toTabular
            .copyWith(color: active ? colorScheme.onSurface : secondary),
      ),
      if (active)
        (
          text: total,
          style: AppTextStyle.caption2
              .of(context)
              .toTabular
              .copyWith(color: secondary),
        ),
        if (source.isNotEmpty) Text(source, style: styles.secondary),
      ],
    );
  }
}

/// Adds the host of a connection to the hostnames or excludes it, so that the
/// list can be filled from what the apps really connect to.
class _MitmHostSection extends ConsumerWidget {
  final Metadata metadata;

  const _MitmHostSection({required this.metadata});

  Future<void> _confirm(
    BuildContext context,
    WidgetRef ref, {
    required String title,
    required String tip,
    required Mitm Function(Mitm) update,
  }) async {
    final res = await dialogs.showMessage(
      title: title,
      message: TextSpan(text: tip),
    );
    if (res != true) {
      return;
    }
    ref
        .read(patchClashConfigProvider.notifier)
        .update((state) => state.copyWith(mitm: update(state.mitm)));
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final host = metadata.host;
    final (enable, hostname) = ref.watch(
      patchClashConfigProvider.select(
        (state) => (state.mitm.enable, state.mitm.hostname),
      ),
    );
    if (!enable || host.isEmpty || metadata.network.toLowerCase() != 'tcp') {
      return const SizedBox.shrink();
    }
    final appLocalizations = context.appLocalizations;
    final decrypted = metadata.mitm || metadata.mitmRefused;
    final excludes =
        !hostname.contains('-$host') && (decrypted || hostname.contains(host));
    final title = excludes
        ? appLocalizations.mitmExcludeHost
        : appLocalizations.mitmDecryptHost;
    return generateSection(
      title: appLocalizations.mitm,
      items: [
        ListItem(
          title: Text(title),
          onTap: () => _confirm(
            context,
            ref,
            title: title,
            tip: excludes
                ? appLocalizations.mitmExcludeHostTip(host)
                : appLocalizations.mitmDecryptHostTip(host),
            update: (mitm) =>
                excludes ? mitm.excludingHost(host) : mitm.decryptingHost(host),
          ),
        ),
      ],
      footer: metadata.mitmRefused
          ? appLocalizations.mitmClientRefusedCertificate
          : null,
    );
  }
}

class TrackerInfoDetailView extends ConsumerWidget {
  final TrackerInfo trackerInfo;

  const TrackerInfoDetailView({super.key, required this.trackerInfo});

  Widget _buildChains(BuildContext context) {
    return DetailRow(
      title: context.appLocalizations.proxyChains,
      value: Wrap(
        spacing: 6,
        runSpacing: 4,
        alignment: WrapAlignment.end,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          for (final (index, chain) in trackerInfo.chains.reversed.indexed)
            Row(
              mainAxisSize: MainAxisSize.min,
              spacing: 6,
              children: [
                if (index > 0) const RecordArrow(),
                Flexible(child: MetaChip(label: chain)),
              ],
            ),
        ],
      ),
    );
  }

  List<Widget> _buildRows(List<(String, String)> entries) {
    return [
      for (final (title, value) in entries)
        if (value.isNotEmpty) DetailRow.text(title: title, value: value),
    ];
  }

  Widget _buildOverview(BuildContext context) {
    final appLocalizations = context.appLocalizations;
    final metadata = trackerInfo.metadata;
    return ListView(
      padding: const EdgeInsets.symmetric(horizontal: 16).copyWith(
        bottom: 20 + context.bottomInset,
        top: context.sectionsTopPadding,
      ),
      children: [
        generateSection(
          title: appLocalizations.basicInfo,
          items: _buildRows([
            (appLocalizations.creationTime, trackerInfo.start.showFull),
            (appLocalizations.networkType, metadata.network),
            (appLocalizations.process, trackerInfo.progressText),
            (appLocalizations.rule, trackerInfo.ruleText),
            (appLocalizations.upload, trackerInfo.upload.traffic.show),
            (appLocalizations.download, trackerInfo.download.traffic.show),
          ]),
        ),
        generateSection(
          title: appLocalizations.address,
          items: _buildRows([
            (appLocalizations.host, metadata.host),
            (
              appLocalizations.source,
              _endpointText(metadata.sourceIP, metadata.sourcePort),
            ),
            (
              appLocalizations.destination,
              _endpointText(metadata.destinationIP, metadata.destinationPort),
            ),
            (
              appLocalizations.destinationGeoIP,
              metadata.destinationGeoIP.join(' '),
            ),
            (appLocalizations.destinationIPASN, metadata.destinationIPASN),
            (appLocalizations.remoteDestination, metadata.remoteDestination),
          ]),
        ),
        generateSection(
          title: appLocalizations.proxies,
          items: [
            ..._buildRows([
              (appLocalizations.specialProxy, metadata.specialProxy),
              (appLocalizations.specialRules, metadata.specialRules),
              (appLocalizations.dnsMode, metadata.dnsMode?.name ?? ''),
            ]),
            _buildChains(context),
          ],
        ),
        if (rsFeature) _MitmHostSection(metadata: metadata),
      ],
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final appLocalizations = context.appLocalizations;
    final capturing =
        trackerInfo.metadata.mitm &&
        ref.watch(
          patchClashConfigProvider.select(
            (state) => state.mitm.enable && state.mitm.capture,
          ),
        );
    return DetailTabs(
      tabs: [
        (appLocalizations.overview, _buildOverview),
        if (capturing)
          (
            appLocalizations.httpRequests,
            (_) => MitmExchangesView(trackerInfo: trackerInfo),
          ),
      ],
    );
  }
}
