import 'dart:async';

import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/l10n/l10n.dart';
import 'package:fl_clash/providers/config.dart';
import 'package:fl_clash/providers/state.dart';
import 'package:fl_clash/ui/icons/icons.dart';
import 'package:fl_clash/widgets/widgets.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'font_family.dart';
import 'theme_color.dart';
import 'theme_preview.dart';
import 'theme_text_scale.dart';

class ThemeView extends StatelessWidget {
  const ThemeView({super.key});

  @override
  Widget build(BuildContext context) {
    final appLocalizations = context.appLocalizations;
    return BaseScaffold(
      title: appLocalizations.theme,
      body: ListView(
        padding: EdgeInsets.only(
          top: context.appBarInset,
          bottom: 32 + context.bottomInset,
        ),
        children: [
          const ThemeLivePreview(),
          const SizedBox(height: infoSectionSpacing),
          const _ThemeModeItem(),
          const SizedBox(height: infoSectionSpacing),
          const _AppDisplayNameItem(),
          const SizedBox(height: infoSectionSpacing),
          if (system.isAndroid) ...const [
            _LauncherIconItem(),
            SizedBox(height: infoSectionSpacing),
          ],
          const _PureBlackItem(),
          const SizedBox(height: infoSectionSpacing),
          const ThemePrimaryColorItem(),
          const SizedBox(height: infoSectionSpacing),
          const _NavigationBarItem(),
          const SizedBox(height: infoSectionSpacing),
          const _TabAnimationItem(),
          const SizedBox(height: infoSectionSpacing),
          const _LiquidGlassItem(),
          const SizedBox(height: infoSectionSpacing),
          if (system.isMacOS || system.isWindows) ...const [
            _SidebarBlurItem(),
            SizedBox(height: infoSectionSpacing),
          ],
          const _FontFamilyItem(),
          const SizedBox(height: infoSectionSpacing),
          const ThemeTextScaleItem(),
        ],
      ),
    );
  }
}

String launcherIconLabel(AppLocalizations l10n, LauncherIcon icon) {
  return switch (icon) {
    LauncherIcon.classic => l10n.launcherIconClassic,
    LauncherIcon.frost => l10n.launcherIconFrost,
    LauncherIcon.midnight => l10n.launcherIconMidnight,
    LauncherIcon.indigo => l10n.launcherIconIndigo,
    LauncherIcon.tide => l10n.launcherIconTide,
    LauncherIcon.graphite => l10n.launcherIconGraphite,
    LauncherIcon.kittyCheese => l10n.launcherIconKittyCheese,
    LauncherIcon.kittyOrange => l10n.launcherIconKittyOrange,
    LauncherIcon.kittyBlack => l10n.launcherIconKittyBlack,
    LauncherIcon.kittyCalico => l10n.launcherIconKittyCalico,
    LauncherIcon.puppyCorgi => l10n.launcherIconPuppyCorgi,
    LauncherIcon.puppyDachshund => l10n.launcherIconPuppyDachshund,
    LauncherIcon.puppyBulldog => l10n.launcherIconPuppyBulldog,
    LauncherIcon.bunny => l10n.launcherIconBunny,
    LauncherIcon.hamster => l10n.launcherIconHamster,
    LauncherIcon.otter => l10n.launcherIconOtter,
  };
}

Widget launcherIconThumb(
  BuildContext context,
  LauncherIcon icon, {
  double size = 48,
}) {
  return ClipPath(
    clipper: ShapeBorderClipper(
      shape: AppShape.sm,
      textDirection: Directionality.of(context),
    ),
    child: Image.asset(
      icon.asset,
      width: size,
      height: size,
      filterQuality: FilterQuality.medium,
    ),
  );
}

