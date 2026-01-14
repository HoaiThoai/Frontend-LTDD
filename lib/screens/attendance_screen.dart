import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart'; // Thư viện quét QR
import '../services/api_client.dart';

class AttendanceScreen extends StatefulWidget {
  const AttendanceScreen({super.key});

  @override
  State<AttendanceScreen> createState() => _AttendanceScreenState();
}

class _AttendanceScreenState extends State<AttendanceScreen> {
  final ApiClient _apiClient = ApiClient();
  bool _isProcessing = false; // Để tránh quét liên tục 1 lúc
  final MobileScannerController _cameraController = MobileScannerController();

  // Hàm xử lý khi quét được mã
  void _onDetect(BarcodeCapture capture) async {
    if (_isProcessing) return; // Nếu đang xử lý thì bỏ qua

    final List<Barcode> barcodes = capture.barcodes;
    for (final barcode in barcodes) {
      if (barcode.rawValue != null) {
        String code = barcode.rawValue!;

        // Dừng camera và xử lý
        setState(() => _isProcessing = true);

        // Gọi API Điểm danh
        await _submitCheckIn(code);

        break; // Chỉ xử lý mã đầu tiên tìm thấy
      }
    }
  }

  Future<void> _submitCheckIn(String qrCode) async {
    try {
      // API Mới yêu cầu body là JSON object
      final body = {
        "code": qrCode,
        "method": "QR Code"
      };

      final response = await _apiClient.post('AttendanceApi/checkin', body);

      if (!mounted) return;

      if (response.statusCode == 200) {
        // Thành công -> Hiện thông báo xanh
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text(" Điểm danh thành công!"), backgroundColor: Colors.green),
        );
        Navigator.pop(context); // Quay về trang chủ
      } else {
        // Thất bại -> Hiện lỗi đỏ
        final data = jsonDecode(response.body);
        _showErrorDialog(data['message'] ?? "Lỗi điểm danh");
      }
    } catch (e) {
      _showErrorDialog("Lỗi kết nối: $e");
    } finally {
      if (mounted) setState(() => _isProcessing = false);
    }
  }

  void _showErrorDialog(String message) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text("Thông báo"),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.pop(ctx);
              // Reset để quét lại
              setState(() => _isProcessing = false);
            },
            child: const Text("Thử lại"),
          )
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text("Quét QR để điểm danh")),
      body: Column(
        children: [
          Expanded(
            flex: 4,
            child: MobileScanner(
              controller: _cameraController,
              onDetect: _onDetect,
            ),
          ),
          Expanded(
            flex: 1,
            child: Container(
              alignment: Alignment.center,
              child: const Text(
                "Di chuyển camera vào mã QR",
                style: TextStyle(fontSize: 16, color: Colors.grey),
              ),
            ),
          )
        ],
      ),
    );
  }
}