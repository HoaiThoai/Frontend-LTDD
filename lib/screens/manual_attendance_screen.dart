import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../services/api_client.dart';

class ManualAttendanceScreen extends StatefulWidget {
  const ManualAttendanceScreen({super.key});

  @override
  State<ManualAttendanceScreen> createState() => _ManualAttendanceScreenState();
}

class _ManualAttendanceScreenState extends State<ManualAttendanceScreen> {
  final ApiClient _apiClient = ApiClient();
  List<dynamic> _users = [];
  String? _selectedUserId;
  DateTime _selectedDate = DateTime.now();
  TimeOfDay _checkInTime = const TimeOfDay(hour: 7, minute: 30);
  TimeOfDay _checkOutTime = const TimeOfDay(hour: 17, minute: 0);
  bool _isLoading = false;

  @override
  void initState() {
    super.initState();
    _fetchUsers();
  }

  // Lấy danh sách nhân viên để chọn
  Future<void> _fetchUsers() async {
    final response = await _apiClient.get('UserApi'); // Dùng lại API lấy list user
    if (response.statusCode == 200) {
      setState(() {
        _users = jsonDecode(response.body);
        // Lọc bớt Admin ra nếu muốn, hoặc để hết
      });
    }
  }

  Future<void> _saveAttendance() async {
    if (_selectedUserId == null) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Vui lòng chọn nhân viên")));
      return;
    }

    setState(() => _isLoading = true);

    // Ghép Ngày + Giờ lại thành DateTime chuẩn ISO
    final checkInDateTime = DateTime(
        _selectedDate.year, _selectedDate.month, _selectedDate.day,
        _checkInTime.hour, _checkInTime.minute
    );

    final checkOutDateTime = DateTime(
        _selectedDate.year, _selectedDate.month, _selectedDate.day,
        _checkOutTime.hour, _checkOutTime.minute
    );

    try {
      final response = await _apiClient.post('AttendanceApi/manual', {
        "userId": _selectedUserId,
        "date": _selectedDate.toIso8601String(),
        "checkInTime": checkInDateTime.toIso8601String(),
        "checkOutTime": checkOutDateTime.toIso8601String()
      });

      if (response.statusCode == 200) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("✅ Đã chấm công thành công!")));
        Navigator.pop(context); // Quay về
      } else {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Lỗi lưu dữ liệu")));
      }
    } catch (e) {
      print(e);
    } finally {
      setState(() => _isLoading = false);
    }
  }

  // Hàm chọn giờ
  Future<void> _pickTime(bool isCheckIn) async {
    final picked = await showTimePicker(
        context: context,
        initialTime: isCheckIn ? _checkInTime : _checkOutTime
    );
    if (picked != null) {
      setState(() {
        if (isCheckIn) _checkInTime = picked;
        else _checkOutTime = picked;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text("Chấm công Thủ công")),
      body: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          children: [
            // 1. Chọn Nhân viên
            DropdownButtonFormField<String>(
              decoration: const InputDecoration(labelText: "Chọn Nhân viên", border: OutlineInputBorder()),
              value: _selectedUserId,
              items: _users.map((u) => DropdownMenuItem<String>(
                value: u['id'],
                child: Text("${u['fullName']} (${u['employeeCode'] ?? 'NV'})"),
              )).toList(),
              onChanged: (val) => setState(() => _selectedUserId = val),
            ),
            const SizedBox(height: 20),

            // 2. Chọn Ngày
            ListTile(
              tileColor: Colors.blue.shade50,
              title: Text("Ngày chấm: ${DateFormat('dd/MM/yyyy').format(_selectedDate)}"),
              trailing: const Icon(Icons.calendar_today),
              onTap: () async {
                final picked = await showDatePicker(
                    context: context,
                    initialDate: _selectedDate,
                    firstDate: DateTime(2020),
                    lastDate: DateTime.now()
                );
                if (picked != null) setState(() => _selectedDate = picked);
              },
            ),
            const SizedBox(height: 20),

            // 3. Chọn Giờ Vào / Ra
            Row(
              children: [
                Expanded(
                  child: InkWell(
                    onTap: () => _pickTime(true),
                    child: InputDecorator(
                      decoration: const InputDecoration(labelText: "Giờ Vào", border: OutlineInputBorder()),
                      child: Text(_checkInTime.format(context), style: const TextStyle(fontSize: 16)),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: InkWell(
                    onTap: () => _pickTime(false),
                    child: InputDecorator(
                      decoration: const InputDecoration(labelText: "Giờ Ra", border: OutlineInputBorder()),
                      child: Text(_checkOutTime.format(context), style: const TextStyle(fontSize: 16)),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 40),

            // 4. Nút Lưu
            SizedBox(
              width: double.infinity,
              height: 50,
              child: ElevatedButton(
                onPressed: _isLoading ? null : _saveAttendance,
                style: ElevatedButton.styleFrom(backgroundColor: Colors.blue, foregroundColor: Colors.white),
                child: _isLoading ? const CircularProgressIndicator(color: Colors.white) : const Text("LƯU CHẤM CÔNG"),
              ),
            )
          ],
        ),
      ),
    );
  }
}