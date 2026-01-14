import 'dart:convert';
import 'package:flutter/material.dart';
import '../services/api_client.dart';

class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key});

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  final ApiClient _apiClient = ApiClient();

  // Các controller để lấy dữ liệu nhập vào
  final _userController = TextEditingController();
  final _passController = TextEditingController();
  final _emailController = TextEditingController();
  final _nameController = TextEditingController();

  // Mặc định là Nhân viên

  bool _isLoading = false;

  Future<void> _register() async {
    // 1. Kiểm tra nhập liệu
    if (_userController.text.isEmpty || _passController.text.isEmpty || _emailController.text.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Vui lòng nhập đầy đủ thông tin!")));
      return;
    }

    setState(() => _isLoading = true);

    // 2. Gọi API Đăng ký
    try {
      final body = {
        "username": _userController.text,
        "password": _passController.text,
        "email": _emailController.text,
        "fullName": _nameController.text,

      };

      final response = await _apiClient.post('UserApi/register', body);

      if (response.statusCode == 200) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Đăng ký thành công! Vui lòng đăng nhập.")));
          Navigator.pop(context); // Quay về màn hình Login
        }
      } else {
        // Nếu lỗi thì hiện thông báo từ Server trả về
        final data = jsonDecode(response.body);
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(data['message'] ?? "Đăng ký thất bại")));
      }
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text("Lỗi: $e")));
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text("Đăng ký tài khoản")),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          children: [
            const Icon(Icons.person_add, size: 60, color: Colors.blue),
            const SizedBox(height: 20),

            TextField(controller: _userController, decoration: const InputDecoration(labelText: "Tài khoản (*)", border: OutlineInputBorder())),
            const SizedBox(height: 12),
            TextField(controller: _passController, obscureText: true, decoration: const InputDecoration(labelText: "Mật khẩu (*)", border: OutlineInputBorder())),
            const SizedBox(height: 12),
            TextField(controller: _emailController, decoration: const InputDecoration(labelText: "Email (*)", border: OutlineInputBorder())),
            const SizedBox(height: 12),
            TextField(controller: _nameController, decoration: const InputDecoration(labelText: "Họ tên đầy đủ", border: OutlineInputBorder())),
            const SizedBox(height: 12),


            const SizedBox(height: 24),
            SizedBox(
              width: double.infinity,
              height: 50,
              child: ElevatedButton(
                onPressed: _isLoading ? null : _register,
                child: _isLoading ? const CircularProgressIndicator() : const Text("ĐĂNG KÝ"),
              ),
            ),
          ],
        ),
      ),
    );
  }
}