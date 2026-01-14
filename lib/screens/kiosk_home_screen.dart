import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:local_auth/local_auth.dart'; // [MỚI] Thư viện vân tay
import '../services/api_client.dart'; // [MỚI] Gọi API
import 'attendance_screen.dart';
import 'login_screen.dart';
import 'camera_checkin_screen.dart';
import 'package:flutter_nfc_kit/flutter_nfc_kit.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

class KioskHomeScreen extends StatefulWidget {
  const KioskHomeScreen({super.key});

  @override
  State<KioskHomeScreen> createState() => _KioskHomeScreenState();
}

class _KioskHomeScreenState extends State<KioskHomeScreen> {

  // [CẤU HÌNH] Mặc định Cam trước (Selfie)
  MobileScannerController cameraController = MobileScannerController(
    facing: CameraFacing.front,
    torchEnabled: false,
  );
  // 1. Biến cho Đồng hồ
  String _timeString = "";
  String _dateString = "";
  late Timer _timer;

  // 2. Biến cho API và Vân tay
  final ApiClient _apiClient = ApiClient();
  final LocalAuthentication auth = LocalAuthentication();
  bool _isProcessing = false; // Để tránh bấm liên tục

  // 3. Danh sách nhân viên vừa check-in
  final List<Map<String, String>> _recentCheckIns = [];

  @override
  void initState() {
    super.initState();
    _timeString = _formatTime(DateTime.now());
    _dateString = _formatDate(DateTime.now());
    _timer = Timer.periodic(const Duration(seconds: 1), (Timer t) => _getTime());
  }

  @override
  void dispose() {
    _timer.cancel();
    cameraController.dispose();
    super.dispose();
  }

  void _getTime() {
    final DateTime now = DateTime.now();
    setState(() {
      _timeString = _formatTime(now);
      _dateString = _formatDate(now);
    });
  }

  String _formatTime(DateTime dateTime) => DateFormat('HH:mm:ss').format(dateTime);
  String _formatDate(DateTime dateTime) => DateFormat('EEEE, dd/MM/yyyy', 'vi_VN').format(dateTime);

