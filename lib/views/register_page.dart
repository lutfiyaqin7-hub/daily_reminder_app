import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import '../services/auth_service.dart';

class RegisterPage extends StatefulWidget {
  const RegisterPage({super.key});
  @override
  State<RegisterPage> createState() => _RegisterPageState();
}

class _RegisterPageState extends State<RegisterPage> {
  final _nameController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmController = TextEditingController();
  bool _loading = false;
  bool _obscure = true;

  Future<void> _register() async {
    final name = _nameController.text.trim();
    final email = _emailController.text.trim();
    final password = _passwordController.text;
    if (name.isEmpty || email.isEmpty || password.isEmpty || _confirmController.text.isEmpty) {
      _message('Semua kolom wajib diisi.'); return;
    }
    if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email)) {
      _message('Masukkan alamat email yang valid.'); return;
    }
    if (password.length < 6) { _message('Password minimal 6 karakter.'); return; }
    if (password != _confirmController.text) { _message('Konfirmasi password tidak cocok.'); return; }
    setState(() => _loading = true);
    try {
      await AuthService().register(email: email, password: password, name: name);
      // Akun dibuat lalu sesi ditutup agar pengguna masuk melalui halaman Login.
      await AuthService().logout();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Registrasi berhasil. Silakan login.'), backgroundColor: Colors.green),
      );
      Navigator.pop(context);
    } on FirebaseAuthException catch (e) {
      final message = switch (e.code) {
        'email-already-in-use' => 'Email sudah terdaftar.',
        'invalid-email' => 'Format email tidak valid.',
        'weak-password' => 'Password terlalu lemah. Gunakan minimal 6 karakter.',
        'network-request-failed' => 'Periksa koneksi internet.',
        'operation-not-allowed' => 'Metode Email/Password belum diaktifkan di Firebase Console.',
        _ => 'Registrasi gagal. Silakan coba kembali.',
      };
      _message(message);
    } catch (_) {
      _message('Registrasi gagal. Periksa koneksi dan konfigurasi Firebase.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _message(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  @override
  void dispose() {
    _nameController.dispose(); _emailController.dispose();
    _passwordController.dispose(); _confirmController.dispose(); super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    const primary = Color(0xFF4F46E5);
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(gradient: LinearGradient(colors: [primary, Color(0xFF818CF8)], begin: Alignment.topLeft, end: Alignment.bottomRight)),
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Card(
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(26)),
              child: Padding(
                padding: const EdgeInsets.all(28),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Container(padding: const EdgeInsets.all(18), decoration: const BoxDecoration(color: Color(0xFFEEF2FF), shape: BoxShape.circle), child: const Icon(Icons.person_add_alt_1, size: 42, color: primary)),
                  const SizedBox(height: 18),
                  const Text('Buat Akun Baru', style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold, color: Color(0xFF1E293B))),
                  const SizedBox(height: 24),
                  TextField(controller: _nameController, textCapitalization: TextCapitalization.words, decoration: const InputDecoration(labelText: 'Nama Lengkap', prefixIcon: Icon(Icons.person_outline), border: OutlineInputBorder())),
                  const SizedBox(height: 14),
                  TextField(controller: _emailController, keyboardType: TextInputType.emailAddress, decoration: const InputDecoration(labelText: 'Email', prefixIcon: Icon(Icons.email_outlined), border: OutlineInputBorder())),
                  const SizedBox(height: 14),
                  TextField(controller: _passwordController, obscureText: _obscure, decoration: InputDecoration(labelText: 'Password', prefixIcon: const Icon(Icons.lock_outline), suffixIcon: IconButton(icon: Icon(_obscure ? Icons.visibility_off : Icons.visibility), onPressed: () => setState(() => _obscure = !_obscure)), border: const OutlineInputBorder())),
                  const SizedBox(height: 14),
                  TextField(controller: _confirmController, obscureText: true, onSubmitted: (_) => _loading ? null : _register(), decoration: const InputDecoration(labelText: 'Konfirmasi Password', prefixIcon: Icon(Icons.lock_reset), border: OutlineInputBorder())),
                  const SizedBox(height: 24),
                  SizedBox(width: double.infinity, height: 52, child: ElevatedButton(
                    onPressed: _loading ? null : _register,
                    style: ElevatedButton.styleFrom(backgroundColor: primary, foregroundColor: Colors.white),
                    child: _loading ? const CircularProgressIndicator(color: Colors.white) : const Text('Daftar Sekarang', style: TextStyle(fontWeight: FontWeight.bold)),
                  )),
                  const SizedBox(height: 12),
                  TextButton(onPressed: _loading ? null : () => Navigator.pop(context), child: const Text('Sudah punya akun? Login')),
                ]),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