class _LauncherIconItem extends ConsumerWidget {
  const _LauncherIconItem();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final appLocalizations = context.appLocalizations;
    final colorScheme = context.colorScheme;
    final selected = LauncherIcon.fromId(
      ref.watch(appSettingProvider.select((state) => state.launcherIcon)),
    );
    final preview = Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 12, 14),
      child: Row(
        spacing: 12,
        children: [
          launcherIconThumb(context, selected),
          Expanded(
            child: Text(
              launcherIconLabel(appLocalizations, selected),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTextStyle.subheadline
                  .of(context)
                  .copyWith(color: colorScheme.onSurfaceVariant),
            ),
          ),
          GlyphIcon(
            AppGlyphs.chevronForward,
            color: colorScheme.onSurfaceVariant,
          ),
        ],
      ),
    );
    final cardColor = context.raisedSurfaceLevel.colorOf(colorScheme);
    Widget card(VoidCallback onTap) => PressSurface(
      fill: cardColor,
      shape: AppShape.lg,
      childFills: true,
      clipsChild: true,
      onPressed: onTap,
      child: preview,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        InfoHeader(
          info: Info(
            label: appLocalizations.launcherIcon,
            glyph: AppGlyphs.iconTile,
          ),
        ),
        Padding(
          padding: context.listInsets.page(top: infoSectionContentGap),
          child: context.isMobileView
              ? OpenContainer<void>(
                  closedShape: AppShape.lg,
                  closedBuilder: (_, open) => card(open),
                  openBuilder: (_, _) => const LauncherIconView(),
                )
              : card(
                  () => showNestedSheet<void>(
                    context,
                    builder: (_) => const LauncherIconView(),
                  ),
                ),
        ),
      ],
    );
  }
}

class LauncherIconView extends ConsumerWidget {
  const LauncherIconView({super.key});

  static const _brand = [
    LauncherIcon.classic,
    LauncherIcon.frost,
    LauncherIcon.midnight,
    LauncherIcon.indigo,
    LauncherIcon.tide,
    LauncherIcon.graphite,
  ];

  static const _kitties = [
    LauncherIcon.kittyCheese,
    LauncherIcon.kittyOrange,
    LauncherIcon.kittyBlack,
    LauncherIcon.kittyCalico,
  ];

  static const _puppies = [
    LauncherIcon.puppyCorgi,
    LauncherIcon.puppyDachshund,
    LauncherIcon.puppyBulldog,
  ];

  static const _animals = [
    LauncherIcon.bunny,
    LauncherIcon.hamster,
    LauncherIcon.otter,
  ];

  List<PreviewChoice<LauncherIcon>> _choices(
    BuildContext context,
    AppLocalizations appLocalizations,
    List<LauncherIcon> icons,
  ) {
    return [
      for (final icon in icons)
        PreviewChoice(
          value: icon,
          label: launcherIconLabel(appLocalizations, icon),
          pictogram: launcherIconThumb(context, icon),
        ),
    ];
  }

  void _select(WidgetRef ref, LauncherIcon value) {
    ref
        .read(appSettingProvider.notifier)
        .update((state) => state.copyWith(launcherIcon: value.id));
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final appLocalizations = context.appLocalizations;
    final selected = LauncherIcon.fromId(
      ref.watch(appSettingProvider.select((state) => state.launcherIcon)),
    );
    return BaseScaffold(
      title: appLocalizations.launcherIcon,
      body: ListView(
        padding: EdgeInsets.only(
          top: context.appBarInset,
          bottom: 32 + context.bottomInset,
        ),
        children: [
          PreviewChoiceGroup(
            info: Info(
              label: appLocalizations.launcherIconSectionBrand,
              glyph: AppGlyphs.iconTile,
            ),
            value: selected,
            choices: _choices(context, appLocalizations, _brand),
            onChanged: (value) => _select(ref, value),
          ),
          const SizedBox(height: infoSectionSpacing),
          PreviewChoiceGroup(
            info: Info(
              label: appLocalizations.launcherIconSectionKitty,
              glyph: AppGlyphs.iconTile,
            ),
            value: selected,
            choices: _choices(context, appLocalizations, _kitties),
            onChanged: (value) => _select(ref, value),
          ),
          const SizedBox(height: infoSectionSpacing),
          PreviewChoiceGroup(
            info: Info(
              label: appLocalizations.launcherIconSectionPuppy,
              glyph: AppGlyphs.iconTile,
            ),
            value: selected,
            choices: _choices(context, appLocalizations, _puppies),
            onChanged: (value) => _select(ref, value),
          ),
          const SizedBox(height: infoSectionSpacing),
          PreviewChoiceGroup(
            info: Info(
              label: appLocalizations.launcherIconSectionAnimal,
              glyph: AppGlyphs.iconTile,
            ),
            value: selected,
            choices: _choices(context, appLocalizations, _animals),
            onChanged: (value) => _select(ref, value),
          ),
        ],
      ),
    );
  }
}

