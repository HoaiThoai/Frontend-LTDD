import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:qr_flutter/qr_flutter.dart';
import '../services/api_client.dart';

class AdminQrScreen extends StatefulWidget {
  const AdminQrScreen({super.key});

  @override
  State<AdminQrScreen> createState() => _AdminQrScreenState();
}

class _AdminQrScreenState extends State<AdminQrScreen> {
  final ApiClient _apiClient = ApiClient();
  List<dynamic> _users = [];
  String? _selectedUserId;
  String _selectedUserName = "";
  String _qrData = "";

  @override
  void initState() {
    super.initState();
    _fetchUsers();
  }

  Future<void> _fetchUsers() async {
    final response = await _apiClient.get('UserApi');
    if (response.statusCode == 200) {
      setState(() {
        _users = jsonDecode(response.body);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text("Cấp Mã QR Nhân Viên")),
      // [SỬA LỖI] 1. Thêm SingleChildScrollView để cuộn được nếu màn hình nhỏ
      body: SingleChildScrollView(
        child: Padding(
          padding: const EdgeInsets.all(16.0),
          child: Column(
            children: [
              // Dropdown chọn nhân viên
              DropdownButtonFormField<String>(
                decoration: const InputDecoration(
                  labelText: "Chọn nhân viên để cấp mã",
                  border: OutlineInputBorder(),
                  prefixIcon: Icon(Icons.person_search),
                ),
                isExpanded: true,
                value: _selectedUserId,
                items: _users.map<DropdownMenuItem<String>>((user) {
                  return DropdownMenuItem(
                    value: user['id'],
                    child: Text("${user['fullName']} (${user['userName']})", overflow: TextOverflow.ellipsis),
                  );
                }).toList(),
                onChanged: (val) {
                  var user = _users.firstWhere((u) => u['id'] == val);
                  setState(() {
                    _selectedUserId = val;
                    _selectedUserName = user['fullName'];
                    // Dữ liệu QR là ID nhân viên
                    _qrData = user['id'];
                  });
                },
              ),

              const SizedBox(height: 40),

              // Hiển thị Mã QR hoặc Thông báo chờ
              if (_qrData.isNotEmpty) ...[
                Text("Mã QR định danh cho:", style: const TextStyle(color: Colors.grey)),
                const SizedBox(height: 5),
                Text(_selectedUserName,
                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 20, color: Colors.blue)),

                const SizedBox(height: 20),

                // Widget QR Code
                Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                      color: Colors.white,
                      border: Border.all(color: Colors.blue, width: 5),
                      borderRadius: BorderRadius.circular(20),
                      boxShadow: [
                        BoxShadow(color: Colors.grey.withOpacity(0.5), blurRadius: 10, offset: const Offset(0, 5))
                      ]
                  ),
                  child: QrImageView(
                    data: _qrData,
                    version: QrVersions.auto,
                    size: 250.0,
                    backgroundColor: Colors.white,
                  ),
                ),

                const SizedBox(height: 30),

                const Card(
                  color: Colors.orangeAccent,
                  child: Padding(
                    padding: EdgeInsets.all(10),
                    child: Row(
                      children: [
                        Icon(Icons.warning_amber_rounded, color: Colors.white),
                        SizedBox(width: 10),
                        Expanded(
                          child: Text("Hãy chụp màn hình hoặc in mã này dán lên thẻ nhân viên.",
                              style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                        ),
                      ],
                    ),
                  ),
                ),
              ] else
              // [SỬA LỖI] 2. Thay Expanded bằng Container có chiều cao cố định
              // (Vì Expanded không được nằm trong SingleChildScrollView)
                Container(
                  height: 300,
                  alignment: Alignment.center,
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.qr_code_2, size: 100, color: Colors.grey.shade300),
                      const SizedBox(height: 20),
                      const Text("Vui lòng chọn nhân viên...",
                          style: TextStyle(fontSize: 18, color: Colors.grey)),
                    ],
                  ),
                ),

              // Khoảng trắng dưới cùng để lỡ có cuộn thì không bị che
              const SizedBox(height: 50),
            ],
          ),
        ),
      ),
    );
  }
}