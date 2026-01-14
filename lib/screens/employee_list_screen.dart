import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../services/api_client.dart';
import 'register_screen.dart';

class EmployeeListScreen extends StatefulWidget {
  const EmployeeListScreen({super.key});

  @override
  State<EmployeeListScreen> createState() => _EmployeeListScreenState();
}

class _EmployeeListScreenState extends State<EmployeeListScreen> {
  final ApiClient _apiClient = ApiClient();
  List<dynamic> _users = [];
  List<dynamic> _departments = []; // Danh sách phòng ban để chọn
  bool _isLoading = true;
  String _myRole = "Employee";

  @override
  void initState() {
    super.initState();
    _checkRoleAndLoadData();
  }

  Future<void> _checkRoleAndLoadData() async {
    SharedPreferences prefs = await SharedPreferences.getInstance();
    setState(() {
      _myRole = prefs.getString('user_role') ?? "Employee";
    });
    await _fetchDepartments(); // Load phòng ban trước
    await _fetchUsers();       // Load user sau
  }

  // 1. Load danh sách phòng ban
  Future<void> _fetchDepartments() async {
    try {
      final response = await _apiClient.get('DepartmentApi');
      if (response.statusCode == 200) {
        setState(() {
          _departments = jsonDecode(response.body);
        });
      }
    } catch (e) {
      print("Lỗi load phòng ban: $e");
    }
  }

