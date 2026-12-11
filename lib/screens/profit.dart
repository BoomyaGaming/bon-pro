import 'package:flutter/material.dart';

import '../db.dart';
import '../i18n.dart';
import '../utils.dart';
import 'common.dart';

/// Bénéfice = ventes (après remise) - coût d'achat des produits vendus
class ProfitScreen extends StatefulWidget {
  const ProfitScreen({super.key});
  @override
  State<ProfitScreen> createState() => _ProfitScreenState();
}

class _ProfitScreenState extends State<ProfitScreen> with SingleTickerProviderStateMixin {
  late final TabController tabs = TabController(length: 3, vsync: this);
  String from = isoDate(DateTime(DateTime.now().year, DateTime.now().month, 1));
  String to = today();
  Map<String, dynamic>? r;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    tabs.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final x = await DB.profit(from, to);
    if (mounted) setState(() => r = x);
  }

  void _preset(int days) {
    final n = DateTime.now();
    if (days == 0) {
      from = today();
    } else if (days == 30) {
      from = isoDate(DateTime(n.year, n.month, 1));
    } else {
      from = isoDate(n.subtract(Duration(days: days - 1)));
    }
    to = today();
    _load();
  }

  List<Map<String, dynamic>> _l(String k) => ((r?[k] as List?) ?? const []).cast<Map<String, dynamic>>();

  @override
  Widget build(BuildContext context) {
    final tot = (r?['total'] as Map?) ?? const {};
    final rev = toD(tot['revenue']);
    final cost = toD(tot['cost']);
    final prof = rev - cost;
    final margin = rev == 0 ? 0.0 : prof / rev * 100;
    return Scaffold(
      appBar: AppBar(
        title: Text(tr('Bénéfice')),
        bottom: TabBar(controller: tabs, tabs: [
          Tab(text: tr('Produits')),
          Tab(text: tr('Emplacements')),
          Tab(text: tr('Jours')),
        ]),
      ),
      body: r == null
          ? const Center(child: CircularProgressIndicator())
          : Column(children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(10, 10, 10, 0),
                child: Row(children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () async {
                        final d = await pickDate(context, from);
                        if (d != null) {
                          from = d;
                          _load();
                        }
                      },
                      child: Text('${tr('De')}: ${showDate(from)}'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () async {
                        final d = await pickDate(context, to);
                        if (d != null) {
                          to = d;
                          _load();
                        }
                      },
                      child: Text('${tr('Vers')}: ${showDate(to)}'),
                    ),
                  ),
                ]),
              ),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 10),
                child: Row(children: [
                  for (final e in {0: 'Aujourd\'hui', 7: '7 jours', 30: 'Ce mois'}.entries)
                    Padding(
                      padding: const EdgeInsetsDirectional.only(end: 6),
                      child: ActionChip(label: Text(tr(e.value)), onPressed: () => _preset(e.key)),
                    ),
                ]),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6),
                child: Row(children: [
                  Expanded(
                    child: StatCard(
                        title: tr('Ventes'), value: money(rev), icon: Icons.trending_up, color: Colors.blue.shade800),
                  ),
                  Expanded(
                    child: StatCard(
                        title: tr('Coût d\'achat'), value: money(cost), icon: Icons.shopping_cart, color: Colors.deepPurple),
                  ),
                ]),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6),
                child: StatCard(
                  title: '${tr('Bénéfice')}  (${tr('Marge')} ${margin.toStringAsFixed(1)}%)',
                  value: money(prof),
                  icon: Icons.savings,
                  color: prof >= 0 ? Colors.green.shade700 : Colors.red,
                ),
              ),
              Expanded(
                child: TabBarView(controller: tabs, children: [
                  _list(_l('byProduct'), (x) => toS(x['name']),
                      (x) => '${qtyFmt(toD(x['qty']))} ${toS(x['unit'])}  •  ${tr('Ventes')}: ${money(toD(x['revenue']))}'),
                  _list(_l('byLoc'), (x) => toS(x['name']).isEmpty ? '-' : toS(x['name']),
                      (x) => '${tr('Ventes')}: ${money(toD(x['revenue']))}'),
                  _list(_l('byDay'), (x) => showDate(toS(x['date'])),
                      (x) => '${tr('Ventes')}: ${money(toD(x['revenue']))}'),
                ]),
              ),
            ]),
    );
  }

  Widget _list(List<Map<String, dynamic>> items, String Function(Map<String, dynamic>) title,
      String Function(Map<String, dynamic>) sub) {
    if (items.isEmpty) return const EmptyView();
    return ListView.separated(
      itemCount: items.length,
      separatorBuilder: (_, __) => const Divider(height: 1),
      itemBuilder: (c, i) {
        final x = items[i];
        final p = toD(x['revenue']) - toD(x['cost']);
        return ListTile(
          dense: true,
          title: Text(title(x)),
          subtitle: Text(sub(x)),
          trailing: Text(money(p),
              style: TextStyle(fontWeight: FontWeight.bold, color: p >= 0 ? Colors.green.shade700 : Colors.red)),
        );
      },
    );
  }
}
