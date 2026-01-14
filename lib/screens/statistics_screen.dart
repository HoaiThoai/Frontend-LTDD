import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:intl/intl.dart'; // Cần thêm intl vào pubspec.yaml nếu chưa có, ko thì dùng chuỗi thường cũng đc
import '../services/api_client.dart';

class StatisticsScreen extends StatefulWidget {
  const StatisticsScreen({super.key});

  @override
  State<StatisticsScreen> createState() => _StatisticsScreenState();
}

class _StatisticsScreenState extends State<StatisticsScreen> {
  final ApiClient _apiClient = ApiClient();
  List<dynamic> _reportData = [];
  Set<String> _selectedUserIds = {};

  String _timeFilter = "Tháng này"; // Mặc định
  DateTime _fromDate = DateTime.now();
  DateTime _toDate = DateTime.now();

  bool _isLoading = false;
  bool _isSending = false;
  String _myRole = "Employee";
  String _myId = "";

  @override
  void initState() {
    super.initState();
    _loadMyInfo();
    _calculateDateRange(); // Tính ngày mặc định
  }

  // Lấy Role và ID của bản thân để phân quyền
  Future<void> _loadMyInfo() async {
    SharedPreferences prefs = await SharedPreferences.getInstance();
    String? token = prefs.getString('jwt_token');
    // Decode token để lấy ID (hoặc gọi API profile), ở đây mình giả định lấy từ cache role
    setState(() {
      _myRole = prefs.getString('user_role') ?? "Employee";
      // ID thì nên lưu lúc login, nếu chưa lưu thì tạm thời check theo logic khác
      // Tốt nhất lúc Login xong lưu luôn prefs.setString('user_id', ...)
      // Ở đây mình tạm bỏ qua check ID bản thân nếu cậu chưa lưu,
      // hoặc cậu tự né bản thân ra lúc chọn.
    });
    // Gọi load dữ liệu sau khi có Role
    _fetchStats();
  }

  // Tính toán ngày bắt đầu/kết thúc dựa trên Dropdown
  void _calculateDateRange() {
    DateTime now = DateTime.now();
    if (_timeFilter == "Tuần này") {
      // Thứ 2 đầu tuần
      _fromDate = now.subtract(Duration(days: now.weekday - 1));
      _toDate = now;
    } else if (_timeFilter == "Tháng này") {
      _fromDate = DateTime(now.year, now.month, 1);
      _toDate = now;
    } else if (_timeFilter == "Quý này") {
      int quarter = (now.month - 1) ~/ 3 + 1;
      _fromDate = DateTime(now.year, (quarter - 1) * 3 + 1, 1);
      _toDate = now;
    } else if (_timeFilter == "Năm nay") {
      _fromDate = DateTime(now.year, 1, 1);
      _toDate = now;
    }
  }

  // Gọi API lấy số liệu
  Future<void> _fetchStats() async {
    setState(() {
      _isLoading = true;
      _selectedUserIds.clear(); // Reset chọn khi đổi ngày
    });

    try {
      // Format ngày gửi lên API: yyyy-MM-dd
      String from = "${_fromDate.year}-${_fromDate.month}-${_fromDate.day}";
      String to = "${_toDate.year}-${_toDate.month}-${_toDate.day}";

      final response = await _apiClient.get('Report/stats?fromDate=$from&toDate=$to');

      if (response.statusCode == 200) {
        setState(() {
          _reportData = jsonDecode(response.body);
        });
      }
    } catch (e) {
      print(e);
    } finally {
      setState(() => _isLoading = false);
    }
  }

