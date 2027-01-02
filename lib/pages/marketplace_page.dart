import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:image_picker/image_picker.dart';
import 'dart:io';
import '../main.dart';
import 'chat_page.dart';
import 'admin_page.dart';

class MarketplacePage extends StatefulWidget {
  const MarketplacePage({super.key});
  @override
  State<MarketplacePage> createState() => _MarketplacePageState();
}

class _MarketplacePageState extends State<MarketplacePage> {
  int _tab = 0;
  String _search = '';
  String? _filterCityId;
  String? _filterCategoryId;
  String _conditionFilter = 'all';
  final TextEditingController _minPrice = TextEditingController();
  final TextEditingController _maxPrice = TextEditingController();
  List<Map<String, dynamic>> _cities = [], _categories = [];
  final Set<String> _favoriteIds = {};
  late Future<List<Map<String, dynamic>>> _listings;
  late Future<List<Map<String, dynamic>>> _favoriteListings;
  @override
  void initState() { super.initState(); _listings = _loadListings(); _favoriteListings = _loadFavoriteListings(); _loadFavorites(); _loadFilterOptions(); }
  @override
  void dispose() { _minPrice.dispose(); _maxPrice.dispose(); super.dispose(); }

  Future<void> _loadFilterOptions() async {
    try {
      final result = await Future.wait([
        supabase.from('cities').select('id,name_ar').order('name_ar'),
        supabase.from('categories').select('id,name_ar').order('name_ar'),
      ]);
      if (mounted) setState(() {
        _cities = List<Map<String,dynamic>>.from(result[0]);
        _categories = List<Map<String,dynamic>>.from(result[1]);
      });
    } catch (_) {}
  }

  Future<List<Map<String, dynamic>>> _loadListings() async {
    final rows = await supabase.from('listings')
      .select('id,seller_id,title,description,price,condition,city_id,category_id,created_at,listing_images(image_url,sort_order)')
      .eq('status', 'active').order('created_at', ascending: false).limit(100);
    return List<Map<String, dynamic>>.from(rows);
  }

  Future<void> _refresh() async { setState(() { _listings = _loadListings(); _favoriteListings = _loadFavoriteListings(); }); await _listings; await _loadFavorites(); }

  Future<List<Map<String, dynamic>>> _loadFavoriteListings() async {
    final rows = await supabase.from('favorites').select('listing_id,listings(id,seller_id,title,description,price,condition,created_at,listing_images(image_url,sort_order))').eq('user_id', supabase.auth.currentUser!.id);
    return rows.map((r) => r['listings']).whereType<Map<String, dynamic>>().toList();
  }

  Future<void> _loadFavorites() async {
    try {
      final rows = await supabase.from('favorites').select('listing_id').eq('user_id', supabase.auth.currentUser!.id);
      if (mounted) setState(() {
        _favoriteIds..clear()..addAll(rows.map((r) => r['listing_id'].toString()));
      });
    } catch (_) {}
  }

  Future<void> _toggleFavorite(String listingId) async {
    final user = supabase.auth.currentUser;
    if (user == null) return;
    final wasFavorite = _favoriteIds.contains(listingId);
    setState(() {
      if (wasFavorite) { _favoriteIds.remove(listingId); } else { _favoriteIds.add(listingId); }
    });
    try {
      if (wasFavorite) {
        await supabase.from('favorites').delete().eq('user_id', user.id).eq('listing_id', listingId);
      } else {
        await supabase.from('favorites').insert({'user_id': user.id, 'listing_id': listingId});
      }
      if (mounted) setState(() => _favoriteListings = _loadFavoriteListings());
    } catch (_) {
      if (mounted) setState(() {
        if (wasFavorite) { _favoriteIds.add(listingId); } else { _favoriteIds.remove(listingId); }
      });
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تعذر تحديث المفضلة.')));
    }
  }

