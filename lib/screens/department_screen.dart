import 'dart:convert';
import 'package:flutter/material.dart';
import '../services/api_client.dart';

// Model đơn giản cho Frontend
class Department {
  final int id;
  final String name;
  final String location;

  Department({required this.id, required this.name, required this.location});

  factory Department.fromJson(Map<String, dynamic> json) {
    return Department(
      id: json['id'],
      name: json['name'] ?? "",
      location: json['location'] ?? "",
    );
  }
}

class DepartmentScreen extends StatefulWidget {
  const DepartmentScreen({super.key});

  @override
  State<DepartmentScreen> createState() => _DepartmentScreenState();
}

class _DepartmentScreenState extends State<DepartmentScreen> {
  final ApiClient _apiClient = ApiClient();
  List<Department> _departments = [];
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _fetchDepartments();
  }

  // 1. Tải danh sách
  Future<void> _fetchDepartments() async {
    setState(() => _isLoading = true);
    try {
      final response = await _apiClient.get('DepartmentApi');
      if (response.statusCode == 200) {
        List<dynamic> data = jsonDecode(response.body);
        setState(() {
          _departments = data.map((e) => Department.fromJson(e)).toList();
        });
      }
    } catch (e) {
      print("Lỗi: $e");
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  // 2. Thêm hoặc Sửa
  Future<void> _showDialog({Department? department}) async {
    final nameController = TextEditingController(text: department?.name ?? "");
    final locationController = TextEditingController(text: department?.location ?? "");
    final isEdit = department != null;

    await showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(isEdit ? "Sửa Phòng Ban" : "Thêm Phòng Ban"),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(controller: nameController, decoration: const InputDecoration(labelText: "Tên phòng (VD: IT)")),
            TextField(controller: locationController, decoration: const InputDecoration(labelText: "Vị trí (VD: Tầng 2)")),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text("Hủy")),
          ElevatedButton(
            onPressed: () async {
              Navigator.pop(context); // Đóng dialog trước
              final body = {
                if (isEdit) "id": department.id,
                "name": nameController.text,
                "location": locationController.text
              };

              // Gọi API
              if (isEdit) {
                await _apiClient.put('DepartmentApi/${department.id}', body);
              } else {
                await _apiClient.post('DepartmentApi', body);
              }
              _fetchDepartments(); // Load lại danh sách
              ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Thành công!")));
            },
            child: const Text("Lưu"),
          ),
        ],
      ),
    );
  }

  // 3. Xóa
  Future<void> _deleteDepartment(int id) async {
    final confirm = await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text("Xác nhận"),
        content: const Text("Bạn có chắc muốn xóa phòng ban này?"),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text("Hủy")),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text("Xóa", style: TextStyle(color: Colors.red))),
        ],
      ),
    );

    if (confirm == true) {
      await _apiClient.delete('DepartmentApi/$id');
      _fetchDepartments();
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Đã xóa!")));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text("Quản lý Phòng Ban")),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _departments.isEmpty
          ? const Center(child: Text("Chưa có phòng ban nào."))
          : ListView.builder(
        itemCount: _departments.length,
        itemBuilder: (context, index) {
          final dept = _departments[index];
          return Card(
            margin: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            child: ListTile(
              leading: CircleAvatar(child: Text(dept.name.substring(0, 1))),
              title: Text(dept.name, style: const TextStyle(fontWeight: FontWeight.bold)),
              subtitle: Text("Vị trí: ${dept.location}"),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    icon: const Icon(Icons.edit, color: Colors.blue),
                    onPressed: () => _showDialog(department: dept),
                  ),
                  IconButton(
                    icon: const Icon(Icons.delete, color: Colors.red),
                    onPressed: () => _deleteDepartment(dept.id),
                  ),
                ],
              ),
            ),
          );
        },
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: () => _showDialog(), // Mở dialog thêm mới
        child: const Icon(Icons.add),
      ),
    );
  }
}