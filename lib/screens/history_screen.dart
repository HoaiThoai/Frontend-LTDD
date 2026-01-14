import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../services/api_client.dart';

class HistoryScreen extends StatefulWidget {
  const HistoryScreen({super.key});

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> with SingleTickerProviderStateMixin {
  final ApiClient _apiClient = ApiClient();
  List<dynamic> _records = [];
  bool _isLoading = true;
  String _role = "Employee";

  // Bộ lọc thời gian
  int _selectedMonth = DateTime.now().month;
  int _selectedYear = DateTime.now().year;

  // Controller cho Tab
  late TabController _tabController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    SharedPreferences prefs = await SharedPreferences.getInstance();
    setState(() => _role = prefs.getString('user_role') ?? "Employee");

    try {
      String endpoint = (_role == 'Admin' || _role == 'Manager')
          ? 'AttendanceApi/all-history?month=$_selectedMonth&year=$_selectedYear'
          : 'AttendanceApi/my-history?month=$_selectedMonth&year=$_selectedYear';

      final response = await _apiClient.get(endpoint);

      if (response.statusCode == 200) {
        setState(() => _records = jsonDecode(response.body));
      }
    } catch (e) {
      print("Lỗi: $e");
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  // [MỚI] Hàm xử lý TỪ CHỐI (Check bằng cơm)
  Future<void> _rejectCheckIn(int id, String name) async {
    // 1. Hỏi xác nhận
    bool? confirm = await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text("Xác nhận TỪ CHỐI?"),
        content: Text("Bạn xác nhận ảnh chụp của $name không hợp lệ?\nTrạng thái sẽ chuyển thành 'Từ chối' và tính là Vắng."),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text("Hủy")),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text("TỪ CHỐI", style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );

    if (confirm != true) return;

    // 2. Gọi API Reject
    try {
      setState(() => _isLoading = true);
      // Gọi API reject (nhớ là backend phải có API này rồi nha)
      final response = await _apiClient.post('AttendanceApi/reject/$id', {});

      if (response.statusCode == 200) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Đã từ chối thành công!"), backgroundColor: Colors.orange));
        _loadData(); // Load lại để cập nhật giao diện
      } else {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Lỗi: Không thể từ chối!")));
      }
    } catch (e) {
      print(e);
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    // Lọc danh sách riêng cho Tab "Camera"
    final cameraRecords = _records.where((r) => r['method'].toString().contains('Camera')).toList();

    return Scaffold(
      appBar: AppBar(
        title: const Text("Theo dõi Điểm danh"),
        bottom: TabBar(
          controller: _tabController,
          tabs: const [
            Tab(text: "Tất cả"),
            Tab(text: "Ảnh chụp (Camera)"),
          ],
        ),
      ),
      body: Column(
        children: [
          // BỘ LỌC (Dùng chung)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            color: Colors.grey.shade100,
            child: Row(
              children: [
                const Icon(Icons.filter_list, color: Colors.blue),
                const SizedBox(width: 10),
                DropdownButton<int>(
                  value: _selectedMonth,
                  underline: const SizedBox(),
                  items: List.generate(12, (i) => DropdownMenuItem(value: i + 1, child: Text("Tháng ${i + 1}"))),
                  onChanged: (v) { setState(() => _selectedMonth = v!); _loadData(); },
                ),
                const SizedBox(width: 20),
                DropdownButton<int>(
                  value: _selectedYear,
                  underline: const SizedBox(),
                  items: [2024, 2025, 2026].map((y) => DropdownMenuItem(value: y, child: Text("$y"))).toList(),
                  onChanged: (v) { setState(() => _selectedYear = v!); _loadData(); },
                ),
              ],
            ),
          ),

          // NỘI DUNG TAB
          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator())
                : TabBarView(
              controller: _tabController,
              children: [
                // TAB 1: TẤT CẢ
                _buildList(_records),

                // TAB 2: CHỈ CAMERA (Để Admin dễ duyệt)
                cameraRecords.isEmpty
                    ? const Center(child: Text("Không có dữ liệu chụp ảnh tháng này"))
                    : _buildList(cameraRecords),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // Hàm tạo danh sách
  Widget _buildList(List<dynamic> data) {
    if (data.isEmpty) return const Center(child: Text("Không có dữ liệu."));

    return ListView.builder(
      padding: const EdgeInsets.all(8),
      itemCount: data.length,
      itemBuilder: (context, index) {
        final item = data[index];
        final int id = item['id']; // Lấy ID để reject
        final date = DateTime.parse(item['checkInTime']);
        final dateStr = DateFormat('dd/MM HH:mm').format(date);
        final method = item['method'] ?? "";
        final status = item['status'] ?? "";

        // Logic màu sắc & Icon
        Color cardColor = Colors.white;
        Color statusColor = Colors.green;
        IconData icon = Icons.check_circle;

        if (status == 'Đi muộn') {
          statusColor = Colors.red;
          cardColor = Colors.red.shade50;
          icon = Icons.access_time_filled;
        } else if (status == 'Từ chối') { // [MỚI] Trạng thái bị Admin gạt
          statusColor = Colors.grey;
          cardColor = Colors.grey.shade200;
          icon = Icons.cancel;
        } else if (method.contains("Camera")) {
          statusColor = Colors.orange.shade800;
          cardColor = Colors.orange.shade50;
          icon = Icons.camera_alt;
        }

        // Logic Nút bấm bên phải
        Widget trailingWidget;

        // Nếu là Camera + Chưa bị từ chối + Là Sếp -> Hiện nút TỪ CHỐI
        if (method.contains("Camera") && status != 'Từ chối' && (_role == 'Admin' || _role == 'Manager')) {
          trailingWidget = ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red.shade50,
              foregroundColor: Colors.red,
              elevation: 0,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            ),
            icon: const Icon(Icons.block, size: 18),
            label: const Text("Từ chối"),
            onPressed: () => _rejectCheckIn(id, item['employeeName'] ?? "NV"),
          );
        } else {
          // Trường hợp thường: Chỉ hiện trạng thái text
          trailingWidget = Text(
              status,
              style: TextStyle(color: statusColor, fontWeight: FontWeight.bold, fontSize: 13)
          );
        }

        return Card(
          color: cardColor,
          elevation: 2,
          margin: const EdgeInsets.only(bottom: 8),
          child: ListTile(
            leading: CircleAvatar(
              backgroundColor: statusColor,
              child: Icon(icon, color: Colors.white, size: 20),
            ),
            title: Text(item['employeeName'] ?? "NV", style: const TextStyle(fontWeight: FontWeight.bold)),
            subtitle: Text("$dateStr • $method"),
            trailing: trailingWidget,
          ),
        );
      },
    );
  }
}