  Widget _favorites() => FutureBuilder<List<Map<String, dynamic>>>(
    future: _favoriteListings,
    builder: (context, snapshot) {
      if (snapshot.connectionState == ConnectionState.waiting) return const Center(child: CircularProgressIndicator());
      if (snapshot.hasError) return const Center(child: Text('تعذر تحميل المفضلة.'));
      final items = snapshot.data ?? [];
      if (items.isEmpty) return const Center(child: Text('لم تضف أي إعلان إلى المفضلة بعد.'));
      return GridView.builder(padding: const EdgeInsets.all(12), itemCount: items.length,
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 2, childAspectRatio: .76, crossAxisSpacing: 12, mainAxisSpacing: 12),
        itemBuilder: (context, i) => _listingCard(items[i]));
    },
  );

  Future<void> _openListing(Map<String, dynamic> item) async {
    final sellerId = item['seller_id']?.toString();
    final own = sellerId == supabase.auth.currentUser?.id;
    await showModalBottomSheet<void>(
      context: context, isScrollControlled: true, backgroundColor: Colors.transparent,
      builder: (sheetContext) => Container(
        padding: EdgeInsets.fromLTRB(20, 22, 20, MediaQuery.of(sheetContext).viewInsets.bottom + 24),
        decoration: const BoxDecoration(color: Colors.white, borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
        child: SafeArea(child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(item['title']?.toString() ?? 'تفاصيل الإعلان', style: const TextStyle(fontSize: 21, fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          Text('${item['price']} جنيه سوداني', style: const TextStyle(fontSize: 18, color: Color(0xFF126B50), fontWeight: FontWeight.bold)),
          const SizedBox(height: 12),
          Text(item['description']?.toString().isNotEmpty == true ? item['description'].toString() : 'لا يوجد وصف لهذا الإعلان.'),
          const SizedBox(height: 18),
          if (!own) FilledButton.icon(
            onPressed: sellerId == null ? null : () async {
              Navigator.pop(sheetContext);
              await _contactSeller(item, sellerId);
            },
            icon: const Icon(Icons.chat_bubble_outline), label: const Text('مراسلة البائع'),
          ) else const Text('هذا إعلانك'),
          if (!own) TextButton.icon(
            onPressed: () {
              Navigator.pop(sheetContext);
              _reportListing(item);
            },
            icon: const Icon(Icons.flag_outlined), label: const Text('الإبلاغ عن الإعلان'),
          ),
        ])),
      ),
    );
  }

  Future<void> _contactSeller(Map<String, dynamic> item, String sellerId) async {
    final user = supabase.auth.currentUser;
    if (user == null || sellerId == user.id) return;
    try {
      var conversation = await supabase.from('conversations')
        .select('id').eq('listing_id', item['id']).eq('buyer_id', user.id).eq('seller_id', sellerId).maybeSingle();
      if (conversation == null) {
        conversation = await supabase.from('conversations').insert({
          'listing_id': item['id'], 'buyer_id': user.id, 'seller_id': sellerId,
        }).select('id').single();
      }
      if (!mounted) return;
      await Navigator.push(context, MaterialPageRoute(builder: (_) =>
        ChatDetailPage(conversationId: conversation!['id'].toString(), title: item['title']?.toString() ?? 'محادثة')));
    } on PostgrestException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    } catch (_) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تعذر فتح المحادثة. حاول مرة أخرى.')));
    }
  }

  Future<void> _reportListing(Map<String, dynamic> item) async {
    const reasons = ['إعلان مضلل أو معلومات غير صحيحة', 'سلعة ممنوعة أو مخالفة', 'سعر أو محتوى احتيالي', 'إعلان مكرر', 'سبب آخر'];
    final reason = await showModalBottomSheet<String>(
      context: context,
      builder: (ctx) => SafeArea(child: Column(mainAxisSize: MainAxisSize.min, children: [
        const Padding(padding: EdgeInsets.all(16), child: Text('ما سبب الإبلاغ؟', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold))),
        ...reasons.map((value) => ListTile(title: Text(value), onTap: () => Navigator.pop(ctx, value))),
      ])),
    );
    if (reason == null) return;
    try {
      await supabase.from('reports').insert({
        'reporter_id': supabase.auth.currentUser!.id,
        'listing_id': item['id'],
        'reason': reason,
      });
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تم إرسال البلاغ للمراجعة. شكراً لمساعدتنا.')));
    } on PostgrestException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    } catch (_) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تعذر إرسال البلاغ. حاول لاحقاً.')));
    }
  }

  Future<void> _showCreateListing() async {
    final created = await showModalBottomSheet<bool>(
      context: context, isScrollControlled: true, backgroundColor: Colors.transparent,
      builder: (_) => const CreateListingSheet());
    if (created == true) await _refresh();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('سوقي في جيبي', style: TextStyle(fontWeight: FontWeight.bold)),
      actions: [IconButton(tooltip: 'تسجيل الخروج', onPressed: () async => supabase.auth.signOut(), icon: const Icon(Icons.logout))]),
    floatingActionButton: _tab == 0 ? FloatingActionButton.extended(
      onPressed: _showCreateListing, backgroundColor: const Color(0xFF126B50), foregroundColor: Colors.white,
      icon: const Icon(Icons.add), label: const Text('أضف إعلاناً')) : null,
    bottomNavigationBar: NavigationBar(selectedIndex: _tab, onDestinationSelected: (v) => setState(() => _tab = v),
      destinations: const [
        NavigationDestination(icon: Icon(Icons.storefront_outlined), selectedIcon: Icon(Icons.storefront), label: 'الرئيسية'),
        NavigationDestination(icon: Icon(Icons.favorite_border), selectedIcon: Icon(Icons.favorite), label: 'المفضلة'),
        NavigationDestination(icon: Icon(Icons.chat_bubble_outline), selectedIcon: Icon(Icons.chat_bubble), label: 'المحادثات'),
        NavigationDestination(icon: Icon(Icons.person_outline), selectedIcon: Icon(Icons.person), label: 'حسابي'),
      ]),
    body: _tab == 0 ? _home() : _tab == 1
      ? _favorites() : _tab == 2 ? const ConversationsPage() : _account(),
  );

  Widget _home() => RefreshIndicator(onRefresh: _refresh, child: ListView(
    padding: const EdgeInsets.fromLTRB(16, 12, 16, 100), children: [
      TextField(onChanged: (v) => setState(() => _search = v.trim().toLowerCase()),
        decoration: const InputDecoration(hintText: 'ابحث عن سيارة، هاتف، عقار...', prefixIcon: Icon(Icons.search))),
      const SizedBox(height: 10),
      ExpansionTile(title: const Text('تصفية النتائج'), leading: const Icon(Icons.tune),
        children: [
          DropdownButtonFormField<String>(value: _filterCityId, decoration: const InputDecoration(labelText: 'المدينة', contentPadding: EdgeInsets.symmetric(horizontal: 12)),
            items: [const DropdownMenuItem<String>(value: null, child: Text('كل المدن')), ..._cities.map((x) => DropdownMenuItem<String>(value: x['id'].toString(), child: Text(x['name_ar'].toString())))],
            onChanged: (v) => setState(() => _filterCityId = v)),
          DropdownButtonFormField<String>(value: _filterCategoryId, decoration: const InputDecoration(labelText: 'القسم', contentPadding: EdgeInsets.symmetric(horizontal: 12)),
            items: [const DropdownMenuItem<String>(value: null, child: Text('كل الأقسام')), ..._categories.map((x) => DropdownMenuItem<String>(value: x['id'].toString(), child: Text(x['name_ar'].toString())))],
            onChanged: (v) => setState(() => _filterCategoryId = v)),
          DropdownButtonFormField<String>(value: _conditionFilter, decoration: const InputDecoration(labelText: 'الحالة'),
            items: const [DropdownMenuItem(value: 'all', child: Text('الكل')), DropdownMenuItem(value: 'new', child: Text('جديد')), DropdownMenuItem(value: 'used', child: Text('مستعمل'))],
            onChanged: (v) => setState(() => _conditionFilter = v ?? 'all')),
          Row(children: [
            Expanded(child: TextField(controller: _minPrice, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'أقل سعر'), onChanged: (_) => setState(() {}))),
            const SizedBox(width: 10),
            Expanded(child: TextField(controller: _maxPrice, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'أعلى سعر'), onChanged: (_) => setState(() {}))),
          ]),
          Align(alignment: Alignment.centerLeft, child: TextButton.icon(
            onPressed: () => setState(() { _filterCityId = null; _filterCategoryId = null; _conditionFilter = 'all'; _minPrice.clear(); _maxPrice.clear(); }),
            icon: const Icon(Icons.clear), label: const Text('مسح الفلاتر'))),
        ]),
      const SizedBox(height: 18),
      const Text('أحدث الإعلانات', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
      const SizedBox(height: 12),
      FutureBuilder<List<Map<String, dynamic>>>(future: _listings, builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) return const Center(child: Padding(
          padding: EdgeInsets.all(30), child: CircularProgressIndicator()));
        if (snapshot.hasError) return const Padding(padding: EdgeInsets.all(24),
          child: Text('تعذر تحميل الإعلانات. اسحب للتحديث.', textAlign: TextAlign.center));
        final min = num.tryParse(_minPrice.text.trim());
        final max = num.tryParse(_maxPrice.text.trim());
        final items = (snapshot.data ?? []).where((x) {
          final text = ('${x['title'] ?? ''} ${x['description'] ?? ''}').toLowerCase();
          final price = num.tryParse(x['price'].toString()) ?? 0;
          return text.contains(_search) &&
            (_filterCityId == null || x['city_id']?.toString() == _filterCityId) &&
            (_filterCategoryId == null || x['category_id']?.toString() == _filterCategoryId) &&
            (_conditionFilter == 'all' || x['condition'] == _conditionFilter) &&
            (min == null || price >= min) && (max == null || price <= max);
        }).toList();
        if (items.isEmpty) return const Padding(padding: EdgeInsets.all(28),
          child: Text('لا توجد إعلانات حالياً. كن أول من يضيف إعلاناً!', textAlign: TextAlign.center));
        return GridView.builder(shrinkWrap: true, physics: const NeverScrollableScrollPhysics(),
          itemCount: items.length,
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 2, childAspectRatio: .76, crossAxisSpacing: 12, mainAxisSpacing: 12),
          itemBuilder: (context, i) => _listingCard(items[i]));
      }),
    ]));

  Widget _listingCard(Map<String, dynamic> item) {
    final images = item['listing_images'] as List? ?? [];
    final url = images.isNotEmpty ? images.first['image_url']?.toString() : null;
    return InkWell(onTap: () => _openListing(item), child: Card(clipBehavior: Clip.antiAlias, child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Expanded(child: Stack(fit: StackFit.expand, children: [
        url == null || url.isEmpty
          ? const ColoredBox(color: Color(0xFFE8EFEB), child: Center(child: Icon(Icons.image_outlined, size: 48)))
          : Image.network(url, fit: BoxFit.cover, errorBuilder: (_, __, ___) => const Icon(Icons.broken_image_outlined)),
        Positioned(top: 5, left: 5, child: CircleAvatar(
          backgroundColor: Colors.white, radius: 18,
          child: IconButton(padding: EdgeInsets.zero, iconSize: 19,
            onPressed: () => _toggleFavorite(item['id'].toString()),
            icon: Icon(_favoriteIds.contains(item['id'].toString()) ? Icons.favorite : Icons.favorite_border,
              color: const Color(0xFF126B50))),
        )),
      ])),
      Padding(padding: const EdgeInsets.all(10), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(item['title']?.toString() ?? '', maxLines: 2, overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontWeight: FontWeight.w600)),
        const SizedBox(height: 5),
        Text('${item['price']} جنيه سوداني', style: const TextStyle(color: Color(0xFF126B50), fontWeight: FontWeight.bold)),
        Text(item['condition'] == 'new' ? 'جديد' : 'مستعمل', style: const TextStyle(color: Colors.black54, fontSize: 12)),
      ])),
    ])));
  }

  Widget _account() {
    final user = supabase.auth.currentUser;
    final isAdmin = user?.appMetadata['role'] == 'admin';
    return Column(children: [
      if (isAdmin)
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
          child: SizedBox(width: double.infinity, child: FilledButton.icon(
            onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const AdminPage())),
            icon: const Icon(Icons.admin_panel_settings_outlined),
            label: const Text('لوحة إدارة المدفوعات'),
          )),
        ),
      Expanded(child: MyListingsPanel(email: user?.email ?? '')),
    ]);
  }
}

