import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/api.dart';
import '../../core/i18n.dart';
import '../../core/settings.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<AppSettings>();
    final bn = context.isBn;
    const themeIcons = {
      ThemeMode.system: Icons.brightness_auto_outlined,
      ThemeMode.light: Icons.light_mode_outlined,
      ThemeMode.dark: Icons.dark_mode_outlined,
    };
    return Scaffold(
      appBar: AppBar(title: Text(context.tr('settings.title'))),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
        children: [
          SectionTitle(context.tr('settings.language'), padding: const EdgeInsets.fromLTRB(4, 8, 4, 10)),
          SurfaceCard(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                _Option(
                  label: 'English',
                  icon: Icons.language_rounded,
                  selected: !bn,
                  onTap: () => settings.setLanguage('en'),
                ),
                const Divider(indent: 56),
                _Option(
                  label: 'বাংলা',
                  icon: Icons.translate_rounded,
                  selected: bn,
                  onTap: () => settings.setLanguage('bn'),
                ),
              ],
            ),
          ),
          SectionTitle(context.tr('settings.theme')),
          SurfaceCard(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                for (final mode in ThemeMode.values) ...[
                  if (mode != ThemeMode.values.first) const Divider(indent: 56),
                  _Option(
                    label: context.tr('theme.${mode.name}'),
                    icon: themeIcons[mode]!,
                    selected: settings.themeMode == mode,
                    onTap: () => settings.setThemeMode(mode),
                  ),
                ],
              ],
            ),
          ),
          SectionTitle(context.tr('settings.about')),
          SurfaceCard(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.info_outline_rounded),
                  title: Text(context.tr('settings.version')),
                  trailing: Text(context.digits('1.1.0'), style: TextStyle(color: context.palette.muted)),
                ),
                const Divider(indent: 56),
                ListTile(
                  leading: const Icon(Icons.dns_outlined),
                  title: Text(context.tr('settings.server')),
                  subtitle: const Text(apiBase),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Option extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  const _Option({required this.label, required this.icon, required this.selected, required this.onTap});

  @override
  Widget build(BuildContext context) => ListTile(
    leading: Icon(icon, color: selected ? context.colors.primary : null),
    title: Text(label, style: TextStyle(fontWeight: selected ? FontWeight.w700 : FontWeight.w500)),
    trailing: selected ? Icon(Icons.check_rounded, color: context.colors.primary) : null,
    onTap: onTap,
  );
}
