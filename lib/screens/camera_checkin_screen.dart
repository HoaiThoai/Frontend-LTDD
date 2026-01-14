import 'dart:convert';
import 'dart:io';
import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http; // Import để gửi request
import '../services/api_client.dart'; // Để lấy baseUrl
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:gal/gal.dart';

class CameraCheckInScreen extends StatefulWidget {
  const CameraCheckInScreen({super.key});

  @override
  State<CameraCheckInScreen> createState() => _CameraCheckInScreenState();
}

class _CameraCheckInScreenState extends State<CameraCheckInScreen> {
  // 1. Quản lý trạng thái nhập liệu
  final TextEditingController _codeController = TextEditingController();
  bool _isCodeEntered = false;

  // 2. Quản lý Camera
  CameraController? _cameraController;
  List<CameraDescription>? _cameras;
  bool _isCameraInitialized = false;
  bool _isSending = false;

  final ApiClient _apiClient = ApiClient(); // Dùng để gọi API thường nếu cần

  @override
  void dispose() {
    _cameraController?.dispose();
    _codeController.dispose();
    super.dispose();
  }

  // Khởi động Camera
  Future<void> _initCamera() async {
    try {
      _cameras = await availableCameras();
      if (_cameras != null && _cameras!.isNotEmpty) {
        final frontCamera = _cameras!.firstWhere(
                (camera) => camera.lensDirection == CameraLensDirection.front,
            orElse: () => _cameras!.first);

        _cameraController = CameraController(
          frontCamera,
          ResolutionPreset.medium,
          enableAudio: false,
        );

        await _cameraController!.initialize();
        if (mounted) {
          setState(() {
            _isCameraInitialized = true;
          });
        }
      } else {
        _showError("Không tìm thấy camera!");
      }
    } catch (e) {
      _showError("Lỗi cam: $e");
    }
  }

  // Chụp -> Lưu Thư Viện -> Gửi Server
  Future<void> _takePictureAndCheckIn() async {
    if (!_cameraController!.value.isInitialized || _isSending) return;

    setState(() => _isSending = true);

    try {
      // 1. Chụp ảnh
      final XFile imageFile = await _cameraController!.takePicture();

      // 2. [MỚI] Lưu vào Thư viện điện thoại
      try {
        await Gal.putImage(imageFile.path, album: "DiemDanhApp");
        print("Đã lưu ảnh vào Album DiemDanhApp");
      } catch (e) {
        print("Lỗi lưu ảnh: $e");
      }

      // 3. Gửi API (Dùng API Kiosk thường cho nhanh, vì Backend chưa nhận file ảnh thật)
      // Nếu Backend đã có API nhận file thì dùng _uploadImage bên dưới.
      // Nhưng theo kịch bản "Check bằng cơm", ta chỉ cần gửi tín hiệu check-in thôi.

      await _simpleCheckIn();

    } catch (e) {
      _showError("Lỗi chụp: $e");
      setState(() => _isSending = false);
    }
  }

  // Hàm check-in đơn giản (Chỉ gửi mã + method, ảnh đã lưu ở máy admin)
  Future<void> _simpleCheckIn() async {
    try {
      final response = await _apiClient.post(
        'AttendanceApi/kiosk-checkin',
        {
          "employeeCode": _codeController.text.trim(),
          "method": "Camera"
        },
          customHeaders: {
            "x-kiosk-secret": "BiMat_KhongThe_BatMi_2026"
          }
      );

      if (mounted) {
        if (response.statusCode == 200) {
          final data = jsonDecode(response.body);
          _showSuccess("📸 ${data['message']}");

          // Đợi 2s rồi thoát
          await Future.delayed(const Duration(seconds: 2));
          if (mounted) Navigator.pop(context);
        } else {
          final error = jsonDecode(response.body);
          _showError(error['message'] ?? "Lỗi server");
          setState(() => _isSending = false);
        }
      }
    } catch (e) {
      _showError("Lỗi kết nối: $e");
      setState(() => _isSending = false);
    }
  }

  // (Optional) Hàm upload ảnh thật nếu Backend hỗ trợ Multipart
  /*
  Future<void> _uploadImage(File image) async {
      // ... Code upload cũ ...
  }
  */

  void _showError(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text("❌ $msg"), backgroundColor: Colors.red));
  }

  void _showSuccess(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text("✅ $msg"), backgroundColor: Colors.green));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text("Chụp ảnh chấm công")),
      body: !_isCodeEntered
          ? _buildInputStep()
          : _buildCameraStep(),
    );
  }

  Widget _buildInputStep() {
    return Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(Icons.camera_front, size: 80, color: Colors.blue),
          const SizedBox(height: 20),
          const Text("Nhập Mã Nhân Viên để chụp ảnh", style: TextStyle(fontSize: 16)),
          const SizedBox(height: 20),
          TextField(
            controller: _codeController,
            decoration: const InputDecoration(
                labelText: "Mã NV / Quét QR",
                hintText: "VD: NV001",
                border: OutlineInputBorder(),
                prefixIcon: Icon(Icons.person)
            ),
          ),
          const SizedBox(height: 30),
          SizedBox(
            width: double.infinity,
            height: 50,
            child: ElevatedButton(
              onPressed: () {
                if (_codeController.text.trim().isNotEmpty) {
                  setState(() => _isCodeEntered = true);
                  _initCamera();
                } else {
                  _showError("Vui lòng nhập mã!");
                }
              },
              child: const Text("Mở Camera"),
            ),
          )
        ],
      ),
    );
  }

  Widget _buildCameraStep() {
    if (!_isCameraInitialized || _cameraController == null) {
      return const Center(child: CircularProgressIndicator());
    }

    return Column(
      children: [
        Expanded(
          child: Container(
            margin: const EdgeInsets.all(10),
            decoration: BoxDecoration(
                border: Border.all(color: Colors.orange, width: 3),
                borderRadius: BorderRadius.circular(10)
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(7),
              child: CameraPreview(_cameraController!),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            children: [
              Text("Đang chụp cho: ${_codeController.text}", style: const TextStyle(fontWeight: FontWeight.bold)),
              const SizedBox(height: 10),
              SizedBox(
                width: double.infinity,
                height: 60,
                child: ElevatedButton.icon(
                  onPressed: _isSending ? null : _takePictureAndCheckIn,
                  style: ElevatedButton.styleFrom(backgroundColor: Colors.blue),
                  icon: _isSending
                      ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(color: Colors.white))
                      : const Icon(Icons.camera),
                  label: Text(_isSending ? "Đang xử lý..." : "CHỤP ẢNH & LƯU"),
                ),
              ),
              const SizedBox(height: 10),
              const Text("Ảnh sẽ được lưu vào máy này để đối chiếu", style: TextStyle(fontSize: 12, color: Colors.grey, fontStyle: FontStyle.italic)),
            ],
          ),
        )
      ],
    );
  }
}