class _AppDisplayNameItem extends ConsumerWidget {
  const _AppDisplayNameItem();

  Future<void> _edit(BuildContext context, WidgetRef ref) async {
    final appLocalizations = context.appLocalizations;
    final current = ref.read(appSettingProvider).appDisplayName;
    final next = await dialogs.showCommonDialog<String>(
      child: InputDialog(
        title: appLocalizations.appDisplayName,
        value: current,
        labelText: appLocalizations.appDisplayName,
        hintText: appName,
        resetValue: '',
        selectAll: true,
        keyboardType: TextInputType.text,
        inputFormatters: TextInputLimits.limit(TextInputLimits.name),
      ),
    );
    if (next == null || !context.mounted) {
      return;
    }
    ref
        .read(appSettingProvider.notifier)
        .update((state) => state.copyWith(appDisplayName: next.trim()));
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final appLocalizations = context.appLocalizations;
    final custom = ref.watch(
      appSettingProvider.select((state) => state.appDisplayName),
    );
    final display = resolveAppDisplayName(custom);
    return ListItem(
      leading: const GlyphIcon(AppGlyphs.edit),
      title: Text(appLocalizations.appDisplayName),
      subtitle: Text(
        custom.trim().isEmpty
            ? appLocalizations.appDisplayNameDefaultTip
            : display,
      ),
      onTap: () => unawaited(_edit(context, ref)),
    );
  }
}

class _ThemeModeItem extends ConsumerWidget {
  const _ThemeModeItem();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final appLocalizations = context.appLocalizations;
    final themeMode = ref.watch(
      themeSettingProvider.select((state) => state.themeMode),
    );
    final floatingBar = ref.watch(themeFloatingBarProvider);
    final liquidGlass = ref.watch(themeLiquidGlassProvider);
    final light = MiniScreen(
      colorScheme: ref.watch(genColorSchemeProvider(Brightness.light)),
      floatingBar: floatingBar,
      liquidGlass: liquidGlass,
    );
    final dark = MiniScreen(
      colorScheme: ref.watch(genColorSchemeProvider(Brightness.dark)),
      floatingBar: floatingBar,
      liquidGlass: liquidGlass,
    );
    return PreviewChoiceGroup<ThemeMode>(
      info: Info(label: appLocalizations.themeMode, glyph: AppGlyphs.sun),
      value: themeMode,
      choices: [
        PreviewChoice(
          value: ThemeMode.system,
          label: appLocalizations.auto,
          pictogram: MiniScreenThumb(
            screen: MiniSplitScreen(light: light, dark: dark),
          ),
        ),
        PreviewChoice(
          value: ThemeMode.light,
          label: appLocalizations.light,
          pictogram: MiniScreenThumb(screen: light),
        ),
        PreviewChoice(
          value: ThemeMode.dark,
          label: appLocalizations.dark,
          pictogram: MiniScreenThumb(screen: dark),
        ),
      ],
      onChanged: (value) {
        ref
            .read(themeSettingProvider.notifier)
            .update((state) => state.copyWith(themeMode: value));
      },
    );
  }
}