class EditListingSheet extends StatefulWidget {
  final Map<String, dynamic> listing;
  const EditListingSheet({super.key, required this.listing});
  @override
  State<EditListingSheet> createState() => _EditListingSheetState();
}
class _EditListingSheetState extends State<EditListingSheet> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _title, _description, _price;
  bool _busy = false;
  String _condition = 'used';
  String? _categoryId, _cityId;
  List<Map<String,dynamic>> _categories = [], _cities = [];
  @override
  void initState() {
    super.initState();
    _title = TextEditingController(text: widget.listing['title']?.toString() ?? '');
    _description = TextEditingController(text: widget.listing['description']?.toString() ?? '');
    _price = TextEditingController(text: widget.listing['price']?.toString() ?? '');
    _condition = widget.listing['condition']?.toString() ?? 'used';
    _categoryId = widget.listing['category_id']?.toString();
    _cityId = widget.listing['city_id']?.toString();
    _loadOptions();
  }
  @override
  void dispose() { _title.dispose(); _description.dispose(); _price.dispose(); super.dispose(); }
  Future<void> _loadOptions() async {
    try {
      final r = await Future.wait([
        supabase.from('categories').select('id,name_ar').order('name_ar'),
        supabase.from('cities').select('id,name_ar').order('name_ar'),
      ]);
      if (mounted) setState(() {
        _categories = List<Map<String,dynamic>>.from(r[0]);
        _cities = List<Map<String,dynamic>>.from(r[1]);
      });
    } catch (_) {}
  }
  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _busy = true);
    try {
      final result = await supabase.from('listings').update({
        'title': _title.text.trim(), 'description': _description.text.trim(),
        'price': num.parse(_price.text.trim()), 'condition': _condition,
        'category_id': _categoryId, 'city_id': _cityId,
      }).eq('id', widget.listing['id'].toString()).select('id');
      if (!mounted) return;
      if (result.isNotEmpty) { Navigator.pop(context, true); }
      else { ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('لم يتم تعديل الإعلان. تحقق من الصلاحيات.'))); }
    } catch (_) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تعذر حفظ التعديلات. حاول مرة أخرى.')));
    } finally { if (mounted) setState(() => _busy = false); }
  }
  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.fromLTRB(18, 18, 18, MediaQuery.of(context).viewInsets.bottom + 20),
    child: SafeArea(child: SingleChildScrollView(child: Form(key: _formKey, child: Column(
      mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const Text('تعديل الإعلان', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
        TextFormField(controller: _title, decoration: const InputDecoration(labelText: 'العنوان'),
          validator: (v) => v == null || v.trim().length < 3 || v.trim().length > 100 ? 'العنوان بين 3 و100 حرف' : null),
        TextFormField(controller: _description, maxLines: 3, maxLength: 1000, decoration: const InputDecoration(labelText: 'الوصف')),
        TextFormField(controller: _price, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'السعر بالجنيه السوداني'),
          validator: (v) { final n = num.tryParse(v ?? ''); return n == null || n < 0 ? 'أدخل سعراً صحيحاً' : null; }),
        DropdownButtonFormField<String>(value: _condition, decoration: const InputDecoration(labelText: 'الحالة'),
          items: const [DropdownMenuItem(value: 'new', child: Text('جديد')), DropdownMenuItem(value: 'used', child: Text('مستعمل'))],
          onChanged: (v) => setState(() => _condition = v ?? 'used')),
        DropdownButtonFormField<String>(value: _categoryId, decoration: const InputDecoration(labelText: 'القسم'),
          items: [const DropdownMenuItem<String>(value: null, child: Text('بدون قسم')), ..._categories.map((x) => DropdownMenuItem<String>(value: x['id'].toString(), child: Text(x['name_ar'].toString())))],
          onChanged: (v) => setState(() => _categoryId = v)),
        DropdownButtonFormField<String>(value: _cityId, decoration: const InputDecoration(labelText: 'المدينة'),
          items: [const DropdownMenuItem<String>(value: null, child: Text('بدون مدينة')), ..._cities.map((x) => DropdownMenuItem<String>(value: x['id'].toString(), child: Text(x['name_ar'].toString())))],
          onChanged: (v) => setState(() => _cityId = v)),
        const SizedBox(height: 14),
        FilledButton(onPressed: _busy ? null : _save, child: _busy ? const CircularProgressIndicator() : const Text('حفظ التعديلات')),
      ],
    )))),
  );
}

