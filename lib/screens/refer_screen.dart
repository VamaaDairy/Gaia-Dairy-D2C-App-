import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../api.dart';
import '../models.dart';
import '../store/core.dart';
import '../theme.dart';

/// Refer & Earn: the customer's code to share, what each side gets, the friends who joined and what was earned.
class ReferScreen extends ConsumerStatefulWidget {
  const ReferScreen({super.key});

  @override
  ConsumerState<ReferScreen> createState() => _ReferScreenState();
}

class _ReferScreenState extends ConsumerState<ReferScreen> {
  Referral? _r;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final t = ref.read(vaultProvider).read(TokenVault.customer);
    if (t == null) return setState(() => _error = 'Please sign in again.');
    try {
      final r = await ref.read(apiProvider).referral(t);
      if (mounted) {
        setState(() {
          _r = r;
          _error = null;
        });
      }
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) setState(() => _error = 'Could not load Refer & Earn.');
    }
  }

  String _message(Referral r) {
    final o = r.offer;
    return 'Get fresh Gaia milk and dairy delivered at home. Use my code ${r.code} when you create your account'
        '${o != null && o.friendAmount > 0 ? ' and get ${rupees(o.friendAmount)} in your Gaia wallet' : ''}.';
  }

  Future<void> _share(Referral r) async {
    final ok = await launchUrl(Uri.parse('https://wa.me/?text=${Uri.encodeComponent(_message(r))}'), mode: LaunchMode.externalApplication);
    if (!ok && mounted) await _copy(r);
  }

  Future<void> _copy(Referral r) async {
    await Clipboard.setData(ClipboardData(text: r.code));
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Code copied')));
  }

  String _date(DateTime d) {
    const m = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
    return '${d.day} ${m[d.month - 1]} ${d.year}';
  }

  @override
  Widget build(BuildContext context) {
    final r = _r;
    return Scaffold(
      appBar: AppBar(title: const Text('Refer & Earn', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800))),
      body: RefreshIndicator(
        color: Brand.accent,
        onRefresh: _load,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          children: [
            if (_error != null) Padding(padding: const EdgeInsets.all(20), child: Text(_error!, style: const TextStyle(color: Brand.danger))),
            if (r == null && _error == null) const Padding(padding: EdgeInsets.all(40), child: Center(child: CircularProgressIndicator())),
            if (r != null) ...[
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 24, 20, 20),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(
                    r.offer == null
                        ? 'Refer & Earn is paused right now.'
                        : 'Your friend gets ${rupees(r.offer!.friendAmount)} and you get ${rupees(r.offer!.referrerAmount)} in your Gaia wallets, '
                            'once their first order is delivered.',
                    style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700, height: 1.4),
                  ),
                  const SizedBox(height: 18),
                  const Text('Your code', style: TextStyle(color: Brand.muted, fontWeight: FontWeight.w600)),
                  const SizedBox(height: 4),
                  Row(children: [
                    Expanded(child: SelectableText(r.code, style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w900, letterSpacing: 1.5))),
                    IconButton(onPressed: () => _copy(r), icon: const Icon(Icons.copy_rounded), tooltip: 'Copy'),
                  ]),
                  const SizedBox(height: 12),
                  if (r.offer != null)
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton.icon(onPressed: () => _share(r), icon: const Icon(Icons.share_rounded), label: const Text('Share with friends')),
                    ),
                ]),
              ),
              Container(height: 8, color: Brand.surface),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 20, 20, 6),
                child: Row(children: [
                  const Expanded(child: Text('Friends who joined', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800))),
                  if (r.earned > 0) Text('Earned ${rupees(r.earned)}', style: const TextStyle(fontWeight: FontWeight.w800, color: Brand.veg)),
                ]),
              ),
              if (r.friends.isEmpty) const Padding(padding: EdgeInsets.fromLTRB(20, 8, 20, 24), child: Text('Nobody yet.', style: TextStyle(color: Brand.muted))),
              for (final f in r.friends) ...[
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
                  child: Row(children: [
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(f.name, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14.5)),
                        Text('Joined ${_date(f.joinedAt)}', style: const TextStyle(color: Brand.muted, fontSize: 12.5)),
                      ]),
                    ),
                    Text(f.rewarded ? '+${rupees(f.amount)}' : 'Waiting for first delivery',
                        style: TextStyle(fontWeight: FontWeight.w700, fontSize: f.rewarded ? 15 : 12.5, color: f.rewarded ? Brand.veg : Brand.muted)),
                  ]),
                ),
                const Divider(height: 1, indent: 20),
              ],
              const SizedBox(height: 24),
            ],
          ],
        ),
      ),
    );
  }
}