class _PureBlackItem extends ConsumerWidget {
  const _PureBlackItem();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final appLocalizations = context.appLocalizations;
    final pureBlack = ref.watch(
      themeSettingProvider.select((state) => state.pureBlack),
    );
    final floatingBar = ref.watch(themeFloatingBarProvider);
    final liquidGlass = ref.watch(themeLiquidGlassProvider);
    Widget preview(bool pureBlack) => MiniScreenThumb(
      screen: MiniScreen(
        colorScheme: ref.watch(
          genColorSchemeProvider(Brightness.dark, pureBlack: pureBlack),
        ),
        floatingBar: floatingBar,
        liquidGlass: liquidGlass,
      ),
    );
    return PreviewChoiceGroup<bool>(
      info: Info(
        label: appLocalizations.pureBlackMode,
        glyph: AppGlyphs.pureBlack,
      ),
      value: pureBlack,
      choices: [
        PreviewChoice(
          value: false,
          label: appLocalizations.standard,
          pictogram: preview(false),
        ),
        PreviewChoice(
          value: true,
          label: appLocalizations.pureBlack,
          pictogram: preview(true),
        ),
      ],
      onChanged: (value) {
        ref
            .read(themeSettingProvider.notifier)
            .update((state) => state.copyWith(pureBlack: value));
      },
    );
  }
}

class _NavigationBarItem extends ConsumerWidget {
  const _NavigationBarItem();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final appLocalizations = context.appLocalizations;
    final floatingBar = ref.watch(themeFloatingBarProvider);
    final liquidGlass = ref.watch(themeLiquidGlassProvider);
    final colorScheme = context.colorScheme;
    return PreviewChoiceGroup<bool>(
      info: Info(
        label: appLocalizations.navigationBarStyle,
        glyph: AppGlyphs.layers,
      ),
      value: floatingBar,
      choices: [
        PreviewChoice(
          value: true,
          label: appLocalizations.floating,
          pictogram: MiniScreenThumb(
            screen: MiniScreen(
              colorScheme: colorScheme,
              floatingBar: true,
              liquidGlass: liquidGlass,
            ),
          ),
        ),
        PreviewChoice(
          value: false,
          label: appLocalizations.docked,
          pictogram: MiniScreenThumb(
            screen: MiniScreen(colorScheme: colorScheme, floatingBar: false),
          ),
        ),
      ],
      onChanged: (value) {
        ref
            .read(appSettingProvider.notifier)
            .update((state) => state.copyWith(floatingNavigationBar: value));
      },
    );
  }
}

class _TabAnimationItem extends ConsumerWidget {
  const _TabAnimationItem();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final appLocalizations = context.appLocalizations;
    final tabAnimation = ref.watch(
      appSettingProvider.select((state) => state.tabAnimation),
    );
    final floatingBar = ref.watch(themeFloatingBarProvider);
    final liquidGlass = ref.watch(themeLiquidGlassProvider);
    final colorScheme = context.colorScheme;
    Widget switching(TabAnimation tabAnimation) => MiniScreenThumb(
      screen: MiniScreen(
        colorScheme: colorScheme,
        floatingBar: floatingBar,
        liquidGlass: liquidGlass,
        selected: 1,
        previous: 0,
        progress: 0.55,
        tabAnimation: tabAnimation,
      ),
    );
    return PreviewChoiceGroup<TabAnimation>(
      info: Info(label: appLocalizations.tabAnimation, glyph: AppGlyphs.motion),
      value: tabAnimation,
      choices: [
        PreviewChoice(
          value: TabAnimation.slide,
          label: appLocalizations.slide,
          pictogram: switching(TabAnimation.slide),
        ),
        PreviewChoice(
          value: TabAnimation.fade,
          label: appLocalizations.fade,
          pictogram: switching(TabAnimation.fade),
        ),
      ],
      onChanged: (value) {
        ref
            .read(appSettingProvider.notifier)
            .update((state) => state.copyWith(tabAnimation: value));
      },
    );
  }
}

