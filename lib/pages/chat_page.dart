import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../main.dart';

class ConversationsPage extends StatefulWidget {
  const ConversationsPage({super.key});
  @override
  State<ConversationsPage> createState() => _ConversationsPageState();
}

class _ConversationsPageState extends State<ConversationsPage> {
  late Future<List<Map<String, dynamic>>> _items;
  @override
  void initState() { super.initState(); _items = _load(); }
  Future<List<Map<String, dynamic>>> _load() async {
    final rows = await supabase.from('conversations')
      .select('id,listing_id,buyer_id,seller_id,created_at,listings(title)')
      .order('created_at', ascending: false);
    return List<Map<String, dynamic>>.from(rows);
  }
  Future<void> _refresh() async { setState(() => _items = _load()); await _items; }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('المحادثات')),
    body: FutureBuilder<List<Map<String, dynamic>>>(future: _items, builder: (context, snapshot) {
      if (snapshot.connectionState == ConnectionState.waiting) return const Center(child: CircularProgressIndicator());
      if (snapshot.hasError) return const Center(child: Text('تعذر تحميل المحادثات. اسحب للتحديث.'));
      final rows = snapshot.data ?? [];
      if (rows.isEmpty) return const Center(child: Text('لا توجد محادثات بعد. افتح إعلاناً وراسل البائع.'));
      return RefreshIndicator(onRefresh: _refresh, child: ListView.separated(
        itemCount: rows.length, separatorBuilder: (_, __) => const Divider(height: 1),
        itemBuilder: (context, i) {
          final row = rows[i];
          final title = (row['listings']?['title'] ?? 'محادثة').toString();
          final other = row['buyer_id'] == supabase.auth.currentUser?.id ? 'البائع' : 'المشتري';
          return ListTile(
            leading: const CircleAvatar(child: Icon(Icons.chat_bubble_outline)),
            title: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
            subtitle: Text('مع $other'),
            trailing: const Icon(Icons.chevron_left),
            onTap: () async {
              await Navigator.push(context, MaterialPageRoute(builder: (_) =>
                ChatDetailPage(conversationId: row['id'].toString(), title: title)));
              if (mounted) _refresh();
            },
          );
        },
      ));
    }),
  );
}

class ChatDetailPage extends StatefulWidget {
  final String conversationId;
  final String title;
  const ChatDetailPage({super.key, required this.conversationId, required this.title});
  @override
  State<ChatDetailPage> createState() => _ChatDetailPageState();
}

class _ChatDetailPageState extends State<ChatDetailPage> {
  final _controller = TextEditingController();
  bool _sending = false;
  late final Stream<List<Map<String, dynamic>>> _messages;

  @override
  void initState() {
    super.initState();
    _messages = supabase.from('messages').stream(primaryKey: ['id'])
      .eq('conversation_id', widget.conversationId).order('created_at');
  }
  @override
  void dispose() { _controller.dispose(); super.dispose(); }

  Future<void> _send() async {
    final text = _controller.text.trim();
    final user = supabase.auth.currentUser;
    if (text.isEmpty || user == null || _sending) return;
    setState(() => _sending = true);
    _controller.clear();
    try {
      await supabase.from('messages').insert({
        'conversation_id': widget.conversationId,
        'sender_id': user.id,
        'message_text': text,
      });
    } on PostgrestException catch (e) {
      _controller.text = text;
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    } catch (_) {
      _controller.text = text;
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تعذر إرسال الرسالة.')));
    } finally { if (mounted) setState(() => _sending = false); }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(widget.title, maxLines: 1, overflow: TextOverflow.ellipsis)),
    body: Column(children: [
      Expanded(child: StreamBuilder<List<Map<String, dynamic>>>(
        stream: _messages,
        builder: (context, snapshot) {
          if (snapshot.hasError) return const Center(child: Text('تعذر تحميل الرسائل.'));
          if (!snapshot.hasData) return const Center(child: CircularProgressIndicator());
          final rows = snapshot.data!;
          if (rows.isEmpty) return const Center(child: Text('ابدأ المحادثة برسالة قصيرة.'));
          return ListView.builder(
            reverse: false, padding: const EdgeInsets.all(14), itemCount: rows.length,
            itemBuilder: (context, i) {
              final row = rows[i];
              final mine = row['sender_id'] == supabase.auth.currentUser?.id;
              return Align(
                alignment: mine ? Alignment.centerLeft : Alignment.centerRight,
                child: Container(
                  constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * .78),
                  margin: const EdgeInsets.symmetric(vertical: 4),
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  decoration: BoxDecoration(
                    color: mine ? const Color(0xFFDDF1E7) : Colors.white,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Text(row['message_text']?.toString() ?? ''),
                ),
              );
            },
          );
        },
      )),
      SafeArea(top: false, child: Padding(
        padding: const EdgeInsets.fromLTRB(10, 6, 10, 10),
        child: Row(children: [
          Expanded(child: TextField(
            controller: _controller, minLines: 1, maxLines: 4,
            textInputAction: TextInputAction.send, onSubmitted: (_) => _send(),
            decoration: const InputDecoration(hintText: 'اكتب رسالتك...', contentPadding: EdgeInsets.symmetric(horizontal: 14, vertical: 12)),
          )),
          const SizedBox(width: 8),
          IconButton.filled(onPressed: _sending ? null : _send, icon: const Icon(Icons.send)),
        ]),
      )),
    ]),
  );
}