  // Hàm Gửi Báo Cáo (Bulk Action)
  Future<void> _sendReports() async {
    if (_selectedUserIds.isEmpty) return;

    setState(() => _isSending = true);
    int successCount = 0;

    for (String userId in _selectedUserIds) {
      try {
        await _apiClient.post('Report/send-real-report', {
          "userId": userId,
          "fromDate": _fromDate.toIso8601String(),
          "toDate": _toDate.toIso8601String()
        });
        successCount++;
      } catch (e) {
        print("Lỗi gửi cho $userId: $e");
      }
    }

    setState(() => _isSending = false);
    if(mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text("✅ Đã gửi thành công $successCount báo cáo!"))
      );
      setState(() => _selectedUserIds.clear());
    }
  }

  // Logic kiểm tra xem có được chọn user này không
  bool _canSelectUser(dynamic user) {
    String targetRole = user['role'] ?? "Employee";

    // 1. Không gửi cho chính mình (Logic tạm: check email)
    // Nếu có ID thì check ID chuẩn hơn

    // 2. Admin: Gửi được hết (trừ chính mình - xử lý sau)
    if (_myRole == "Admin") return true;

    // 3. Manager:
    if (_myRole == "Manager") {
      // Không được gửi cho Admin
      if (targetRole == "Admin") return false;
      // Không được gửi cho Manager khác
      if (targetRole == "Manager") return false;
      // Chỉ được gửi cho Employee
      return true;
    }

    return false; // Employee không vào được màn hình này rồi
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text("Báo cáo & Thống kê")),
      body: Column(
        children: [
          // 1. KHUNG BỘ LỌC
          Container(
            padding: const EdgeInsets.all(16),
            color: Colors.blue.shade50,
            child: Row(
              children: [
                const Text("Thời gian: ", style: TextStyle(fontWeight: FontWeight.bold)),
                const SizedBox(width: 10),
                DropdownButton<String>(
                  value: _timeFilter,
                  items: ["Tuần này", "Tháng này", "Quý này", "Năm nay"]
                      .map((e) => DropdownMenuItem(value: e, child: Text(e))).toList(),
                  onChanged: (val) {
                    setState(() {
                      _timeFilter = val!;
                      _calculateDateRange();
                    });
                    _fetchStats(); // Load lại dữ liệu
                  },
                ),
              ],
            ),
          ),

          // 2. DANH SÁCH NHÂN VIÊN
          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator())
                : ListView.builder(
              itemCount: _reportData.length,
              itemBuilder: (ctx, i) {
                final user = _reportData[i];
                bool canSelect = _canSelectUser(user);
                bool isSelected = _selectedUserIds.contains(user['userId']);

                return Card(
                  margin: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  child: ListTile(
                    leading: CircleAvatar(
                      backgroundColor: user['lateDays'] > 0 ? Colors.red.shade100 : Colors.green.shade100,
                      child: Text(user['lateDays'].toString(),
                          style: TextStyle(color: user['lateDays'] > 0 ? Colors.red : Colors.green, fontWeight: FontWeight.bold)
                      ),
                    ),
                    title: Text(user['fullName'] ?? "No Name"),
                    subtitle: Text("${user['role']} • Đi làm: ${user['totalDays']} ngày"),
                    trailing: canSelect
                        ? Checkbox(
                      value: isSelected,
                      onChanged: (val) {
                        setState(() {
                          if (val == true) {
                            _selectedUserIds.add(user['userId']);
                          } else {
                            _selectedUserIds.remove(user['userId']);
                          }
                        });
                      },
                    )
                        : const Icon(Icons.block, color: Colors.grey), // Manager thấy Admin bị khóa
                  ),
                );
              },
            ),
          ),

          // 3. THANH CÔNG CỤ DƯỚI CÙNG
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
                color: Colors.white,
                boxShadow: [BoxShadow(color: Colors.black12, blurRadius: 5, offset: const Offset(0, -2))]
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text("Đã chọn: ${_selectedUserIds.length}", style: const TextStyle(fontWeight: FontWeight.bold)),
                Row(
                  children: [
                    // Nút Chọn tất cả (Thông minh)
                    TextButton(
                      onPressed: () {
                        setState(() {
                          // Nếu đang chọn hết thì bỏ chọn
                          if (_selectedUserIds.length > 0) {
                            _selectedUserIds.clear();
                          } else {
                            // Chọn tất cả những người ĐƯỢC PHÉP
                            for (var u in _reportData) {
                              if (_canSelectUser(u)) _selectedUserIds.add(u['userId']);
                            }
                          }
                        });
                      },
                      child: Text(_selectedUserIds.isEmpty ? "Chọn tất cả" : "Bỏ chọn"),
                    ),
                    const SizedBox(width: 10),
                    // Nút Gửi
                    ElevatedButton.icon(
                      onPressed: (_selectedUserIds.isEmpty || _isSending) ? null : _sendReports,
                      style: ElevatedButton.styleFrom(backgroundColor: Colors.blue, foregroundColor: Colors.white),
                      icon: _isSending
                          ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                          : const Icon(Icons.send),
                      label: Text(_isSending ? "Đang gửi..." : "Gửi Báo Cáo"),
                    )
                  ],
                )
              ],
            ),
          )
        ],
      ),
    );
  }
}