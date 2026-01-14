import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../services/api_client.dart';
import 'admin_dashboard_screen.dart';

class OtpLoginScreen extends StatefulWidget {
  final String username;
  final String provider; // Biến nhận từ màn hình trước

  // Constructor chuẩn
  const OtpLoginScreen({
    super.key,
    required this.username,
    this.provider = "Google" // Mặc định là Google nếu không truyền
  });

  @override
  State<OtpLoginScreen> createState() => _OtpLoginScreenState();
}

class _OtpLoginScreenState extends State<OtpLoginScreen> {
  final _otpController = TextEditingController();
  final ApiClient _apiClient = ApiClient();
  bool _isLoading = false;

  Future<void> _verifyOtp() async {
    // 1. Validate đầu vào
    if (_otpController.text.length < 6) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Vui lòng nhập đủ 6 số!")));
      return;
    }

    setState(() => _isLoading = true);

    try {
      // 2. Gọi API (Lưu ý: Check lại Backend xem DTO dùng "code" hay "otp")
      // Ở đây mình dùng "otp" và gửi kèm "provider"
      final response = await _apiClient.post('UserApi/login-2fa', {
        "username": widget.username,
        "code": _otpController.text.trim(), // Gửi mã OTP
        "provider": widget.provider        // [QUAN TRỌNG] Gửi kèm provider
      });

      final data = jsonDecode(response.body);

      if (response.statusCode == 200) {
        // 3. Đăng nhập thành công
        String token = data['token'];
        String role = data['role'] ?? "Employee";

        SharedPreferences prefs = await SharedPreferences.getInstance();
        await prefs.setString('jwt_token', token);
        await prefs.setString('user_role', role);

        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text(" Xác thực thành công!")));
          // Xóa hết các màn hình cũ (Login/Intro) để user không back lại được
          Navigator.pushAndRemoveUntil(
              context,
              MaterialPageRoute(builder: (ctx) => const AdminDashboardScreen()),
                  (route) => false
          );
        }
      } else {
        // Lỗi từ server
        if(mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(data['message'] ?? "Mã OTP không đúng")));
      }
    } catch (e) {
      print(e);
      if(mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Lỗi kết nối Server")));
    } finally {
      if(mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text("Xác thực 2 bước")),
      body: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.lock_clock, size: 80, color: Colors.blue.shade700),
            const SizedBox(height: 20),
            Text(
                "Nhập mã 6 số từ ứng dụng\n${widget.provider} Authenticator",
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 16)
            ),
            const SizedBox(height: 30),

            TextField(
              controller: _otpController,
              keyboardType: TextInputType.number,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 24, letterSpacing: 10, fontWeight: FontWeight.bold),
              maxLength: 6,
              decoration: const InputDecoration(
                  border: OutlineInputBorder(),
                  counterText: "",
                  hintText: "000000"
              ),
            ),
            const SizedBox(height: 30),

            SizedBox(
                width: double.infinity,
                height: 50,
                child: ElevatedButton(
                    onPressed: _isLoading ? null : _verifyOtp,
                    child: _isLoading
                        ? const CircularProgressIndicator(color: Colors.white)
                        : const Text("XÁC NHẬN", style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold))
                )
            )
          ],
        ),
      ),
    );
  }
}