class CreateListingSheet extends StatefulWidget {
  const CreateListingSheet({super.key});
  @override
  State<CreateListingSheet> createState() => _CreateListingSheetState();
}
class _CreateListingSheetState extends State<CreateListingSheet> {
  final _formKey = GlobalKey<FormState>();
  final _title = TextEditingController(), _description = TextEditingController(), _price = TextEditingController();
  bool _busy = false;
  XFile? _photo;
  String _condition = 'used';
  String? _categoryId, _cityId;
  List<Map<String, dynamic>> _categories = [], _cities = [];

  @override
  void initState() { super.initState(); _loadOptions(); }
  @override
  void dispose() { _title.dispose(); _description.dispose(); _price.dispose(); super.dispose(); }

  Future<void> _loadOptions() async {
    try {
      final results = await Future.wait([
        supabase.from('categories').select('id,name_ar').order('name_ar'),
        supabase.from('cities').select('id,name_ar').order('name_ar'),
      ]);
      if (mounted) setState(() {
        _categories = List<Map<String, dynamic>>.from(results[0]);
        _cities = List<Map<String, dynamic>>.from(results[1]);
      });
    } catch (_) {}
  }

  Future<void> _pickPhoto() async {
    final picked = await ImagePicker().pickImage(source: ImageSource.gallery, imageQuality: 82, maxWidth: 1600);
    if (picked != null && mounted) setState(() => _photo = picked);
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    final user = supabase.auth.currentUser;
    if (user == null) return;
    setState(() => _busy = true);
    String? insertedListingId;
    String? uploadedPath;
    try {
      final inserted = await supabase.from('listings').insert({
        'seller_id': user.id, 'title': _title.text.trim(),
        'description': _description.text.trim(), 'price': num.parse(_price.text.trim()),
        'condition': _condition, 'category_id': _categoryId, 'city_id': _cityId,
      }).select('id').single();
      insertedListingId = inserted['id'].toString();
      if (_photo != null) {
        final rawExt = _photo!.name.contains('.') ? _photo!.name.split('.').last.toLowerCase() : 'jpg';
        const allowed = {'jpg', 'jpeg', 'png', 'webp'};
        if (!allowed.contains(rawExt)) throw Exception('صيغة الصورة غير مدعومة. استخدم JPG أو PNG أو WEBP.');
        final ext = rawExt == 'jpeg' ? 'jpg' : rawExt;
        final path = user.id + '/' + insertedListingId + '/' + DateTime.now().microsecondsSinceEpoch.toString() + '.' + ext;
        uploadedPath = path;
        await supabase.storage.from('listing-images').upload(path, File(_photo!.path), fileOptions: FileOptions(contentType: ext == 'png' ? 'image/png' : ext == 'webp' ? 'image/webp' : 'image/jpeg'));
        final imageUrl = supabase.storage.from('listing-images').getPublicUrl(path);
        await supabase.from('listing_images').insert({'listing_id': inserted['id'], 'image_url': imageUrl});
      }
      if (mounted) Navigator.pop(context, true);
    } on PostgrestException catch (e) {
      if (uploadedPath != null) { try { await supabase.storage.from('listing-images').remove([uploadedPath]); } catch (_) {} }
      if (insertedListingId != null) { try { await supabase.from('listings').delete().eq('id', insertedListingId!); } catch (_) {} }
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    } catch (e) {
      if (uploadedPath != null) { try { await supabase.storage.from('listing-images').remove([uploadedPath]); } catch (_) {} }
      if (insertedListingId != null) { try { await supabase.from('listings').delete().eq('id', insertedListingId!); } catch (_) {} }
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e is Exception ? e.toString().replaceFirst('Exception: ', '') : 'تعذر نشر الإعلان. حاول مرة أخرى.')));
    } finally { if (mounted) setState(() => _busy = false); }
  }

  @override
  Widget build(BuildContext context) => Container(
    padding: EdgeInsets.fromLTRB(20, 20, 20, MediaQuery.of(context).viewInsets.bottom + 24),
    decoration: const BoxDecoration(color: Colors.white, borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
    child: SafeArea(child: SingleChildScrollView(child: Form(key: _formKey, child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
        const Text('إضافة إعلان جديد', style: TextStyle(fontSize: 21, fontWeight: FontWeight.bold)),
        const SizedBox(height: 12),
        OutlinedButton.icon(onPressed: _busy ? null : _pickPhoto,
          icon: const Icon(Icons.add_photo_alternate_outlined),
          label: Text(_photo == null ? 'اختيار صورة للإعلان' : 'تم اختيار الصورة: ' + _photo!.name)),
        const SizedBox(height: 12),
        TextFormField(controller: _title, decoration: const InputDecoration(labelText: 'عنوان الإعلان'),
          validator: (v) => v == null || v.trim().length < 3 || v.trim().length > 100 ? 'العنوان يجب أن يكون بين 3 و100 حرف' : null),
        const SizedBox(height: 12),
        TextFormField(controller: _description, maxLines: 3, maxLength: 1000, decoration: const InputDecoration(labelText: 'وصف الإعلان'), validator: (v) => (v?.trim().length ?? 0) > 1000 ? 'الوصف طويل جداً' : null),
        const SizedBox(height: 12),
        TextFormField(controller: _price, keyboardType: TextInputType.number,
          decoration: const InputDecoration(labelText: 'السعر بالجنيه السوداني'),
          validator: (v) { final n = num.tryParse(v ?? ''); return n == null || n < 0 ? 'أدخل سعراً صحيحاً' : null; }),
        const SizedBox(height: 12),
        DropdownButtonFormField<String>(value: _condition, decoration: const InputDecoration(labelText: 'الحالة'),
          items: const [DropdownMenuItem(value: 'new', child: Text('جديد')), DropdownMenuItem(value: 'used', child: Text('مستعمل'))],
          onChanged: (v) => setState(() => _condition = v ?? 'used')),
        const SizedBox(height: 12),
        DropdownButtonFormField<String>(value: _categoryId, decoration: const InputDecoration(labelText: 'القسم (اختياري)'),
          items: _categories.map((c) => DropdownMenuItem<String>(value: c['id'].toString(), child: Text(c['name_ar'].toString()))).toList(),
          onChanged: (v) => setState(() => _categoryId = v)),
        const SizedBox(height: 12),
        DropdownButtonFormField<String>(value: _cityId, decoration: const InputDecoration(labelText: 'المدينة (اختياري)'),
          items: _cities.map((c) => DropdownMenuItem<String>(value: c['id'].toString(), child: Text(c['name_ar'].toString()))).toList(),
          onChanged: (v) => setState(() => _cityId = v)),
        const SizedBox(height: 18),
        FilledButton(onPressed: _busy ? null : _save,
          child: _busy ? const CircularProgressIndicator() : const Text('نشر الإعلان')),
      ],
    )))),
  );
}