  // 2. Load danh sách nhân viên
  Future<void> _fetchUsers() async {
    setState(() => _isLoading = true);
    try {
      final response = await _apiClient.get('UserApi');
      if (response.statusCode == 200) {
        setState(() {
          _users = jsonDecode(response.body);
        });
      }
    } catch (e) {
      print("Lỗi: $e");
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _deleteUser(String id) async {
    final confirm = await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text("Xác nhận xóa"),
        content: const Text("Hành động này không thể hoàn tác!"),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text("Hủy")),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text("Xóa", style: TextStyle(color: Colors.red))),
        ],
      ),
    );

    if (confirm == true) {
      await _apiClient.delete('UserApi/$id');
      _fetchUsers();
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Đã xóa nhân viên!")));
    }
  }

  Future<void> _toggleHideUser(String id, bool currentStatus) async {
    await _apiClient.put('UserApi/toggle-hide/$id', {});
    _fetchUsers();
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(currentStatus ? "Đã mở khóa nhân viên" : "Đã ẩn nhân viên")),
      );
    }
  }

  // [HÀM MỚI] Xác nhận gỡ thẻ
  void _confirmRemoveNfc(String userId, String name) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text("Xác nhận gỡ thẻ"),
        content: Text("Bạn có chắc muốn hủy liên kết thẻ của nhân viên $name?"),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text("Hủy")),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red, foregroundColor: Colors.white),
            onPressed: () async {
              Navigator.pop(ctx); // Đóng dialog
              _executeRemoveNfc(userId);
            },
            child: const Text("Gỡ thẻ"),
          )
        ],
      ),
    );
  }

  // Hàm xác định màu sắc trạng thái
  Color _getStatusColor(String? checkInStr, String? checkOutStr) {
    if (checkInStr == null) return Colors.grey; // Chưa đi làm bao giờ

    DateTime checkIn = DateTime.parse(checkInStr);
    DateTime now = DateTime.now();
    Duration diff = now.difference(checkIn);

    // ĐỎ: Nghỉ quá 2 ngày (Check-in lần cuối cách đây > 48h)
    if (diff.inHours > 48) {
      return Colors.red;
    }

    // VÀNG: Check-in hôm qua (hoặc lâu hơn 12h) mà CHƯA Checkout
    // (Nghi vấn quên checkout hoặc trốn về)
    if (checkOutStr == null && diff.inHours > 12) {
      return Colors.orange;
    }

    // XANH: Vừa check-in trong vòng 24h (hoặc trong ngày hôm nay)
    return Colors.green;
  }

  // [HÀM MỚI] Gọi API gỡ thẻ
  Future<void> _executeRemoveNfc(String userId) async {
    try {
      final response = await _apiClient.post('UserApi/remove-nfc/$userId', {});

      if (response.statusCode == 200) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("✅ Đã gỡ thẻ thành công!")));
        _fetchUsers(); // Load lại danh sách
      } else {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Lỗi khi gỡ thẻ.")));
      }
    } catch (e) {
      print(e);
    }
  }

  // 3. Hàm Sửa (Nâng cấp: Chọn Role và Phòng ban)
  Future<void> _editUser(dynamic user) async {
    final nameController = TextEditingController(text: user['fullName']);
    final emailController = TextEditingController(text: user['email']);

    String selectedRole = user['role'] ?? "Employee";
    int? selectedDeptId = user['departmentId'];

    bool deptExists = selectedDeptId != null && _departments.any((d) => d['id'] == selectedDeptId);
    if (!deptExists) selectedDeptId = null;

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
          builder: (context, setStateDialog) {
            return AlertDialog(
              title: const Text("Sửa thông tin"),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextField(controller: nameController, decoration: const InputDecoration(labelText: "Họ tên")),
                    const SizedBox(height: 10),
                    TextField(controller: emailController, decoration: const InputDecoration(labelText: "Email")),
                    const SizedBox(height: 10),

                    DropdownButtonFormField<String>(
                      value: selectedRole,
                      decoration: const InputDecoration(labelText: "Vai trò", border: OutlineInputBorder()),
                      items: const [
                        DropdownMenuItem(value: "Admin", child: Text("Admin (Quản trị)")),
                        DropdownMenuItem(value: "Manager", child: Text("Manager (Quản lý)")),
                        DropdownMenuItem(value: "Employee", child: Text("Employee (Nhân viên)")),
                      ],
                      onChanged: (val) => setStateDialog(() => selectedRole = val!),
                    ),
                    const SizedBox(height: 10),

                    DropdownButtonFormField<int?>(
                      value: selectedDeptId,
                      decoration: const InputDecoration(labelText: "Phòng ban", border: OutlineInputBorder()),
                      items: [
                        const DropdownMenuItem(value: null, child: Text("-- Chưa phân phòng --")),
                        ..._departments.map((dept) {
                          return DropdownMenuItem<int>(
                            value: dept['id'],
                            child: Text(dept['name']),
                          );
                        }).toList(),
                      ],
                      onChanged: (val) => setStateDialog(() => selectedDeptId = val),
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(onPressed: () => Navigator.pop(ctx), child: const Text("Hủy")),
                ElevatedButton(
                  onPressed: () async {
                    Navigator.pop(ctx);
                    await _apiClient.put('UserApi/${user['id']}', {
                      "fullName": nameController.text,
                      "email": emailController.text,
                      "username": user['userName'],
                      "password": "NoChange",
                      "role": selectedRole,
                      "departmentId": selectedDeptId
                    });
                    _fetchUsers();
                    if(mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Cập nhật thành công!")));
                  },
                  child: const Text("Lưu"),
                ),
              ],
            );
          }
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isAdmin = _myRole == 'Admin';

    return Scaffold(
      appBar: AppBar(title: const Text("Danh sách Nhân viên")),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : ListView.builder(
        itemCount: _users.length,
        itemBuilder: (context, index) {
          final user = _users[index];
          final isHidden = user['isHidden'] ?? false;

          // [MỚI] Kiểm tra xem user có thẻ NFC không (lấy từ key chữ thường mà API trả về)
          final nfcTagId = user['nfcTagId'];
          final hasNfc = nfcTagId != null && nfcTagId.toString().isNotEmpty;

          return Card(
            margin: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            color: isHidden ? Colors.grey.shade200 : null,
            child: ListTile(
              leading: CircleAvatar(
                // [MỚI] Đổi màu nếu có thẻ
                backgroundColor: hasNfc ? Colors.orange.shade100 : (isHidden ? Colors.grey : Colors.blue),
                child: Icon(Icons.person, color: hasNfc ? Colors.orange : Colors.white),
              ),
              title: Text(
                  user['fullName'] ?? user['userName'],
                  style: TextStyle(
                      fontWeight: FontWeight.bold,
                      decoration: isHidden ? TextDecoration.lineThrough : null,
                      color: isHidden ? Colors.grey : Colors.black
                  )
              ),
              subtitle: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text("${user['email']} • ${user['role'] ?? 'User'}"),
                  const SizedBox(height: 4),
                  Wrap(
                    spacing: 5,
                    children: [
                      // Badge hiển thị phòng ban
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                        decoration: BoxDecoration(
                            color: Colors.purple.withOpacity(0.1),
                            borderRadius: BorderRadius.circular(4),
                            border: Border.all(color: Colors.purple.shade200)
                        ),
                        child: Text(
                          user['departmentName'] ?? "Chưa phân phòng",
                          style: TextStyle(fontSize: 12, color: Colors.purple.shade700, fontWeight: FontWeight.bold),
                        ),
                      ),
                      // [MỚI] Hiển thị mã thẻ NFC
                      if (hasNfc)
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                          decoration: BoxDecoration(
                              color: Colors.orange.withOpacity(0.1),
                              borderRadius: BorderRadius.circular(4),
                              border: Border.all(color: Colors.orange.shade200)
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(Icons.nfc, size: 12, color: Colors.orange),
                              const SizedBox(width: 4),
                              Text(nfcTagId, style: TextStyle(fontSize: 12, color: Colors.deepOrange, fontWeight: FontWeight.bold)),
                            ],
                          ),
                        ),
                    ],
                  )
                ],
              ),
              // [NÂNG CẤP] Dùng Menu 3 chấm để gom gọn các nút
              trailing: isAdmin
                  ? PopupMenuButton(
                onSelected: (value) {
                  if (value == 'edit') _editUser(user);
                  if (value == 'toggle_hide') _toggleHideUser(user['id'], isHidden);
                  if (value == 'remove_nfc') _confirmRemoveNfc(user['id'], user['fullName'] ?? "");
                  if (value == 'delete') _deleteUser(user['id']);
                },
                itemBuilder: (context) => [
                  const PopupMenuItem(value: 'edit', child: Row(children: [Icon(Icons.edit, color: Colors.blue), SizedBox(width: 8), Text("Sửa thông tin")])),
                  PopupMenuItem(value: 'toggle_hide', child: Row(children: [Icon(isHidden ? Icons.visibility_off : Icons.visibility, color: Colors.grey), const SizedBox(width: 8), Text(isHidden ? "Mở khóa" : "Khóa tài khoản")])),
                  // [MỚI] Chỉ hiện nút gỡ thẻ nếu đang có thẻ
                  if (hasNfc)
                    const PopupMenuItem(value: 'remove_nfc', child: Row(children: [Icon(Icons.nfc, color: Colors.orange), SizedBox(width: 8), Text("Gỡ thẻ NFC")])),
                  const PopupMenuItem(value: 'delete', child: Row(children: [Icon(Icons.delete, color: Colors.red), SizedBox(width: 8), Text("Xóa nhân viên", style: TextStyle(color: Colors.red))])),
                ],
              )
                  : null,
            ),
          );
        },
      ),
      floatingActionButton: isAdmin
          ? FloatingActionButton(
        child: const Icon(Icons.person_add),
        onPressed: () {
          Navigator.push(context, MaterialPageRoute(builder: (context) => const RegisterScreen()))
              .then((_) => _fetchUsers());
        },
      )
          : null,
    );
  }
}