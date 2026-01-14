import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../services/api_client.dart';
import 'register_screen.dart';
import 'admin_dashboard_screen.dart';
import 'otp_login_screen.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'update_info_screen.dart';
import 'package:flutter_nfc_kit/flutter_nfc_kit.dart';


class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final TextEditingController _userController = TextEditingController();
  final TextEditingController _passController = TextEditingController();
  final ApiClient _apiClient = ApiClient();
  bool _isLoading = false;

  // [MỚI] Khai báo Google Sign In
  final GoogleSignIn _googleSignIn = GoogleSignIn(
    scopes: ['email'],
  );

  // [MỚI] Hàm xử lý Đăng nhập Google
  Future<void> _handleGoogleSignIn() async {
    try {
      setState(() => _isLoading = true);

      // 1. Sign out để luôn chọn tài khoản mới
      await _googleSignIn.signOut();

      // 2. Hiện popup chọn
      final GoogleSignInAccount? googleUser = await _googleSignIn.signIn();

      if (googleUser == null) {
        setState(() => _isLoading = false);
        return;
      }

      // 3. Lấy Token
      final GoogleSignInAuthentication googleAuth = await googleUser.authentication;
      String? idToken = googleAuth.idToken;

      if (idToken != null) {
        // 4. Gọi Backend
        final response = await _apiClient.post('UserApi/google-login', {
          "idToken": idToken
        });

        final data = jsonDecode(response.body);

        if (response.statusCode == 200) {
          // 5. Lưu Token
          String token = data['token'];
          String role = data['role'] ?? "Employee";
          // [QUAN TRỌNG] Lấy cờ user mới
          bool isNewUser = (data['isNewUser'] == true) || (data['IsNewUser'] == true);

          SharedPreferences prefs = await SharedPreferences.getInstance();
          await prefs.setString('jwt_token', token);
          await prefs.setString('user_role', role);

          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text(" Đăng nhập thành công!")));
            Navigator.pushReplacement(context, MaterialPageRoute(
                builder: (context) => const AdminDashboardScreen()
            ));

            // 6. ĐIỀU HƯỚNG DỰA TRÊN CỜ

          }
        } else {
          String msg = data['message'] ?? "Lỗi đăng nhập Google";
          if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
        }
      }
    } catch (error) {
      print("Google Error: $error");
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text("Lỗi: $error")));
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  // Hàm xử lý Đăng nhập thường (Username/Pass)
  Future<void> _login() async {
    if (_userController.text.isEmpty || _passController.text.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Vui lòng nhập đầy đủ!")));
      return;
    }

    setState(() => _isLoading = true);

    try {
      final response = await _apiClient.post('UserApi/login', {
        "username": _userController.text,
        "password": _passController.text
      });

      // Decode data trước để check status
      final data = jsonDecode(response.body);

      if (response.statusCode == 200) {

        // [MỚI] KIỂM TRA 2FA TRƯỚC
        if (data['status'] == '2FA_REQUIRED') {
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Vui lòng nhập mã xác thực 2 bước")));
            Navigator.push(context, MaterialPageRoute(builder: (context) => OtpLoginScreen(username: _userController.text)));
          }
          return;
        }

        // --- ĐOẠN CẦN SỬA Ở ĐÂY ---
        String token = data['token'];
        String role = data['role'] ?? "Employee";

        // [MỚI] Lấy thêm thông tin từ Server trả về
        String username = data['username'] ?? "";
        String fullName = data['fullName'] ?? "";
        int deptId = data['departmentId'] ?? 0; // Nếu null thì gán là 0

        SharedPreferences prefs = await SharedPreferences.getInstance();
        await prefs.setString('jwt_token', token);
        await prefs.setString('user_role', role);

        // [MỚI] Lưu các thông tin quan trọng này vào máy
        await prefs.setString('user_username', username);
        await prefs.setString('user_fullname', fullName);
        await prefs.setInt('user_department_id', deptId); // <--- QUAN TRỌNG NHẤT ĐỂ CHECK QUYỀN LƯƠNG

        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Đăng nhập thành công!")));
          Navigator.pushReplacement(context, MaterialPageRoute(builder: (context) => const AdminDashboardScreen()));
        }
      } else {
        // [QUAN TRỌNG] Phải có eo-xờ (else) để báo lỗi nếu sai pass
        String message = data['message'] ?? "Đăng nhập thất bại!";
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
      }

    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text("Lỗi kết nối: $e")));
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  // Hàm đăng nhập bằng NFC
  Future<void> _nfcLogin() async {
    // Check NFC
    var availability = await FlutterNfcKit.nfcAvailability;
    if (availability != NFCAvailability.available) {
      if(mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Máy không có NFC!")));
      return;
    }

    // Dialog chờ
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        title: const Text("Đăng nhập bằng thẻ"),
        content: const Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.nfc, size: 50, color: Colors.blue),
            SizedBox(height: 20),
            Text("Ốp thẻ vào mặt lưng để đăng nhập...")
          ],
        ),
        actions: [
          TextButton(onPressed: () async {
            await FlutterNfcKit.finish();
            Navigator.pop(ctx);
          }, child: const Text("Hủy"))
        ],
      ),
    );

    try {
      // Đọc thẻ
      var tag = await FlutterNfcKit.poll(timeout: const Duration(seconds: 10));
      await FlutterNfcKit.finish();
      if (mounted) Navigator.pop(context); // Tắt dialog chờ

      // Gọi API Login NFC
      setState(() => _isLoading = true);

      final response = await _apiClient.post('UserApi/nfc-login', {
        "nfcTagId": tag.id
      });

      final data = jsonDecode(response.body);

      if (response.statusCode == 200) {

        // === [LOGIC MỚI] CHECK 2FA CHO ADMIN ===
        if (data['requiresTwoFactor'] == true) {
          String username = data['username'];

          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text(" Admin cần xác thực OTP!")));

            // Chuyển sang màn hình nhập mã Google Authenticator
            Navigator.push(context, MaterialPageRoute(
                builder: (context) => OtpLoginScreen(username: username, provider: "Google")
            ));
          }
          return; // Dừng hàm tại đây, không lưu token
        }
        // =======================================

        // Login thành công (User thường) -> Lưu token -> Vào Home
        String token = data['token'];
        String role = data['role'] ?? "Employee";

        SharedPreferences prefs = await SharedPreferences.getInstance();
        await prefs.setString('jwt_token', token);
        await prefs.setString('user_role', role);

        if(mounted) {
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text(" Đăng nhập bằng thẻ thành công!")));
          Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => const AdminDashboardScreen()));
        }
      } else {
        if(mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(data['message'] ?? "Thẻ chưa đăng ký!")));
      }

    } catch (e) {
      await FlutterNfcKit.finish();
      if(mounted && Navigator.canPop(context)) Navigator.pop(context);
      if (!e.toString().contains("408")) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text("Lỗi: $e")));
      }
    } finally {
      setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.fingerprint, size: 80, color: Colors.blue), // Icon điểm danh
              const SizedBox(height: 20),
              const Text("ĐIỂM DANH", style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold)),
              const SizedBox(height: 40),

              TextField(
                controller: _userController,
                decoration: const InputDecoration(labelText: "Tài khoản", border: OutlineInputBorder(), prefixIcon: Icon(Icons.person)),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: _passController,
                obscureText: true,
                decoration: const InputDecoration(labelText: "Mật khẩu", border: OutlineInputBorder(), prefixIcon: Icon(Icons.lock)),
              ),
              const SizedBox(height: 24),

              // Nút Đăng nhập thường
              SizedBox(
                width: double.infinity,
                height: 50,
                child: ElevatedButton(
                  onPressed: _isLoading ? null : _login,
                  child: _isLoading ? const CircularProgressIndicator() : const Text("ĐĂNG NHẬP", style: TextStyle(fontSize: 16)),
                ),
              ),

              const SizedBox(height: 16),

              // [MỚI] Nút Đăng nhập Google
              OutlinedButton.icon(
                onPressed: _isLoading ? null : _handleGoogleSignIn,
                icon: const Icon(Icons.g_mobiledata, color: Colors.red, size: 30),
                label: const Text("Đăng nhập bằng Google", style: TextStyle(color: Colors.red, fontWeight: FontWeight.bold)),
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(double.infinity, 50),
                  side: const BorderSide(color: Colors.red),
                ),
              ),

              const SizedBox(height: 16),

              SizedBox(
                width: double.infinity, // Full chiều ngang
                height: 50, // Chiều cao bằng các nút khác
                child: OutlinedButton.icon(
                  onPressed: _isLoading ? null : _nfcLogin,
                  icon: const Icon(Icons.nfc, color: Colors.orange),
                  label: const Text(
                      "Đăng nhập bằng Thẻ", // Đổi tên cho ngắn gọn
                      style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.orange)
                  ),
                  style: OutlinedButton.styleFrom(
                    side: const BorderSide(color: Colors.orange, width: 2), // Viền dày hơn tí cho nổi
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(30)), // Bo tròn giống nút Google
                  ),
                ),
              ),

              TextButton(
                onPressed: () {
                  Navigator.push(context, MaterialPageRoute(builder: (context) => const RegisterScreen()));
                },
                child: const Text("Chưa có tài khoản? Đăng ký ngay"),
              )
            ],
          ),
        ),
      ),
    );
  }
}