class MyListingsPanel extends StatefulWidget {
  final String email;
  const MyListingsPanel({super.key, required this.email});
  @override
  State<MyListingsPanel> createState() => _MyListingsPanelState();
}

class _MyListingsPanelState extends State<MyListingsPanel> {
  late Future<List<Map<String, dynamic>>> _items;
  @override
  void initState() { super.initState(); _items = _load(); }
  Future<List<Map<String, dynamic>>> _load() async {
    final rows = await supabase.from('listings')
      .select('id,title,description,price,status,condition,category_id,city_id,created_at,listing_images(image_url)')
      .eq('seller_id', supabase.auth.currentUser!.id)
      .order('created_at', ascending: false);
    return List<Map<String, dynamic>>.from(rows);
  }
  Future<void> _editListing(Map<String,dynamic> item) async {
    final saved = await showModalBottomSheet<bool>(context: context, isScrollControlled: true,
      backgroundColor: Colors.transparent, builder: (_) => EditListingSheet(listing: item));
    if (saved == true && mounted) setState(() => _items = _load());
  }

  Future<void> _deleteListing(String id) async {
    final confirmed = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
      title: const Text('حذف الإعلان؟'),
      content: const Text('لن تتمكن من استعادة الإعلان بعد حذفه.'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('حذف')),
      ],
    ));
    if (confirmed != true) return;
    try {
      final deleted = await supabase.from('listings').delete().eq('id', id).select('id');
      if (!mounted) return;
      setState(() => _items = _load());
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(
        deleted.isEmpty ? 'لم يتم الحذف؛ تحقق من صلاحيات الإعلان.' : 'تم حذف الإعلان.')));
    } on PostgrestException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    } catch (_) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تعذر حذف الإعلان.')));
    }
  }

  Future<void> _editProfile() async {
    final user = supabase.auth.currentUser;
    if (user == null) return;
    try {
      final profile = await supabase.from('profiles')
          .select('display_name').eq('id', user.id).maybeSingle();
      if (!mounted) return;
      final name = await showDialog<String>(
        context: context,
        builder: (_) => EditProfileNameDialog(
          initialName: profile?['display_name']?.toString() ?? '',
        ),
      );
      if (!mounted || name == null) return;
      if (name.isEmpty || name.length > 60) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('الاسم يجب أن يكون بين حرف و60 حرفاً.')),
        );
        return;
      }
      await supabase.from('profiles').upsert({
        'id': user.id,
        'display_name': name,
      });
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('تم تحديث الاسم.')),
        );
      }
    } on PostgrestException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('تعذر تحديث الاسم: ${e.message}')),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('تعذر تحديث الملف الشخصي. حاول مرة أخرى.')),
        );
      }
    }
  }

  Future<void> _changeStatus(String id, String status) async {
    try {
      final changed = await supabase.from('listings').update({'status': status}).eq('id', id).select('id');
      if (mounted) {
        setState(() => _items = _load());
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(changed.isEmpty ? 'لم يتم تحديث الإعلان. تحقق من الصلاحيات.' : 'تم تحديث حالة الإعلان.')));
      }
    } on PostgrestException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    }
  }
  @override
  Widget build(BuildContext context) => FutureBuilder<List<Map<String, dynamic>>>(
    future: _items,
    builder: (context, snapshot) {
      if (snapshot.connectionState == ConnectionState.waiting) return const Center(child: CircularProgressIndicator());
      if (snapshot.hasError) return const Center(child: Text('تعذر تحميل إعلاناتك.'));
      final rows = snapshot.data ?? [];
      return RefreshIndicator(onRefresh: () async { setState(() => _items = _load()); await _items; }, child: ListView(padding: const EdgeInsets.all(16), children: [
        Row(children: [
          const CircleAvatar(radius: 27, child: Icon(Icons.person)),
          const SizedBox(width: 12),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('حسابي', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
            Text(widget.email, style: const TextStyle(color: Colors.black54)),
          ])),
          IconButton(tooltip: 'تعديل الملف الشخصي', onPressed: _editProfile, icon: const Icon(Icons.edit_outlined)),
          IconButton(tooltip: 'تسجيل الخروج', onPressed: () async => supabase.auth.signOut(), icon: const Icon(Icons.logout)),
        ]),
        const SizedBox(height: 16),
        Card(child: ListTile(
          leading: const Icon(Icons.account_balance_wallet_outlined, color: Color(0xFF126B50)),
          title: const Text('الدفع عبر بنكك'),
          subtitle: const Text('عرض بيانات التحويل وإرسال إثبات الدفع'),
          trailing: const Icon(Icons.chevron_left),
          onTap: () => showModalBottomSheet<void>(context: context, isScrollControlled: true, builder: (_) => const BankakPaymentSheet()),
        )),
        const SizedBox(height: 22),
        Text('إعلاناتي (${rows.length})', style: const TextStyle(fontSize: 19, fontWeight: FontWeight.bold)),
        const SizedBox(height: 10),
        if (rows.isEmpty) const Padding(padding: EdgeInsets.all(24), child: Text('لم تنشر أي إعلان بعد.', textAlign: TextAlign.center)),
        ...rows.map((item) {
          final status = item['status'].toString();
          final imageRows = item['listing_images'] as List? ?? [];
          final image = imageRows.isNotEmpty ? imageRows.first['image_url']?.toString() : null;
          return Card(child: ListTile(
            leading: image == null ? const CircleAvatar(child: Icon(Icons.inventory_2_outlined))
              : ClipRRect(borderRadius: BorderRadius.circular(8), child: Image.network(image, width: 48, height: 48, fit: BoxFit.cover)),
            title: Text(item['title']?.toString() ?? '', maxLines: 1, overflow: TextOverflow.ellipsis),
            subtitle: Text('${item['price']} جنيه سوداني • ${status == 'active' ? 'نشط' : status == 'sold' ? 'تم البيع' : status}'),
            trailing: PopupMenuButton<String>(
              onSelected: (v) {
                if (v == 'edit') { _editListing(item); }
                else if (v == 'delete') { _deleteListing(item['id'].toString()); }
                else { _changeStatus(item['id'].toString(), v); }
              },
              itemBuilder: (_) => const [
                PopupMenuItem(value: 'edit', child: Text('تعديل الإعلان')),
                PopupMenuItem(value: 'active', child: Text('إعادة تنشيط')),
                PopupMenuItem(value: 'sold', child: Text('تم البيع')),
                PopupMenuItem(value: 'archived', child: Text('أرشفة الإعلان')),
                PopupMenuDivider(),
                PopupMenuItem(value: 'delete', child: Text('حذف الإعلان')),
              ],
            ),
          ));
        }),
      ]));
    },
  );
}


