import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../main.dart';

class AuthPage extends StatefulWidget {
  const AuthPage({super.key});
  @override
  State<AuthPage> createState() => _AuthPageState();
}

class _AuthPageState extends State<AuthPage> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _isSignUp = true, _busy = false, _hidePassword = true;

  @override
  void dispose() { _name.dispose(); _email.dispose(); _password.dispose(); super.dispose(); }

  void _message(String value, {bool error = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(value), backgroundColor: error ? Colors.red.shade700 : const Color(0xFF126B50)));
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _busy = true);
    try {
      final email = _email.text.trim();
      if (_isSignUp) {
        final response = await supabase.auth.signUp(
          email: email, password: _password.text,
          data: {'display_name': _name.text.trim()},
        );
        final user = response.user;
        if (user != null && response.session != null) {
          await supabase.from('profiles').upsert({'id': user.id, 'display_name': _name.text.trim()});
          _message('تم إنشاء الحساب بنجاح');
        } else {
          _message('تم إنشاء الحساب. افحص بريدك لتأكيد التسجيل ثم سجّل الدخول.');
        }
      } else {
        final response = await supabase.auth.signInWithPassword(email: email, password: _password.text);
        final user = response.user;
        if (user != null) {
          await supabase.from('profiles').upsert({
            'id': user.id,
            'display_name': (user.userMetadata?['display_name'] as String?) ?? email.split('@').first,
          });
          _message('مرحباً بعودتك');
        }
      }
    } on AuthException catch (e) {
      _message(e.message, error: true);
    } on PostgrestException catch (e) {
      _message('تم تسجيل الدخول، لكن تعذر حفظ الملف الشخصي: ${e.message}', error: true);
    } catch (_) {
      _message('حدث خطأ غير متوقع. حاول مرة أخرى.', error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(child: Center(child: SingleChildScrollView(
      padding: const EdgeInsets.all(22),
      child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 440), child: Form(
        key: _formKey,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const SizedBox(height: 18),
          const CircleAvatar(radius: 42, backgroundColor: Color(0xFFE1F1E9),
            child: Icon(Icons.storefront, size: 46, color: Color(0xFF126B50))),
          const SizedBox(height: 18),
          const Text('سوقي في جيبي', textAlign: TextAlign.center,
            style: TextStyle(fontSize: 29, fontWeight: FontWeight.bold, color: Color(0xFF126B50))),
          const SizedBox(height: 8),
          Text(_isSignUp ? 'أنشئ حسابك وابدأ البيع والشراء' : 'سجّل الدخول للمتابعة',
            textAlign: TextAlign.center, style: const TextStyle(color: Colors.black54, fontSize: 16)),
          const SizedBox(height: 28),
          if (_isSignUp) ...[
            TextFormField(controller: _name, textInputAction: TextInputAction.next,
              decoration: const InputDecoration(labelText: 'الاسم'),
              validator: (v) => _isSignUp && (v == null || v.trim().length < 2) ? 'اكتب اسمك (حرفان على الأقل)' : null),
            const SizedBox(height: 14),
          ],
          TextFormField(controller: _email, keyboardType: TextInputType.emailAddress,
            textInputAction: TextInputAction.next, decoration: const InputDecoration(labelText: 'البريد الإلكتروني'),
            validator: (v) => v == null || !RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(v.trim()) ? 'أدخل بريداً إلكترونياً صحيحاً' : null),
          const SizedBox(height: 14),
          TextFormField(controller: _password, obscureText: _hidePassword,
            decoration: InputDecoration(labelText: 'كلمة المرور', suffixIcon: IconButton(
              onPressed: () => setState(() => _hidePassword = !_hidePassword),
              icon: Icon(_hidePassword ? Icons.visibility : Icons.visibility_off))),
            validator: (v) => v == null || v.length < 8 ? 'كلمة المرور يجب أن تكون 8 أحرف على الأقل' : null),
          const SizedBox(height: 20),
          FilledButton(onPressed: _busy ? null : _submit,
            style: FilledButton.styleFrom(backgroundColor: const Color(0xFF126B50), padding: const EdgeInsets.symmetric(vertical: 15)),
            child: _busy ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
              : Text(_isSignUp ? 'إنشاء حساب' : 'تسجيل الدخول')),
          TextButton(onPressed: _busy ? null : () => setState(() => _isSignUp = !_isSignUp),
            child: Text(_isSignUp ? 'لديك حساب؟ سجّل الدخول' : 'ليس لديك حساب؟ أنشئ حساباً جديداً')),
        ]),
      )),
    ))),
  );
}
