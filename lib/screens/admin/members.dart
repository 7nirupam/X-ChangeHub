import 'dart:async';
import 'package:flutter/material.dart';
import '../../services/growth.dart';

class MemberDirectory extends StatefulWidget {
  const MemberDirectory({
    super.key,
    required this.initialPremium,
    required this.request,
    required this.open,
    required this.format,
  });
  final bool initialPremium;
  final Future<Data> Function(String, [Data]) request;
  final ValueChanged<Data>? open;
  final String Function(dynamic) format;
  @override
  State<MemberDirectory> createState() => _Directory();
}

class _Directory extends State<MemberDirectory> {
  late bool premium = widget.initialPremium;
  final members = <String, Data>{};
  String query = '';
  int generation = 0, offset = 0;
  bool more = true, loading = false, failed = false;
  Timer? timer;
  @override
  void initState() {
    super.initState();
    reset();
  }

  @override
  void dispose() {
    timer?.cancel();
    super.dispose();
  }

  void reset([bool debounce = false]) {
    timer?.cancel();
    generation++;
    setState(() {
      members.clear();
      offset = 0;
      more = true;
      failed = false;
      loading = true;
    });
    if (debounce) {
      timer = Timer(const Duration(milliseconds: 300), fetch);
    } else {
      fetch();
    }
  }

  Future<void> fetch() async {
    final current = generation;
    setState(() {
      loading = true;
      failed = false;
    });
    try {
      // The existing dashboard returns 25 results and one lookahead record.
      // Bound scans when Premium members are sparse.
      for (int page = 0; page < 5; page++) {
        final result = await widget.request('dashboard', {
          'section': 'users',
          'offset': offset,
          'query': query,
        });
        if (!mounted || current != generation) return;
        final users = List<Data>.from(result['users']);
        final before = members.length;
        for (final u in users.take(25)) {
          if (!premium || u['premium'] == true) members[u['id']] = u;
        }
        offset += 25;
        more = users.length > 25;
        if (!more || members.length > before) break;
      }
    } catch (_) {
      if (mounted && current == generation) failed = true;
    } finally {
      if (mounted && current == generation) setState(() => loading = false);
    }
  }

  @override
  Widget build(BuildContext context) => Column(
    children: [
      Wrap(
        spacing: 8,
        children: [
          for (final p in [false, true])
            ChoiceChip(
              label: Text(p ? 'Active Premium' : 'All members'),
              selected: p == premium,
              onSelected: (_) {
                premium = p;
                reset();
              },
            ),
        ],
      ),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: TextField(
          maxLength: 120,
          decoration: const InputDecoration(
            counterText: '',
            prefixIcon: Icon(Icons.search),
            hintText: 'Search by name or email',
          ),
          onChanged: (v) {
            query = v.trim();
            reset(true);
          },
        ),
      ),
      Expanded(
        child: ListView(
          padding: const EdgeInsets.all(12),
          children: [
            for (final u in members.values)
              Card(
                child: ListTile(
                  leading: CircleAvatar(
                    backgroundColor: u['premium'] == true
                        ? const Color(0xffffdc87)
                        : const Color(0xffd9e4ff),
                    child: Icon(
                      u['premium'] == true
                          ? Icons.workspace_premium
                          : Icons.person_outline,
                      color: const Color(0xff252044),
                    ),
                  ),
                  title: Text(
                    (u['name'] ?? '').toString().trim().isEmpty
                        ? 'Member'
                        : u['name'],
                  ),
                  subtitle: Text(
                    '${u["email"]}\n${u["premium"] == true ? "Premium until ${widget.format(u["expires"])}" : "Free"}',
                  ),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: widget.open == null ? null : () => widget.open!(u),
                ),
              ),
            if (loading)
              const LinearProgressIndicator()
            else if (failed)
              TextButton(
                onPressed: fetch,
                child: const Text('Could not load members. Retry'),
              )
            else if (more)
              OutlinedButton(
                onPressed: fetch,
                child: Text(
                  members.isEmpty ? 'Search next members' : 'Load more',
                ),
              )
            else if (members.isEmpty)
              Center(
                child: Text(
                  query.isNotEmpty
                      ? 'No matches'
                      : premium
                      ? 'No active Premium members'
                      : 'No members yet',
                ),
              ),
          ],
        ),
      ),
    ],
  );
}
