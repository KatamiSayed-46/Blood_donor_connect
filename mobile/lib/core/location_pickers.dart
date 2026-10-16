import 'package:flutter/material.dart';
import 'bd_locations.dart';
import 'i18n.dart';
import 'theme.dart';
import 'widgets.dart';

extension LocationLabels on BuildContext {
  String divisionLabel(String en) =>
      isBn ? divisions.firstWhere((d) => d.en == en, orElse: () => Division(en, en)).bn : en;

  /// Area names are stored in English (or as typed); show the Bangla name when we know it.
  String areaLabel(Object? district, Object? area) {
    final value = '${area ?? ''}';
    if (!isBn || value.isEmpty) return value;
    final d = findDistrict('$district');
    if (d == null) return value;
    for (final a in d.areas) {
      if (a.en.toLowerCase() == value.toLowerCase()) return a.bn;
    }
    return value;
  }
}

/// Full-height searchable district list grouped by division.
/// Returns the English district name, '' for "Any" (when [allowAny]), or null when dismissed.
Future<String?> pickDistrict(BuildContext context, {String? selected, bool allowAny = false}) =>
    showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _DistrictSheet(selected: selected, allowAny: allowAny),
    );

/// Searchable list of major areas in [district]; the typed text can be used as a custom area.
Future<String?> pickArea(BuildContext context, {required String district, String? selected}) =>
    showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _AreaSheet(district: district, selected: selected),
    );

class _SearchSheet extends StatelessWidget {
  final String title;
  final String hint;
  final ValueChanged<String> onQuery;
  final Widget child;

  const _SearchSheet({required this.title, required this.hint, required this.onQuery, required this.child});

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
    child: SizedBox(
      height: MediaQuery.of(context).size.height * .85,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
            child: Text(title, style: context.text.titleLarge),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: TextField(
              autofocus: false,
              onChanged: onQuery,
              textInputAction: TextInputAction.search,
              decoration: InputDecoration(hintText: hint, prefixIcon: const Icon(Icons.search_rounded)),
            ),
          ),
          Expanded(child: child),
        ],
      ),
    ),
  );
}

class _DistrictSheet extends StatefulWidget {
  final String? selected;
  final bool allowAny;
  const _DistrictSheet({this.selected, required this.allowAny});

  @override
  State<_DistrictSheet> createState() => _DistrictSheetState();
}

class _DistrictSheetState extends State<_DistrictSheet> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final rows = <Widget>[];
    if (widget.allowAny && _query.isEmpty) {
      rows.add(_tile(context, context.tr('common.any'), '', null));
    }
    for (final division in divisions) {
      final matches = districtsOf(division.en).where((d) => districtMatches(d, _query)).toList();
      if (matches.isEmpty) continue;
      rows.add(
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 4),
          child: Text(
            context.tr('location.division', {'name': context.divisionLabel(division.en)}),
            style: context.text.labelLarge?.copyWith(color: context.palette.muted, fontWeight: FontWeight.w700),
          ),
        ),
      );
      for (final d in matches) {
        rows.add(_tile(context, context.isBn ? d.bn : d.en, d.en, context.isBn ? d.en : d.bn));
      }
    }
    return _SearchSheet(
      title: context.tr('field.district'),
      hint: context.tr('location.searchDistrict'),
      onQuery: (q) => setState(() => _query = q),
      child: rows.isEmpty
          ? StateView(icon: Icons.search_off_rounded, title: context.tr('location.noMatch'))
          : ListView(padding: const EdgeInsets.only(bottom: 24), children: rows),
    );
  }

  Widget _tile(BuildContext context, String label, String value, String? secondary) => ListTile(
    contentPadding: const EdgeInsets.symmetric(horizontal: 20),
    title: Text(label),
    subtitle: secondary == null ? null : Text(secondary, style: TextStyle(color: context.palette.muted)),
    trailing: widget.selected == value ? Icon(Icons.check_rounded, color: context.colors.primary) : null,
    onTap: () => Navigator.pop(context, value),
  );
}

class _AreaSheet extends StatefulWidget {
  final String district;
  final String? selected;
  const _AreaSheet({required this.district, this.selected});

  @override
  State<_AreaSheet> createState() => _AreaSheetState();
}

class _AreaSheetState extends State<_AreaSheet> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final district = findDistrict(widget.district);
    final areas = (district?.areas ?? const <Area>[]).where((a) => areaMatches(a, _query)).toList()
      ..sort((a, b) => a.en.compareTo(b.en));
    final typed = _query.trim();
    final exact = areas.any((a) => a.en.toLowerCase() == typed.toLowerCase() || a.bn == typed);
    return _SearchSheet(
      title: context.tr('field.area'),
      hint: context.tr('location.searchArea', {'district': context.districtLabel(widget.district)}),
      onQuery: (q) => setState(() => _query = q),
      child: ListView(
        padding: const EdgeInsets.only(bottom: 24),
        children: [
          if (typed.isNotEmpty && !exact)
            ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 20),
              leading: Icon(Icons.add_location_alt_outlined, color: context.colors.primary),
              title: Text(context.tr('location.useTyped', {'area': typed})),
              onTap: () => Navigator.pop(context, typed),
            ),
          if (areas.isEmpty && typed.isEmpty)
            Padding(
              padding: const EdgeInsets.all(24),
              child: Text(context.tr('location.typeArea'), style: TextStyle(color: context.palette.muted)),
            ),
          for (final a in areas)
            ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 20),
              title: Text(context.isBn ? a.bn : a.en),
              subtitle: Text(context.isBn ? a.en : a.bn, style: TextStyle(color: context.palette.muted)),
              trailing: widget.selected?.toLowerCase() == a.en.toLowerCase()
                  ? Icon(Icons.check_rounded, color: context.colors.primary)
                  : null,
              onTap: () => Navigator.pop(context, a.en),
            ),
        ],
      ),
    );
  }
}

/// Form field that opens the district picker.
class DistrictField extends StatelessWidget {
  final String? value;
  final ValueChanged<String> onChanged;
  final String? errorText;

  const DistrictField({super.key, required this.value, required this.onChanged, this.errorText});

  @override
  Widget build(BuildContext context) => PickerField(
    label: context.tr('field.district'),
    value: value == null || value!.isEmpty ? context.tr('common.select') : context.districtLabel(value),
    icon: Icons.location_city_outlined,
    errorText: errorText,
    onTap: () async {
      final picked = await pickDistrict(context, selected: value);
      if (picked != null && picked.isNotEmpty) onChanged(picked);
    },
  );
}

/// Form field that opens the area picker for [district].
class AreaField extends StatelessWidget {
  final String district;
  final String? value;
  final ValueChanged<String> onChanged;

  const AreaField({super.key, required this.district, required this.value, required this.onChanged});

  @override
  Widget build(BuildContext context) => PickerField(
    label: context.tr('field.area'),
    value: value == null || value!.isEmpty ? context.tr('location.chooseArea') : context.areaLabel(district, value),
    icon: Icons.place_outlined,
    onTap: () async {
      final picked = await pickArea(context, district: district, selected: value);
      if (picked != null) onChanged(picked);
    },
  );
}