  // --- [LOGIC MỚI] XỬ LÝ VÂN TAY THẬT ---
  Future<void> _handleFingerprint() async {
    if (_isProcessing) return;

    // 1. Hỏi Mã Nhân Viên trước (Vì máy điện thoại ko biết vân tay này là của NV nào)
    TextEditingController _codeController = TextEditingController();

    // [DEMO] Để tiện test, cậu có thể điền sẵn 1 mã nhân viên có thật trong DB vào đây
    // Ví dụ: _codeController.text = "NV005";

    await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text("Xác thực nhân viên"),
        content: TextField(
          controller: _codeController,
          decoration: const InputDecoration(
              labelText: "Nhập Mã Nhân Viên",
              hintText: "VD: NV005",
              border: OutlineInputBorder()
          ),
        ),
        actions: [
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text("Xác nhận"),
          )
        ],
      ),
    );

    if (_codeController.text.isEmpty) return; // Nếu không nhập thì thôi

    try {
      // 2. Quét vân tay (Để xác thực người thật)
      final bool didAuthenticate = await auth.authenticate(
        localizedReason: 'Xác thực vân tay để chấm công cho ${_codeController.text}',
        options: const AuthenticationOptions(stickyAuth: true),
      );

      if (didAuthenticate) {
        setState(() => _isProcessing = true);

        // 3. Gọi API KIOSK MỚI (Không cần Token)
        final response = await _apiClient.post('AttendanceApi/kiosk-checkin', {
          "employeeCode": _codeController.text.trim(), // Gửi mã NV vừa nhập
          "method": "Vân tay (Kiosk)"
        });

        if (mounted) {
          if (response.statusCode == 200) {
            final data = jsonDecode(response.body);

            // Cập nhật giao diện list bên dưới
            _addRecentCheckIn(data['employeeName'] ?? "Nhân viên", data['status'] ?? "Đúng giờ");

            _showSuccess(data['message']);
          } else {
            final error = jsonDecode(response.body);
            _showError(error['message'] ?? "Mã NV không tồn tại!");
          }
        }
      }
    } catch (e) {
      print("Lỗi: $e");
      _showError("Lỗi hệ thống: $e");
    } finally {
      if (mounted) setState(() => _isProcessing = false);
    }
  }

  // 2. Hàm Xử lý NFC (Mang từ file cũ sang và nâng cấp cho Kiosk)
  Future<void> _handleNFC() async {
    // Kiểm tra thiết bị
    var availability = await FlutterNfcKit.nfcAvailability;
    if (availability != NFCAvailability.available) {
      _showError("NFC chưa bật hoặc máy không hỗ trợ!");
      return;
    }

    // Hiện Dialog chờ quét (Giống code cũ)
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        title: const Row(children: [Icon(Icons.nfc, color: Colors.orange), SizedBox(width: 10), Text("Đang quét thẻ...")]),
        content: const Text("Vui lòng ốp thẻ vào mặt lưng điện thoại."),
        actions: [
          TextButton(
            onPressed: () async {
              await FlutterNfcKit.finish();
              Navigator.pop(ctx);
            },
            child: const Text("Hủy"),
          )
        ],
      ),
    );

    try {
      // Bắt đầu đọc thẻ
      var tag = await FlutterNfcKit.poll(
        timeout: const Duration(seconds: 10),
        iosMultipleTagMessage: "Đã tìm thấy nhiều thẻ!",
        iosAlertMessage: "Giữ yên thẻ để quét",
      );

      // Đọc xong -> Đóng Dialog
      await FlutterNfcKit.finish();
      if (mounted) Navigator.pop(context);

      print("Mã thẻ NFC: ${tag.id}"); // Log để kiểm tra

      // GỌI API KIOSK
      // Lưu ý: Gửi tag.id vào trường employeeCode để Server tìm
      final response = await _apiClient.post('AttendanceApi/kiosk-checkin', {
        "employeeCode": tag.id, // <--- Gửi mã thẻ để tìm User
        "method": "NFC (Kiosk)"
      });

      if (mounted) {
        if (response.statusCode == 200) {
          final data = jsonDecode(response.body);
          _addRecentCheckIn(data['employeeName'] ?? "Nhân viên", data['status'] ?? "Đúng giờ");
          _showSuccess(data['message']);
        } else {
          _showError("Thẻ không hợp lệ hoặc chưa đăng ký!");
        }
      }

    } catch (e) {
      await FlutterNfcKit.finish();
      if (mounted && Navigator.canPop(context)) Navigator.pop(context);
      if (!e.toString().contains("408")) { // Bỏ qua lỗi timeout
        _showError("Lỗi NFC: $e");
      }
    }
  }

  // --- [LOGIC MỚI] XỬ LÝ QUÉT QR VỚI CAMERA TRƯỚC ---
  void _handleQR() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => _QRScannerScreen(
          onDetect: (String code) async {
            // Gọi API check-in với mã QR
            try {
              setState(() => _isProcessing = true);

              final response = await _apiClient.post('AttendanceApi/kiosk-checkin', {
                "employeeCode": code,
                "method": "QR Code (Kiosk)"
              });

              if (mounted) {
                if (response.statusCode == 200) {
                  final data = jsonDecode(response.body);
                  _addRecentCheckIn(data['employeeName'] ?? "Nhân viên", data['status'] ?? "Đúng giờ");
                  _showSuccess(data['message']);
                  Navigator.pop(context); // Quay về màn hình chính
                } else {
                  final error = jsonDecode(response.body);
                  _showError(error['message'] ?? "Mã QR không hợp lệ!");
                }
              }
            } catch (e) {
              _showError("Lỗi hệ thống: $e");
            } finally {
              if (mounted) setState(() => _isProcessing = false);
            }
          },
        ),
      ),
    );
  }

  void _handleCamera() {
    Navigator.push(context, MaterialPageRoute(builder: (context) => const CameraCheckInScreen()));
  }

  void _goToAdminLogin() {
    Navigator.push(context, MaterialPageRoute(builder: (context) => const LoginScreen()));
  }

  // Helper cập nhật UI danh sách
  void _addRecentCheckIn(String name, String status) {
    setState(() {
      _recentCheckIns.insert(0, {
        "name": name,
        "time": _timeString,
        "status": status,
      });
      if (_recentCheckIns.length > 3) _recentCheckIns.removeLast();
    });
  }

  void _showSuccess(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text("✅ $msg"), backgroundColor: Colors.green, duration: const Duration(seconds: 2)));
  }

  void _showError(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text("❌ $msg"), backgroundColor: Colors.red));
  }

  @override
  Widget build(BuildContext context) {
    // GIAO DIỆN GIỮ NGUYÊN NHƯ CŨ, CHỈ GẮN HÀM _handleFingerprint MỚI VÀO NÚT
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            // HEADER
            Container(
              padding: const EdgeInsets.symmetric(vertical: 30, horizontal: 20),
              decoration: BoxDecoration(
                color: Colors.blue.shade800,
                borderRadius: const BorderRadius.only(bottomLeft: Radius.circular(30), bottomRight: Radius.circular(30)),
              ),
              child: Column(
                children: [
                  const Text("Điểm danh", style: TextStyle(color: Colors.white70, fontSize: 16, letterSpacing: 1.5)),
                  const SizedBox(height: 10),
                  Text(_timeString, style: const TextStyle(color: Colors.white, fontSize: 48, fontWeight: FontWeight.bold)),
                  Text(_dateString, style: const TextStyle(color: Colors.white, fontSize: 18)),
                ],
              ),
            ),
            const SizedBox(height: 30),
            if (_isProcessing)
              const Padding(padding: EdgeInsets.all(8.0), child: CircularProgressIndicator())
            else
              const Text("Vui lòng chọn hình thức chấm công:", style: TextStyle(fontSize: 16, color: Colors.grey)),
            const SizedBox(height: 20),

            // BODY: BUTTONS
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: GridView.count(
                  crossAxisCount: 2,
                  crossAxisSpacing: 15,
                  mainAxisSpacing: 15,
                  childAspectRatio: 1.1,
                  children: [
                    _buildKioskButton(icon: Icons.qr_code_scanner, label: "QUÉT MÃ QR", color: Colors.blue, onTap: _handleQR),
                    _buildKioskButton(icon: Icons.fingerprint, label: "VÂN TAY", color: Colors.purple, onTap: _handleFingerprint), // Gọi hàm thật
                    _buildKioskButton(icon: Icons.camera_alt, label: "CHỤP ẢNH", color: Colors.orange, onTap: _handleCamera),
                    _buildKioskButton(icon: Icons.nfc, label: "THẺ TỪ (NFC)", color: Colors.teal, onTap: _handleNFC ),
                  ],
                ),
              ),
            ),

            // FOOTER: LIST
            Container(
              padding: const EdgeInsets.all(20),
              color: Colors.white,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text("Vừa check-in:", style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                  const SizedBox(height: 10),
                  if (_recentCheckIns.isEmpty)
                    const Padding(padding: EdgeInsets.all(10.0), child: Center(child: Text("Chưa có lượt chấm công nào", style: TextStyle(color: Colors.grey))))
                  else
                    ..._recentCheckIns.map((item) => Card(
                      margin: const EdgeInsets.only(bottom: 8),
                      elevation: 2,
                      child: ListTile(
                        leading: const CircleAvatar(backgroundColor: Colors.green, child: Icon(Icons.check, color: Colors.white)),
                        title: Text(item['name']!, style: const TextStyle(fontWeight: FontWeight.bold)),
                        subtitle: Text("Lúc: ${item['time']}"),

                      ),
                    )),
                ],
              ),
            ),

            // Admin Login Button
            Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                onPressed: _goToAdminLogin,
                icon: const Icon(Icons.admin_panel_settings, size: 16, color: Colors.grey),
                label: const Text("Quản lý", style: TextStyle(color: Colors.grey, fontSize: 12)),
              ),
            )
          ],
        ),
      ),
    );
  }

  Widget _buildKioskButton({required IconData icon, required String label, required Color color, required VoidCallback onTap}) {
    return Material(
      color: color.withOpacity(0.1),
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.all(15),
              decoration: BoxDecoration(
                  color: Colors.white,
                  shape: BoxShape.circle,
                  boxShadow: [BoxShadow(color: color.withOpacity(0.3), blurRadius: 10, offset: const Offset(0, 5))]
              ),
              child: Icon(icon, size: 40, color: color),
            ),
            const SizedBox(height: 15),
            Text(label, style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: color.withOpacity(0.8))),
          ],
        ),
      ),
    );
  }
}

