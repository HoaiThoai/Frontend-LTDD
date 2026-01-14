import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_nfc_kit/flutter_nfc_kit.dart';
import '../services/api_client.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  final TextEditingController _nameController = TextEditingController();
  final ApiClient _apiClient = ApiClient();

  bool _isLoading = false;
  bool _isEditingName = false; // [MỚI] Chế độ sửa tên
  String _nfcStatus = "Đang tải dữ liệu...";

  @override
  void initState() {
    super.initState();
    // Vừa vào màn hình là gọi API lấy dữ liệu ngay
    _fetchUserProfile();
  }

  // 1. LẤY DỮ LIỆU TỪ SERVER ĐỔ VÀO GIAO DIỆN
  Future<void> _fetchUserProfile() async {
    try {
      final response = await _apiClient.get('UserApi/profile');
      print("Profile Response: ${response.body}"); // Debug xem server trả về gì

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        setState(() {
          // Điền tên lấy từ Database
          _nameController.text = data['fullName'] ?? data['FullName'] ?? "";

          // Kiểm tra xem có mã thẻ không
          String? nfcId = data['nfcTagId'] ?? data['NfcTagId'];
          if (nfcId != null && nfcId.isNotEmpty) {
            _nfcStatus = "Đã liên kết: $nfcId";
          } else {
            _nfcStatus = "Chưa liên kết thẻ";
          }
        });
      }
    } catch (e) {
      print("Lỗi tải profile: $e");
      setState(() => _nfcStatus = "Lỗi kết nối");
    }
  }

  // 2. CẬP NHẬT TÊN (Bấm nút Lưu mới chạy)
  Future<void> _updateName() async {
    if (_nameController.text.trim().isEmpty) return;

    setState(() => _isLoading = true);
    try {
      final response = await _apiClient.put('UserApi/update-name', {
        "fullName": _nameController.text.trim()
      });

      if (response.statusCode == 200) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text(" Đã lưu tên mới!")));
        setState(() {
          _isEditingName = false; // Tắt chế độ sửa
        });
      } else {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Lỗi Server")));
      }
    } catch (e) {
      print(e);
    } finally {
      setState(() => _isLoading = false);
    }
  }

  // 3. GÁN THẺ NFC
  Future<void> _linkNfcCard() async {
    var availability = await FlutterNfcKit.nfcAvailability;
    if (availability != NFCAvailability.available) {
      if(mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Máy không có NFC!")));
      return;
    }

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        title: const Text("Quét thẻ để liên kết"),
        content: const Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircularProgressIndicator(),
            SizedBox(height: 20),
            Text("Vui lòng ốp thẻ vào điện thoại...")
          ],
        ),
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
      var tag = await FlutterNfcKit.poll(timeout: const Duration(seconds: 10));
      await FlutterNfcKit.finish();
      if (mounted) Navigator.pop(context);

      // Gọi API Link
      setState(() => _isLoading = true);
      final response = await _apiClient.post('UserApi/link-nfc', {
        "nfcTagId": tag.id
      });

      if (mounted) {
        if (response.statusCode == 200) {
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text(" Đã gán thẻ thành công!"), backgroundColor: Colors.green));
          // Cập nhật giao diện ngay lập tức
          setState(() {
            _nfcStatus = "Đã liên kết: ${tag.id}";
          });
        } else {
          final data = jsonDecode(response.body);
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text("Lỗi: ${data['message']}")));
        }
      }
    } catch (e) {
      await FlutterNfcKit.finish();
      if(mounted && Navigator.canPop(context)) Navigator.pop(context);
    } finally {
      setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text("Hồ sơ cá nhân")),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Center(child: Icon(Icons.account_circle, size: 80, color: Colors.blue)),
            const SizedBox(height: 20),

            // === PHẦN TÊN (SỬA ĐƯỢC) ===
            const Text("Họ và Tên", style: TextStyle(fontWeight: FontWeight.bold)),
            const SizedBox(height: 5),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _nameController,
                    enabled: _isEditingName, // Chỉ cho nhập khi bấm nút Sửa
                    decoration: InputDecoration(
                      border: const OutlineInputBorder(),
                      contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 0),
                      filled: !_isEditingName, // Xám đi nếu không sửa
                      fillColor: Colors.grey.shade100,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                // Nút Chuyển đổi: Sửa <-> Lưu
                IconButton(
                  icon: Icon(_isEditingName ? Icons.save : Icons.edit),
                  color: _isEditingName ? Colors.green : Colors.blue,
                  iconSize: 30,
                  tooltip: _isEditingName ? "Lưu lại" : "Chỉnh sửa tên",
                  onPressed: () {
                    if (_isEditingName) {
                      _updateName(); // Đang sửa -> Bấm thì Lưu
                    } else {
                      setState(() => _isEditingName = true); // Đang xem -> Bấm thì cho Sửa
                    }
                  },
                )
              ],
            ),

            const SizedBox(height: 30),
            const Divider(),
            const SizedBox(height: 10),

            // === PHẦN THẺ NFC ===
            const Text("Thẻ", style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18)),
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(color: Colors.orange.shade50, borderRadius: BorderRadius.circular(10)),
              child: Row(
                children: [
                  const Icon(Icons.nfc, size: 40, color: Colors.orange),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text("Trạng thái:", style: TextStyle(color: Colors.grey)),
                        Text(_nfcStatus, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                      ],
                    ),
                  ),
                  ElevatedButton(
                    onPressed: _isLoading ? null : _linkNfcCard,
                    style: ElevatedButton.styleFrom(backgroundColor: Colors.orange, foregroundColor: Colors.white),
                    child: const Text("Gán thẻ"),
                  )
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}