class EditProfileNameDialog extends StatefulWidget {
  final String initialName;
  const EditProfileNameDialog({super.key, required this.initialName});

  @override
  State<EditProfileNameDialog> createState() => _EditProfileNameDialogState();
}

class _EditProfileNameDialogState extends State<EditProfileNameDialog> {
  late final TextEditingController _nameController;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: widget.initialName);
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('تعديل الاسم'),
    content: TextField(
      controller: _nameController,
      maxLength: 60,
      textInputAction: TextInputAction.done,
      decoration: const InputDecoration(labelText: 'الاسم الظاهر'),
      onSubmitted: (_) => Navigator.of(context).pop(_nameController.text.trim()),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.of(context).pop(),
        child: const Text('إلغاء'),
      ),
      FilledButton(
        onPressed: () => Navigator.of(context).pop(_nameController.text.trim()),
        child: const Text('حفظ'),
      ),
    ],
  );
}

class BankakPaymentSheet extends StatefulWidget {
  const BankakPaymentSheet({super.key});
  @override
  State<BankakPaymentSheet> createState() => _BankakPaymentSheetState();
}

class _BankakPaymentSheetState extends State<BankakPaymentSheet> {
  final _amount = TextEditingController();
  XFile? _proof;
  String _type = 'subscription';
  String _plan = 'monthly';
  String? _listingId;
  List<Map<String, dynamic>> _myListings = [];
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _loadMyListings();
  }

  Future<void> _loadMyListings() async {
    try {
      final rows = await supabase.from('listings').select('id,title')
        .eq('seller_id', supabase.auth.currentUser!.id).order('created_at', ascending: false);
      if (mounted) setState(() => _myListings = List<Map<String, dynamic>>.from(rows));
    } catch (_) {}
  }

  @override
  void dispose() { _amount.dispose(); super.dispose(); }

  Future<void> _pickProof() async {
    final file = await ImagePicker().pickImage(source: ImageSource.gallery, imageQuality: 82, maxWidth: 1600);
    if (file != null && mounted) setState(() => _proof = file);
  }

  Future<void> _submit() async {
    final user = supabase.auth.currentUser;
    final amount = num.tryParse(_amount.text.trim());
    if (user == null || amount == null || amount <= 0 || _proof == null) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('أدخل المبلغ واختر صورة إثبات التحويل.')));
      return;
    }
    setState(() => _busy = true);
    String? path;
    String? relatedId;
    String? relatedTable;
    try {
      final extRaw = _proof!.name.contains('.') ? _proof!.name.split('.').last.toLowerCase() : 'jpg';
      if (!{'jpg', 'jpeg', 'png', 'webp'}.contains(extRaw)) throw Exception('صيغة الصورة غير مدعومة.');
      final ext = extRaw == 'jpeg' ? 'jpg' : extRaw;
      path = user.id + '/' + DateTime.now().microsecondsSinceEpoch.toString() + '.' + ext;
      await supabase.storage.from('payment-proofs').upload(path!, File(_proof!.path),
        fileOptions: FileOptions(contentType: ext == 'png' ? 'image/png' : ext == 'webp' ? 'image/webp' : 'image/jpeg'));
      if (_type == 'subscription') {
        final row = await supabase.from('subscriptions').insert({
          'user_id': user.id, 'plan': _plan, 'price_sdg': amount, 'status': 'pending',
        }).select('id').single();
        relatedId = row['id'].toString();
        relatedTable = 'subscriptions';
      } else {
        if (_listingId == null) throw Exception('اختر إعلاناً لتمييزه أولاً.');
        final row = await supabase.from('featured_ads').insert({
          'user_id': user.id, 'listing_id': _listingId, 'price_sdg': amount, 'status': 'pending',
        }).select('id').single();
        relatedId = row['id'].toString();
        relatedTable = 'featured_ads';
      }
      await supabase.from('payment_submissions').insert({
        'user_id': user.id,
        'payment_type': _type,
        'related_id': relatedId,
        'amount_sdg': amount,
        'proof_url': path,
      });
      if (!mounted) return;
      Navigator.pop(context);
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تم إرسال إثبات التحويل للمراجعة. سيتم تفعيل الخدمة بعد اعتماد الدفع.')));
    } catch (e) {
      if (relatedId != null && relatedTable != null) {
        try { await supabase.from(relatedTable).delete().eq('id', relatedId); } catch (_) {}
      }
      if (path != null) { try { await supabase.storage.from('payment-proofs').remove([path]); } catch (_) {} }
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('تعذر إرسال الطلب: $e')));
    } finally { if (mounted) setState(() => _busy = false); }
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.fromLTRB(20, 20, 20, MediaQuery.of(context).viewInsets.bottom + 24),
    child: SafeArea(child: SingleChildScrollView(child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
        const Text('الدفع عبر بنكك', style: TextStyle(fontSize: 21, fontWeight: FontWeight.bold)),
        const SizedBox(height: 12),
        const Card(child: Padding(padding: EdgeInsets.all(14), child: Column(
          crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('حوّل المبلغ إلى الحساب التالي عبر تطبيق بنكك:'),
            SizedBox(height: 10),
            Text('رقم الحساب: 4840233', style: TextStyle(fontWeight: FontWeight.bold)),
            Text('اسم المستفيد: أحمد بشير آدم عبد الفضيل', style: TextStyle(fontWeight: FontWeight.bold)),
            Text('رقم الهاتف: 0113031053', style: TextStyle(fontWeight: FontWeight.bold)),
            SizedBox(height: 8),
            Text('بعد التحويل، أرفق صورة الإيصال. لا يتم تفعيل الخدمة إلا بعد مراجعة التحويل واعتماده.'),
          ],
        ))),
        const SizedBox(height: 12),
        DropdownButtonFormField<String>(
          value: _type, decoration: const InputDecoration(labelText: 'نوع الدفع'),
          items: const [
            DropdownMenuItem(value: 'subscription', child: Text('اشتراك')),
            DropdownMenuItem(value: 'featured', child: Text('تمييز إعلان')),
          ],
          onChanged: _busy ? null : (v) => setState(() => _type = v ?? 'subscription'),
        ),
        const SizedBox(height: 10),
        if (_type == 'subscription')
          DropdownButtonFormField<String>(
            value: _plan, decoration: const InputDecoration(labelText: 'مدة الاشتراك'),
            items: const [
              DropdownMenuItem(value: 'weekly', child: Text('أسبوعي')),
              DropdownMenuItem(value: 'monthly', child: Text('شهري')),
              DropdownMenuItem(value: 'yearly', child: Text('سنوي')),
            ],
            onChanged: _busy ? null : (v) => setState(() => _plan = v ?? 'monthly'),
          )
        else
          DropdownButtonFormField<String>(
            value: _listingId, decoration: const InputDecoration(labelText: 'الإعلان المراد تمييزه'),
            items: _myListings.map((x) => DropdownMenuItem<String>(
              value: x['id'].toString(), child: Text(x['title'].toString(), overflow: TextOverflow.ellipsis),
            )).toList(),
            onChanged: _busy ? null : (v) => setState(() => _listingId = v),
          ),
        const SizedBox(height: 10),
        TextField(controller: _amount, keyboardType: TextInputType.number,
          decoration: const InputDecoration(labelText: 'المبلغ المحوّل بالجنيه السوداني')),
        const SizedBox(height: 10),
        OutlinedButton.icon(onPressed: _busy ? null : _pickProof,
          icon: const Icon(Icons.receipt_long_outlined),
          label: Text(_proof == null ? 'إرفاق صورة إيصال بنكك' : 'تم اختيار: ' + _proof!.name)),
        const SizedBox(height: 14),
        FilledButton(onPressed: _busy ? null : _submit,
          child: _busy ? const CircularProgressIndicator() : const Text('إرسال إثبات الدفع')),
      ],
    ))),
  );
}
