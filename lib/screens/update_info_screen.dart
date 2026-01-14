import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../services/api_client.dart';
import 'admin_dashboard_screen.dart';

class UpdateInfoScreen extends StatefulWidget {
  final String currentName; // Tên lấy từ Google (để gợi ý)

  const UpdateInfoScreen({super.key, required this.currentName});

  @override
  State<UpdateInfoScreen> createState() => _UpdateInfoScreenState();
}

class _UpdateInfoScreenState extends State<UpdateInfoScreen> {
  final TextEditingController _nameController = TextEditingController();
  final ApiClient _apiClient = ApiClient();
  bool _isLoading = false;

  @override
  void initState() {
    super.initState();
    _nameController.text = widget.currentName; // Điền sẵn tên Google
  }

  Future<void> _updateProfile() async {
    // 1. Validate
    if (_nameController.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Vui lòng nhập tên!")));
      return;
    }

    setState(() => _isLoading = true);

    try {
      // 2. GỌI API PUT (Đã có sẵn trong ApiClient)
      final response = await _apiClient.put('UserApi/update-name', {
        "fullName": _nameController.text.trim()
      });

      if (response.statusCode == 200) {
        // 3. Cập nhật thành công -> Lưu cache -> Vào Home
        SharedPreferences prefs = await SharedPreferences.getInstance();
        await prefs.setString('user_fullname', _nameController.text.trim());

        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text(" Đã cập nhật tên!")));

        Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => const AdminDashboardScreen()));
      } else {
        // Lỗi từ server
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Lỗi Server: Không lưu được tên.")));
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
      appBar: AppBar(title: const Text("Cập nhật thông tin")),
      body: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          children: [
            const Icon(Icons.account_circle, size: 80, color: Colors.blue),
            const SizedBox(height: 20),
            const Text(
              "Chào mừng nhân viên mới!",
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 10),
            const Text(
              "Vui lòng nhập Họ tên đầy đủ để phục vụ chấm công.",
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.grey),
            ),
            const SizedBox(height: 30),
            TextField(
              controller: _nameController,
              decoration: const InputDecoration(
                labelText: "Họ và Tên",
                border: OutlineInputBorder(),
                prefixIcon: Icon(Icons.badge),
              ),
            ),
            const SizedBox(height: 30),
            SizedBox(
              width: double.infinity,
              height: 50,
              child: ElevatedButton(
                onPressed: _isLoading ? null : _updateProfile,
                child: _isLoading
                    ? const CircularProgressIndicator(color: Colors.white)
                    : const Text("HOÀN TẤT & VÀO APP", style: TextStyle(fontSize: 16)),
              ),
            )
          ],
        ),
      ),
    );
  }
}