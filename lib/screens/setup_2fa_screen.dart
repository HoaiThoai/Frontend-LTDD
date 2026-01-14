import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:flutter/services.dart'; // Để copy text
import '../services/api_client.dart';

class Setup2FAScreen extends StatefulWidget {
  const Setup2FAScreen({super.key});

  @override
  State<Setup2FAScreen> createState() => _Setup2FAScreenState();
}

class _Setup2FAScreenState extends State<Setup2FAScreen> {
  final ApiClient _apiClient = ApiClient();
  String? _qrUri;
  String? _secret;
  final _codeController = TextEditingController();
  bool _isLoading = false;

  @override
  void initState() {
    super.initState();
    _enable2FaInit();
  }

  Future<void> _enable2FaInit() async {
    // Gọi API lấy mã QR
    final response = await _apiClient.post('TwoFactorApi/enable', {});
    if (response.statusCode == 200) {
      final data = jsonDecode(response.body);
      setState(() {
        _qrUri = data['qrUri'];
        _secret = data['secret'];
      });
    }
  }

  Future<void> _confirm2Fa() async {
    if (_codeController.text.length != 6) return;
    setState(() => _isLoading = true);

    // Gửi mã confirm
    final response = await _apiClient.post('TwoFactorApi/confirm-enable', _codeController.text); // API nhận string body thì phải để ý content-type, tốt nhất gửi object hoặc chỉnh API nhận FromBody string
    // Lưu ý: Ở Code C# trên mình để [FromBody] string code -> Flutter phải gửi json encoded string: jsonEncode("123456")

    if (response.statusCode == 200) {
      if(mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text(" Đã bật 2FA thành công!")));
        Navigator.pop(context);
      }
    } else {
      if(mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Mã sai! Vui lòng thử lại")));
    }
    setState(() => _isLoading = false);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text("Cài đặt Google Auth")),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          children: [
            const Text("1. Cài ứng dụng Google Authenticator trên điện thoại."),
            const SizedBox(height: 10),
            const Text("2. Quét mã QR dưới đây hoặc nhập khóa thủ công."),
            const SizedBox(height: 20),

            if (_qrUri != null)
              QrImageView(data: _qrUri!, version: QrVersions.auto, size: 200),

            const SizedBox(height: 10),
            if (_secret != null)
              InkWell(
                onTap: () => Clipboard.setData(ClipboardData(text: _secret!)),
                child: Container(
                  padding: const EdgeInsets.all(10),
                  color: Colors.grey.shade200,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(_secret!, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                      const SizedBox(width: 10),
                      const Icon(Icons.copy, size: 20)
                    ],
                  ),
                ),
              ),

            const SizedBox(height: 30),
            const Text("3. Nhập 6 số hiện trên ứng dụng vào đây để xác nhận:"),
            const SizedBox(height: 10),
            TextField(
              controller: _codeController,
              keyboardType: TextInputType.number,
              maxLength: 6,
              textAlign: TextAlign.center,
              decoration: const InputDecoration(border: OutlineInputBorder(), hintText: "000000"),
            ),
            const SizedBox(height: 20),
            ElevatedButton(
                onPressed: _isLoading ? null : _confirm2Fa,
                child: const Text("KÍCH HOẠT")
            )
          ],
        ),
      ),
    );
  }
}