// --- [SCREEN MỚI] MÀN HÌNH QUÉT QR VỚI CAMERA TRƯỚC ---
class _QRScannerScreen extends StatefulWidget {
  final Function(String) onDetect;

  const _QRScannerScreen({required this.onDetect});

  @override
  State<_QRScannerScreen> createState() => _QRScannerScreenState();
}

class _QRScannerScreenState extends State<_QRScannerScreen> {
  MobileScannerController cameraController = MobileScannerController(
    facing: CameraFacing.front,
    torchEnabled: false,
  );

  bool _isProcessing = false;

  @override
  void dispose() {
    cameraController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text("Quét Mã QR"),
        backgroundColor: Colors.blue[800],
        actions: [
          // NÚT ĐỔI CAMERA
          IconButton(
            color: Colors.white,
            icon: ValueListenableBuilder(
              valueListenable: cameraController, // <--- Sửa ở đây
              builder: (context, state, child) {
                // Sửa cách lấy trạng thái camera (cameraDirection)
                return Icon(
                    state.cameraDirection == CameraFacing.front
                        ? Icons.camera_rear
                        : Icons.camera_front
                );
              },
            ),
            onPressed: () => cameraController.switchCamera(),
          ),
        ],
      ),
      body: Stack(
        children: [
          // MÀN HÌNH CAMERA
          MobileScanner(
            controller: cameraController,
            onDetect: (capture) async {
              if (_isProcessing) return;

              final List<Barcode> barcodes = capture.barcodes;
              for (final barcode in barcodes) {
                final String? code = barcode.rawValue;
                if (code != null && code.isNotEmpty) {
                  setState(() => _isProcessing = true);
                  cameraController.stop();

                  await widget.onDetect(code);

                  if (mounted) {
                    setState(() => _isProcessing = false);
                  }
                  break;
                }
              }
            },
          ),

          // KHUNG TRANG TRÍ (Overlay)
          Center(
            child: Container(
              width: 250,
              height: 250,
              decoration: BoxDecoration(
                border: Border.all(color: Colors.green, width: 4),
                borderRadius: BorderRadius.circular(20),
              ),
              child: const Align(
                alignment: Alignment.bottomCenter,
                child: Padding(
                  padding: EdgeInsets.all(8.0),
                  child: Text(
                    "Vui lòng đưa mã QR vào khung",
                    style: TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                      shadows: [Shadow(blurRadius: 10, color: Colors.black)],
                    ),
                  ),
                ),
              ),
            ),
          ),

          // Loading Indicator
          if (_isProcessing)
            Container(
              color: Colors.black54,
              child: const Center(
                child: CircularProgressIndicator(color: Colors.white),
              ),
            ),
        ],
      ),
    );
  }
}