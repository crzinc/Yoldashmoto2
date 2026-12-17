import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/models.dart';
import '../core/store.dart';
import '../core/theme.dart';
import '../core/widgets.dart';

/// What a make/model picker returns: a catalog entry, or [other] when the
/// rider's bike is not in the list (then they type it).
class MotoPick {
  final String? value;
  final bool other;
  const MotoPick(this.value) : other = false;
  const MotoPick.other()
      : value = null,
        other = true;
}

/// Make picker: search, popular makes first, then A–Z, then "Other".
/// [only] limits the list to these names (the market filter shows makes
/// that have listings); [counts] adds a number next to each.
Future<MotoPick?> pickMotoBrand(BuildContext context,
        {Set<String>? only, Map<String, int>? counts, bool allowOther = true}) =>
    showYmSheet<MotoPick>(context, _BrandSheet(only: only, counts: counts, allowOther: allowOther));

/// Model picker for one make, with "Other model" at the end.
/// The market filter passes [counts] and no "Other model".
Future<MotoPick?> pickMotoModel(BuildContext context, MotoBrand brand,
        {Map<String, int>? counts, bool allowOther = true}) =>
    showYmSheet<MotoPick>(context, _ListSheet(
      titleKey: 'pickModel',
      items: brand.models,
      counts: counts,
      otherKey: allowOther ? 'otherModel' : null,
    ));

class _BrandSheet extends ConsumerWidget {
  final Set<String>? only;
  final Map<String, int>? counts;
  final bool allowOther;
  const _BrandSheet({this.only, this.counts, required this.allowOther});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = ref.watch(l10nProvider);
    final async = ref.watch(motoCatalogProvider);
    if (async.isLoading && !async.hasValue) {
      return const Padding(padding: EdgeInsets.all(40), child: Center(child: YmSpinner()));
    }
    if (async.hasError && !async.hasValue) {
      return Padding(
        padding: const EdgeInsets.all(24),
        child: YmEmpty(l.t('errLoad'),
            icon: Icons.cloud_off_rounded, actionLabel: l.t('retry'), onAction: () => ref.invalidate(motoCatalogProvider)),
      );
    }
    var brands = async.valueOrNull ?? const <MotoBrand>[];
    if (only != null) {
      final known = brands.map((b) => b.name).toSet();
      brands = [
        ...brands.where((b) => only!.contains(b.name)),
        // Makes typed by hand ("Other") still appear in the filter.
        for (final n in only!.where((n) => !known.contains(n)).toList()..sort()) MotoBrand(id: n, name: n),
      ];
    }
    if (only == null && counts != null) {
      // Full catalog, plus makes typed by hand that have listings.
      final known = brands.map((b) => b.name).toSet();
      brands = [...brands, for (final n in counts!.keys.where((n) => !known.contains(n))) MotoBrand(id: n, name: n)];
    }
    final popular = only == null ? brands.where((b) => b.popular).map((b) => b.name).toList() : const <String>[];
    final all = brands.map((b) => b.name).toList()..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
    return _ListSheet(
      titleKey: 'pickBrand',
      items: all,
      popular: popular,
      counts: counts,
      otherKey: allowOther ? 'otherBrand' : null,
    );
  }
}

class _ListSheet extends ConsumerStatefulWidget {
  final String titleKey;
  final List<String> items;
  final List<String> popular;
  final Map<String, int>? counts;
  final String? otherKey;
  const _ListSheet({required this.titleKey, required this.items, this.popular = const [], this.counts, this.otherKey});
  @override
  ConsumerState<_ListSheet> createState() => _ListSheetState();
}

class _ListSheetState extends ConsumerState<_ListSheet> {
  String q = '';

  @override
  Widget build(BuildContext context) {
    final l = ref.watch(l10nProvider);
    final p = context.ym;
    final query = q.toLowerCase();
    // Ignore spaces and dashes so "mt07" finds "MT-07".
    String norm(String s) => s.toLowerCase().replaceAll(RegExp(r'[\s\-]'), '');
    final hits = query.isEmpty
        ? widget.items
        : widget.items.where((e) => e.toLowerCase().contains(query) || norm(e).contains(norm(query))).toList();
    Widget row(String name) => YmRow(
          title: name,
          value: widget.counts?[name]?.toString(),
          chevron: false,
          onTap: () => Navigator.of(context).pop(MotoPick(name)),
        );
    return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(18, 4, 18, 10),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(l.t(widget.titleKey), style: context.text.headlineSmall),
          const SizedBox(height: 12),
          TextField(
            autofocus: widget.items.length > 12,
            onChanged: (v) => setState(() => q = v.trim()),
            style: const TextStyle(fontSize: 15),
            decoration: InputDecoration(hintText: l.t('searchList'), prefixIcon: const Icon(Icons.search_rounded)),
          ),
        ]),
      ),
      Flexible(
        child: ListView(
          shrinkWrap: true,
          padding: EdgeInsets.only(bottom: 16 + MediaQuery.of(context).padding.bottom),
          children: [
            if (query.isEmpty && widget.popular.isNotEmpty) ...[
              _Head(l.t('popularBrands')),
              for (final n in widget.popular) row(n),
              _Head(l.t('allBrands')),
            ],
            for (final n in hits) row(n),
            if (hits.isEmpty)
              Padding(
                padding: const EdgeInsets.all(18),
                child: Text(l.t('nothingFound'), style: TextStyle(color: p.muted)),
              ),
            if (widget.otherKey != null)
              YmRow(
                icon: Icons.edit_outlined,
                title: l.t(widget.otherKey!),
                onTap: () => Navigator.of(context).pop(const MotoPick.other()),
              ),
          ],
        ),
      ),
    ]);
  }
}

class _Head extends StatelessWidget {
  final String text;
  const _Head(this.text);
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(18, 12, 18, 4),
        child: YmLbl(text),
      );
}

/// Tappable form field that shows the picked value (or a placeholder).
class MotoPickField extends StatelessWidget {
  final String label;
  final String? value;
  final String placeholder;
  final VoidCallback? onTap;
  const MotoPickField({super.key, required this.label, required this.value, required this.placeholder, this.onTap});

  @override
  Widget build(BuildContext context) {
    final p = context.ym;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      YmLbl(label),
      const SizedBox(height: 6),
      InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: InputDecorator(
          isEmpty: value == null,
          decoration: InputDecoration(
            hintText: placeholder,
            enabled: onTap != null,
            suffixIcon: const Icon(Icons.expand_more_rounded),
          ),
          child: value == null ? null : Text(value!, style: TextStyle(fontSize: 15, color: p.ink)),
        ),
      ),
    ]);
  }
}
