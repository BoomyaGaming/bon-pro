import 'package:flutter/material.dart';

import '../db.dart';
import '../i18n.dart';
import '../utils.dart';
import 'cheques.dart';
import 'common.dart';
import 'doc_form.dart';
import 'doc_list.dart';
import 'partners.dart';
import 'products.dart';
import 'profit.dart';
import 'reports.dart';
import 'settings.dart';
import 'stock.dart';
import 'stock_state.dart';
import 'invoices.dart';
import 'transfers.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  Map<String, double> s = {};

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final r = await DB.dashboard();
    if (mounted) setState(() => s = r);
  }

  Future<void> _open(Widget page) async {
    await go(context, page);
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final actions = <_Action>[
      _Action(tr('Nouvelle vente'), Icons.point_of_sale, Colors.blue.shade700,
          () => _open(const DocForm(kind: 'sale'))),
      _Action(tr('Caisse (scan)'), Icons.qr_code_scanner, Colors.green.shade800,
          () => _open(const DocForm(kind: 'sale', autoScan: true))),
      _Action(tr('Nouvel achat'), Icons.shopping_cart, Colors.deepPurple,
          () => _open(const DocForm(kind: 'purchase'))),
      _Action(tr('Clients'), Icons.people, Colors.teal, () => _open(const PartnerList(type: 'client'))),
      _Action(tr('Fournisseurs'), Icons.local_shipping, Colors.brown,
          () => _open(const PartnerList(type: 'supplier'))),
      _Action(tr('Produits'), Icons.inventory_2, Colors.orange.shade800, () => _open(const ProductList())),
      _Action(tr('Stock'), Icons.warehouse, Colors.indigo, () => _open(const StockScreen())),
      _Action(tr('Chèques'), Icons.request_quote, Colors.red.shade700, () => _open(const ChequesScreen())),
      _Action(tr('Historique'), Icons.history, Colors.blueGrey, () => _open(const DocList())),
      _Action(tr('Rapport du jour'), Icons.bar_chart, Colors.green.shade700, () => _open(const DayReport())),
      _Action(tr('Bénéfice'), Icons.savings, Colors.green.shade900, () => _open(const ProfitScreen())),
      _Action(tr('État de stock'), Icons.fact_check, Colors.cyan.shade800, () => _open(const StockStateScreen())),
      _Action(tr('Rapport camion'), Icons.local_shipping_outlined, Colors.orange.shade900, () => _open(const TruckReport())),
      _Action(tr('Bons de chargement'), Icons.swap_horiz, Colors.indigo.shade400, () => _open(const TransferList())),
      _Action(tr('Factures groupées'), Icons.folder_open, Colors.purple, () => _open(const InvoiceList())),
    ];

    return Scaffold(
      appBar: AppBar(
        title: Text(DB.get('company_name', 'Bon Pro')),
        actions: [
          IconButton(
            icon: const Icon(Icons.settings),
            tooltip: tr('Paramètres'),
            onPressed: () => _open(const SettingsScreen()),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        icon: const Icon(Icons.add),
        label: Text(tr('Nouvelle vente')),
        onPressed: () => _open(const DocForm(kind: 'sale')),
      ),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(10, 10, 10, 90),
          children: [
            GridView.count(
              crossAxisCount: 2,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              childAspectRatio: 1.9,
              children: [
                StatCard(
                  title: '${tr('Ventes du jour')} (${qtyFmt(s['count_today'] ?? 0)})',
                  value: money(s['sales_today'] ?? 0),
                  icon: Icons.trending_up,
                  color: Colors.blue.shade800,
                  onTap: () => _open(const DayReport()),
                ),
                StatCard(
                  title: tr('Encaissé aujourd\'hui'),
                  value: money(s['cash_today'] ?? 0),
                  icon: Icons.payments,
                  color: Colors.green.shade700,
                  onTap: () => _open(const DayReport()),
                ),
                StatCard(
                  title: tr('Crédit clients'),
                  value: money(s['client_credit'] ?? 0),
                  icon: Icons.account_balance_wallet,
                  color: Colors.red.shade700,
                  onTap: () => _open(const PartnerList(type: 'client')),
                ),
                StatCard(
                  title: tr('Dettes fournisseurs'),
                  value: money(s['supplier_debt'] ?? 0),
                  icon: Icons.money_off,
                  color: Colors.deepPurple,
                  onTap: () => _open(const PartnerList(type: 'supplier')),
                ),
                StatCard(
                  title: tr('Chèques à encaisser (7 j)'),
                  value: money(s['cheq_in_7'] ?? 0),
                  icon: Icons.call_received,
                  color: Colors.teal.shade700,
                  onTap: () => _open(const ChequesScreen()),
                ),
                StatCard(
                  title: tr('Chèques à payer (7 j)'),
                  value: money(s['cheq_out_7'] ?? 0),
                  icon: Icons.call_made,
                  color: Colors.orange.shade900,
                  onTap: () => _open(const ChequesScreen(initialTab: 1)),
                ),
              ],
            ),
            if ((s['low_stock'] ?? 0) > 0)
              Card(
                color: Colors.red.shade50,
                child: ListTile(
                  leading: const Icon(Icons.warning_amber, color: Colors.red),
                  title: Text('${tr('Stock bas')}: ${qtyFmt(s['low_stock'] ?? 0)} ${tr('Produits')}',
                      style: const TextStyle(fontWeight: FontWeight.bold)),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => _open(const StockStateScreen()),
                ),
              ),
            const SizedBox(height: 8),
            GridView.count(
              crossAxisCount: 3,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              mainAxisSpacing: 6,
              crossAxisSpacing: 6,
              childAspectRatio: 1.05,
              children: [for (final a in actions) _ActionTile(a)],
            ),
          ],
        ),
      ),
    );
  }
}

class _Action {
  final String label;
  final IconData icon;
  final Color color;
  final VoidCallback onTap;
  _Action(this.label, this.icon, this.color, this.onTap);
}

class _ActionTile extends StatelessWidget {
  final _Action a;
  const _ActionTile(this.a);
  @override
  Widget build(BuildContext context) => Card(
        color: a.color.withAlpha(25),
        child: InkWell(
          onTap: a.onTap,
          borderRadius: BorderRadius.circular(12),
          child: Padding(
            padding: const EdgeInsets.all(6),
            child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
              Icon(a.icon, color: a.color, size: 32),
              const SizedBox(height: 6),
              Text(a.label,
                  textAlign: TextAlign.center,
                  maxLines: 2,
                  style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
            ]),
          ),
        ),
      );
}