class _LiquidGlassItem extends ConsumerWidget {
  const _LiquidGlassItem();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final appLocalizations = context.appLocalizations;
    final mode = ref.watch(
      themeSettingProvider.select((state) => state.liquidGlass),
    );
    final colorScheme = context.colorScheme;
    // Floating either way, as a docked bar stays a fill, over the list page,
    // whose rows run on under the bar where glass shows them.
    Widget preview(bool liquidGlass) => MiniScreenThumb(
      screen: MiniScreen(
        colorScheme: colorScheme,
        floatingBar: true,
        liquidGlass: liquidGlass,
        selected: 1,
      ),
    );
    return PreviewChoiceGroup<LiquidGlassMode>(
      info: Info(
        label: appLocalizations.liquidGlass,
        glyph: AppGlyphs.liquidGlass,
      ),
      value: mode,
      choices: [
        PreviewChoice(
          value: LiquidGlassMode.none,
          label: appLocalizations.none,
          pictogram: preview(false),
        ),
        PreviewChoice(
          value: LiquidGlassMode.standard,
          label: appLocalizations.standard,
          pictogram: preview(true),
        ),
        PreviewChoice(
          value: LiquidGlassMode.ultra,
          label: appLocalizations.ultra,
          pictogram: preview(true),
        ),
      ],
      onChanged: (value) {
        ref
            .read(themeSettingProvider.notifier)
            .update((state) => state.copyWith(liquidGlass: value));
      },
    );
  }
}

class _SidebarBlurItem extends StatelessWidget {
  const _SidebarBlurItem();

  @override
  Widget build(BuildContext context) {
    final appLocalizations = context.appLocalizations;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        InfoHeader(
          info: Info(label: appLocalizations.sidebar, glyph: AppGlyphs.blur),
        ),
        Padding(
          padding: context.listInsets.page(top: infoSectionContentGap),
          child: generateGroup([
            ConfigToggleItem(
              title: (l) => l.backgroundBlur,
              selector: themeSettingProvider.select(
                (state) => state.sidebarBlur,
              ),
              onChanged: (ref, value) => ref
                  .read(themeSettingProvider.notifier)
                  .update((state) => state.copyWith(sidebarBlur: value)),
            ),
          ]),
        ),
      ],
    );
  }
}

class _FontFamilyItem extends ConsumerWidget {
  const _FontFamilyItem();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final appLocalizations = context.appLocalizations;
    final colorScheme = context.colorScheme;
    final fontFamily = ref.watch(
      themeSettingProvider.select((state) => state.fontFamily),
    );
    final preview = Padding(
      padding: ListItem.chevronPaddingOf(
        context,
      ).copyWith(top: listRowVerticalPadding, bottom: listRowVerticalPadding),
      child: Row(
        spacing: 12,
        children: [
          Text(
            'Aa',
            style: AppTextStyle.headline
                .of(context)
                .copyWith(fontFamily: fontFamily),
          ),
          Expanded(
            child: Text(
              fontFamily ?? appLocalizations.defaultText,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTextStyle.subheadline
                  .of(context)
                  .copyWith(
                    fontFamily: fontFamily,
                    color: colorScheme.onSurfaceVariant,
                  ),
            ),
          ),
          GlyphIcon(
            AppGlyphs.chevronForward,
            color: colorScheme.onSurfaceVariant,
          ),
        ],
      ),
    );
    final cardColor = context.raisedSurfaceLevel.colorOf(colorScheme);
    Widget card(VoidCallback onTap) => PressSurface(
      fill: cardColor,
      shape: AppShape.lg,
      childFills: true,
      clipsChild: true,
      onPressed: onTap,
      child: preview,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        InfoHeader(
          info: Info(label: appLocalizations.fontFamily, glyph: AppGlyphs.font),
        ),
        Padding(
          padding: context.listInsets.page(top: infoSectionContentGap),
          child: context.isMobileView
              ? OpenContainer<void>(
                  closedShape: AppShape.lg,
                  closedBuilder: (_, open) => card(open),
                  openBuilder: (_, _) => const FontFamilyView(),
                )
              : card(
                  () => showNestedSheet<void>(
                    context,
                    builder: (_) => const FontFamilyView(),
                  ),
                ),
        ),
      ],
    );
  }
}
