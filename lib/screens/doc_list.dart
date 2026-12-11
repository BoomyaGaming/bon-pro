import 'package:flutter/material.dart';

import '../db.dart';
import '../i18n.dart';
import '../utils.dart';
import 'common.dart';
import 'doc_view.dart';

class DocList extends StatefulWidget {
  const DocList({super.key});
  @override
  State<DocList> createState() => _DocListState();
}

class _DocListState extends State<DocList> with SingleTickerProviderStateMixin {
  late final TabController tabs = TabController(length: 2, vsync: this);
  String q = '';
  String from = isoDate(DateTime.now().subtract(const Duration(days: 30)));
  String to = today();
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
    final r = await DB.documents(
      kind: tabs.index == 0 ? 'sale' : 'purchase',
      from: from,
      to: to,
      search: q,
    );
    if (mounted) setState(() => items = r);
  }

  @override
  Widget build(BuildContext context) {
    final total = items.fold<double>(0, (s, e) => s + toD(e['total']));
    final paid = items.fold<double>(0, (s, e) => s + toD(e['paid']));
    return Scaffold(
      appBar: AppBar(
        title: Text(tr('Historique')),
        bottom: TabBar(controller: tabs, tabs: [Tab(text: tr('Ventes')), Tab(text: tr('Achats'))]),
      ),
      body: Column(children: [
        SearchBox(onChanged: (v) {
          q = v;
          _load();
        }),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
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
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
          child: Row(children: [
            Text('${items.length}', style: const TextStyle(fontWeight: FontWeight.bold)),
            const Spacer(),
            Text('${tr('Total')}: ${money(total)}   ${tr('Payé')}: ${money(paid)}',
                style: const TextStyle(fontSize: 12.5)),
          ]),
        ),
        Expanded(
          child: items.isEmpty
              ? const EmptyView()
              : ListView.separated(
                  itemCount: items.length,
                  separatorBuilder: (_, __) => const Divider(height: 1),
                  itemBuilder: (c, i) {
                    final d = items[i];
                    final rest = toD(d['total']) - toD(d['paid']);
                    final fact = d['type'] == 'facture';
                    return ListTile(
                      leading: CircleAvatar(
                        backgroundColor: fact ? Colors.indigo.shade100 : Colors.blue.shade50,
                        child: Icon(fact ? Icons.description : Icons.receipt_long, size: 20),
                      ),
                      title: Text(toS(d['number'])),
                      subtitle: Text(
                          '${showDate(toS(d['date']))}  •  ${toS(d['partner_name']).isEmpty ? '-' : toS(d['partner_name'])}'),
                      trailing: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(money(toD(d['total'])), style: const TextStyle(fontWeight: FontWeight.bold)),
                          if (rest > 0.009)
                            Text('${tr('Reste à payer')}: ${money(rest)}',
                                style: const TextStyle(fontSize: 11, color: Colors.red)),
                        ],
                      ),
                      onTap: () async {
                        await go(context, DocView(id: toI(d['id'])!));
                        _load();
                      },
                    );
                  },
                ),
        ),
      ]),
    );
  }
}
