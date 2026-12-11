import 'package:flutter/material.dart';

import '../db.dart';
import '../i18n.dart';
import '../utils.dart';
import 'common.dart';

/// Chèques et effets : à encaisser (clients) / à payer (fournisseurs)
class ChequesScreen extends StatefulWidget {
  final int initialTab;
  const ChequesScreen({super.key, this.initialTab = 0});
  @override
  State<ChequesScreen> createState() => _ChequesScreenState();
}

class _ChequesScreenState extends State<ChequesScreen> with SingleTickerProviderStateMixin {
  late final TabController tabs =
      TabController(length: 2, vsync: this, initialIndex: widget.initialTab);
  String? status = 'pending';
  List<Map<String, dynamic>> items = [];

  @override
  void initState() {
    super.initState();
    tabs.addListener(() {
      if (!tabs.indexIsChanging) _load();
    });
    _load();
  }

  @override
  void dispose() {
    tabs.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final r = await DB.cheques(direction: tabs.index == 0 ? 'in' : 'out', status: status);
    if (mounted) setState(() => items = r);
  }

  Future<void> _actions(Map<String, dynamic> y) async {
    final s = toS(y['status']);
    final incoming = y['direction'] == 'in';
    await showModalBottomSheet(
      context: context,
      showDragHandle: true,
      builder: (c) => SafeArea(
        child: Wrap(children: [
          ListTile(
            title: Text('${toS(y['partner_name'])} - ${money(toD(y['amount']))}',
                style: const TextStyle(fontWeight: FontWeight.bold)),
            subtitle: Text('N° ${toS(y['cheque_no'])}  ${toS(y['bank'])}'),
          ),
          if (s != 'cashed')
            ListTile(
              leading: const Icon(Icons.check_circle, color: Colors.green),
              title: Text(incoming ? tr('Marquer encaissé') : '${tr('Payé')} ✓'),
              onTap: () async {
                Navigator.pop(c);
                await DB.setPaymentStatus(toI(y['id'])!, 'cashed');
                _load();
              },
            ),
          if (s != 'bounced')
            ListTile(
              leading: const Icon(Icons.cancel, color: Colors.red),
              title: Text(tr('Marquer impayé')),
              subtitle: Text(tr('Solde')),
              onTap: () async {
                Navigator.pop(c);
                await DB.setPaymentStatus(toI(y['id'])!, 'bounced');
                _load();
              },
            ),
          if (s != 'pending')
            ListTile(
              leading: const Icon(Icons.schedule),
              title: Text(tr('Remettre en attente')),
              onTap: () async {
                Navigator.pop(c);
                await DB.setPaymentStatus(toI(y['id'])!, 'pending');
                _load();
              },
            ),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final total = items.fold<double>(0, (s, e) => s + toD(e['amount']));
    return Scaffold(
      appBar: AppBar(
        title: Text(tr('Chèques')),
        bottom: TabBar(controller: tabs, tabs: [
          Tab(text: '${tr('À encaisser')} (${tr('Clients')})'),
          Tab(text: '${tr('À payer')} (${tr('Fournisseurs')})'),
        ]),
      ),
      body: Column(children: [
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.fromLTRB(10, 8, 10, 0),
          child: Row(children: [
            for (final s in <String?>['pending', 'cashed', 'bounced', null])
              Padding(
                padding: const EdgeInsetsDirectional.only(end: 6),
                child: ChoiceChip(
                  label: Text(s == null
                      ? tr('Tous')
                      : s == 'pending'
                          ? tr('En attente')
                          : s == 'cashed'
                              ? tr('Encaissé')
                              : tr('Impayé')),
                  selected: status == s,
                  onSelected: (_) {
                    status = s;
                    _load();
                  },
                ),
              ),
          ]),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
          child: Row(children: [
            Text('${items.length}'),
            const Spacer(),
            Text('${tr('Total')}: ${money(total)}', style: const TextStyle(fontWeight: FontWeight.bold)),
          ]),
        ),
        Expanded(
          child: items.isEmpty
              ? const EmptyView()
              : ListView.separated(
                  itemCount: items.length,
                  separatorBuilder: (_, __) => const Divider(height: 1),
                  itemBuilder: (c, i) {
                    final y = items[i];
                    final st = toS(y['status']);
                    final days = daysUntil(toS(y['due_date']));
                    Color color = Colors.grey.shade700;
                    String when = '';
                    if (st == 'pending') {
                      if (days < 0) {
                        color = Colors.red;
                        when = '${tr('Retard')} ${-days} ${tr('jours')}';
                      } else if (days == 0) {
                        color = Colors.red;
                        when = tr('Aujourd\'hui');
                      } else if (days <= 7) {
                        color = Colors.orange.shade800;
                        when = '$days ${tr('jours')}';
                      } else {
                        color = Colors.blue.shade700;
                        when = '$days ${tr('jours')}';
                      }
                    } else if (st == 'cashed') {
                      color = Colors.green;
                      when = tr('Encaissé');
                    } else if (st == 'bounced') {
                      color = Colors.red.shade900;
                      when = tr('Impayé');
                    }
                    return ListTile(
                      leading: CircleAvatar(
                        backgroundColor: color.withAlpha(30),
                        child: Icon(y['method'] == 'effet' ? Icons.description : Icons.request_quote,
                            color: color),
                      ),
                      title: Text(toS(y['partner_name']).isEmpty ? '-' : toS(y['partner_name'])),
                      subtitle: Text([
                        '${methodLabel(toS(y['method']))} N° ${toS(y['cheque_no'])}',
                        if (toS(y['bank']).isNotEmpty) toS(y['bank']),
                        '${tr('Échéance')}: ${showDate(toS(y['due_date']))}',
                        if (toS(y['doc_number']).isNotEmpty) toS(y['doc_number']),
                      ].join('  •  ')),
                      trailing: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(money(toD(y['amount'])), style: const TextStyle(fontWeight: FontWeight.bold)),
                          Text(when, style: TextStyle(fontSize: 12, color: color, fontWeight: FontWeight.w600)),
                        ],
                      ),
                      onTap: () => _actions(y),
                    );
                  },
                ),
        ),
      ]),
    );
  }
}
