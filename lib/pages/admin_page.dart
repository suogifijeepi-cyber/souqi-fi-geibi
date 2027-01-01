import 'package:flutter/material.dart';
import '../main.dart';

class AdminPage extends StatefulWidget {
  const AdminPage({super.key});
  @override
  State<AdminPage> createState() => _AdminPageState();
}

class _AdminPageState extends State<AdminPage> {
  late Future<List<Map<String, dynamic>>> _payments;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _payments = _load();
  }

  Future<List<Map<String, dynamic>>> _load() async {
    final rows = await supabase.from('payment_submissions')
      .select('id,user_id,payment_type,related_id,amount_sdg,proof_url,status,created_at')
      .order('created_at', ascending: false).limit(200);
    return List<Map<String, dynamic>>.from(rows);
  }

  Future<void> _review(Map<String, dynamic> item, bool approve) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final relatedId = item['related_id']?.toString();
      if (approve && relatedId != null) {
        final table = item['payment_type'] == 'subscription' ? 'subscriptions' : 'featured_ads';
        final now = DateTime.now().toUtc();
        var duration = const Duration(days: 7);
        if (item['payment_type'] == 'subscription') {
          final request = await supabase.from('subscriptions').select('plan').eq('id', relatedId).maybeSingle();
          final plan = request?['plan']?.toString();
          duration = plan == 'weekly' ? const Duration(days: 7)
            : plan == 'yearly' ? const Duration(days: 365)
            : const Duration(days: 30);
        }
        final end = now.add(duration);
        await supabase.from(table).update({
          'status': 'active', 'starts_at': now.toIso8601String(),
          'ends_at': end.toIso8601String(),
        }).eq('id', relatedId);
        if (item['payment_type'] == 'featured') {
          final listing = await supabase.from('featured_ads').select('listing_id').eq('id', relatedId).maybeSingle();
          if (listing != null) {
            await supabase.from('listings').update({'is_featured': true, 'featured_until': end.toIso8601String()})
              .eq('id', listing['listing_id']);
          }
        }
      }
      await supabase.from('payment_submissions').update({
        'status': approve ? 'approved' : 'rejected',
      }).eq('id', item['id']);
      if (!mounted) return;
      setState(() => _payments = _load());
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(
        relatedId == null && approve ? 'تم اعتماد الإيصال، لكن الطلب غير مرتبط بخدمة.' :
        approve ? 'تم اعتماد الدفع وتفعيل الخدمة.' : 'تم رفض إثبات الدفع.')));
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('تعذر تحديث الطلب: $e')));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _openProof(String path) async {
    try {
      final url = await supabase.storage.from('payment-proofs')
        .createSignedUrl(path, 300);
      if (!mounted) return;
      await showDialog<void>(context: context, builder: (ctx) => AlertDialog(
        title: const Text('إثبات التحويل'),
        content: Image.network(url, errorBuilder: (_, __, ___) => const Text('تعذر عرض صورة الإيصال.')),
        actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('إغلاق'))],
      ));
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('تعذر فتح الإيصال: $e')));
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('إدارة المدفوعات')),
    body: FutureBuilder<List<Map<String, dynamic>>>(
      future: _payments,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) return const Center(child: CircularProgressIndicator());
        if (snapshot.hasError) return Center(child: Text('تعذر تحميل الطلبات: ${snapshot.error}'));
        final rows = snapshot.data ?? [];
        final pending = rows.where((x) => x['status'] == 'pending').toList();
        return RefreshIndicator(
          onRefresh: () async { setState(() => _payments = _load()); await _payments; },
          child: ListView(padding: const EdgeInsets.all(16), children: [
            Text('طلبات قيد المراجعة: ${pending.length}', style: const TextStyle(fontSize: 19, fontWeight: FontWeight.bold)),
            if (rows.isEmpty) const Padding(padding: EdgeInsets.all(28), child: Text('لا توجد طلبات دفع بعد.', textAlign: TextAlign.center)),
            ...rows.map((item) {
              final waiting = item['status'] == 'pending';
              return Card(child: Padding(padding: const EdgeInsets.all(12), child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Text(item['payment_type'] == 'featured' ? 'تمييز إعلان' : 'اشتراك',
                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                  Text('المبلغ: ${item['amount_sdg']} جنيه سوداني'),
                  Text('الحالة: ${item['status'] == 'pending' ? 'قيد المراجعة' : item['status'] == 'approved' ? 'مقبول' : 'مرفوض'}'),
                  Text('المستخدم: ${item['user_id']}'),
                  if (item['proof_url'] != null)
                    TextButton.icon(onPressed: () => _openProof(item['proof_url'].toString()),
                      icon: const Icon(Icons.receipt_long), label: const Text('عرض إيصال بنكك')),
                  if (waiting) Row(children: [
                    Expanded(child: OutlinedButton(onPressed: _busy ? null : () => _review(item, false), child: const Text('رفض'))),
                    const SizedBox(width: 10),
                    Expanded(child: FilledButton(onPressed: _busy ? null : () => _review(item, true), child: const Text('اعتماد وتفعيل'))),
                  ]),
                ],
              )));
            }),
          ]),
        );
      },
    ),
  );
}
