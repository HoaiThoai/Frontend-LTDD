import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:jwt_decoder/jwt_decoder.dart';
import 'login_screen.dart';
import 'department_screen.dart';
import 'attendance_screen.dart';
import 'history_screen.dart';
import 'employee_list_screen.dart';
import 'package:local_auth/local_auth.dart';
import '../services/api_client.dart';
import 'setup_2fa_screen.dart';
import 'dart:convert';
import 'package:flutter_nfc_kit/flutter_nfc_kit.dart';
import 'profile_screen.dart';
import 'statistics_screen.dart';
import 'chart_stats_screen.dart';
import 'manual_attendance_screen.dart';
import 'salary_screen.dart';
import 'kiosk_home_screen.dart';
import 'boss_salary_screen.dart';
import 'admin_qr_screen.dart';

class AdminDashboardScreen extends StatefulWidget {
  const AdminDashboardScreen({super.key});

  @override
  State<AdminDashboardScreen> createState() => _AdminDashboardScreenState();
}

class _AdminDashboardScreenState extends State<AdminDashboardScreen> {
  String _role = "Loading...";
  String _username = "User";
  int _deptId = 0;

  // [UPDATE] Khai báo thêm công cụ hỗ trợ vân tay và API
  final LocalAuthentication auth = LocalAuthentication();
  final ApiClient _apiClient = ApiClient();

  @override
  void initState() {
    super.initState();
    _loadUserInfo();
  }

  Future<void> _loadUserInfo() async {
    SharedPreferences prefs = await SharedPreferences.getInstance();
    String? token = prefs.getString('jwt_token');
    String? role = prefs.getString('user_role');

    // [MỚI] Lấy tên vừa cập nhật (nếu có)
    String? savedName = prefs.getString('user_fullname');
    int deptId = prefs.getInt('user_department_id') ?? 0;

    if (token != null && !JwtDecoder.isExpired(token)) {
      Map<String, dynamic> decodedToken = JwtDecoder.decode(token);

      setState(() {
        // [LOGIC MỚI] Ưu tiên lấy savedName trước, nếu null mới lấy từ Token
        _username = savedName
            ?? decodedToken['fullName']
            ?? decodedToken['unique_name']
            ?? "Người dùng";

        _role = role ?? "Employee";
        _deptId = deptId;
      });
    } else {
      _logout();
    }
  }

  Future<void> _logout() async {
    SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.clear();
    if (mounted) {
      // SỬA LẠI ĐOẠN NÀY:
      // Xóa hết lịch sử cũ, ép quay về màn hình Kiosk
      Navigator.pushAndRemoveUntil(
        context,
        MaterialPageRoute(builder: (context) => const KioskHomeScreen()),
            (route) => false, // Xóa hết các route trước đó
      );
    }
  }

  // [UPDATE] Hàm xử lý Điểm danh bằng Vân tay
  Future<void> _biometricCheckIn() async {
    try {
      final bool canAuthenticateWithBiometrics = await auth.canCheckBiometrics;
      if (!canAuthenticateWithBiometrics) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Thiết bị không hỗ trợ vân tay/FaceID")));
        return;
      }

      final bool didAuthenticate = await auth.authenticate(
        localizedReason: 'Vui lòng xác thực để điểm danh',
        options: const AuthenticationOptions(stickyAuth: true),
      );

      if (didAuthenticate) {
        // [UPDATE] Gửi đúng mã nhóm 5 và chuẩn hóa method
        final body = {
          "code": "DIEM_DANH_NHOM_5",
          "method": "Fingerprint"
        };

        final response = await _apiClient.post('AttendanceApi/checkin', body);

        if (mounted) {
          if (response.statusCode == 200) {
            // Lấy thông báo chi tiết từ Server
            final data = jsonDecode(response.body);
            String msg = data['message'] ?? "Điểm danh Vân tay thành công!";
            ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(" $msg"), backgroundColor: Colors.green));
          } else {
            ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Điểm danh thất bại!")));
          }
        }
      }
    } catch (e) {
      print("Lỗi sinh trắc học: $e");
    }
  }

  Future<void> _startNfcScan() async {
    // 1. Kiểm tra thiết bị
    var availability = await FlutterNfcKit.nfcAvailability;
    if (availability != NFCAvailability.available) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("NFC chưa bật hoặc máy không hỗ trợ!")));
      return;
    }

    // 2. Hiện Dialog chờ
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        title: const Row(children: [Icon(Icons.nfc, color: Colors.orange), SizedBox(width: 10), Text("Đang quét thẻ...")]),
        content: const Text("Vui lòng ốp thẻ vào mặt lưng điện thoại."),
        actions: [
          TextButton(
            onPressed: () async {
              await FlutterNfcKit.finish(); // Dừng quét
              Navigator.pop(ctx);
            },
            child: const Text("Hủy"),
          )
        ],
      ),
    );

    try {
      // 3. Bắt đầu đọc thẻ (Chờ 10s)
      var tag = await FlutterNfcKit.poll(
        timeout: const Duration(seconds: 10),
        iosMultipleTagMessage: "Đã tìm thấy nhiều thẻ!",
        iosAlertMessage: "Giữ yên thẻ để quét",
      );

      // Đã đọc được thẻ!
      await FlutterNfcKit.finish(); // Ngắt kết nối NFC
      if (mounted) Navigator.pop(context); // Đóng Dialog

      // 4. Gọi API
      print("Mã thẻ: ${tag.id}");

      // [UPDATE] Chỉ gửi method, KHÔNG gửi code (để Backend tự bỏ qua check code)
      final response = await _apiClient.post('AttendanceApi/checkin', {
        "method": "NFC",
        "code": ""
      });

      if (mounted) {
        if (response.statusCode == 200) {
          final data = jsonDecode(response.body);
          String msg = data['message'] ?? "Điểm danh NFC thành công!";
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(" $msg"), backgroundColor: Colors.green));
        } else {
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("❌ Điểm danh thất bại!")));
        }
      }

    } catch (e) {
      await FlutterNfcKit.finish();
      if (mounted && Navigator.canPop(context)) Navigator.pop(context);
      print("LỖI KẾT NỐI CHI TIẾT: $e");

      // Không hiện lỗi nếu người dùng bấm Hủy hoặc Timeout (408)
      if (!e.toString().contains("408")) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text("Lỗi: $e")));
      }
    }
  }

  // [UPDATE] Hàm hiện Menu chọn phương thức (QR hoặc Vân tay)
  void _showAttendanceOptions() {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (context) {
        return Container(
          padding: const EdgeInsets.all(20),
          height: 200,
          child: Column(
            children: [
              const Text("Chọn hình thức điểm danh", style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
              const SizedBox(height: 20),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceAround,
                children: [
                  _buildOptionButton(
                      icon: Icons.qr_code_scanner,
                      label: "QR Code",
                      color: Colors.blue,
                      onTap: () {
                        Navigator.pop(context);
                        Navigator.push(context, MaterialPageRoute(builder: (context) => const AttendanceScreen()));
                      }
                  ),
                  _buildOptionButton(
                      icon: Icons.nfc,
                      label: "Thẻ NFC",
                      color: Colors.orange,
                      onTap: () {
                        Navigator.pop(context);
                        _startNfcScan(); // Gọi hàm vừa viết ở trên
                      }
                  ),
                  _buildOptionButton(
                      icon: Icons.fingerprint,
                      label: "Vân tay",
                      color: Colors.red,
                      onTap: () {
                        Navigator.pop(context);
                        _biometricCheckIn();
                      }
                  ),
                ],
              )
            ],
          ),
        );
      },
    );
  }

  // Helper widget cho menu chọn
  Widget _buildOptionButton({required IconData icon, required String label, required Color color, required VoidCallback onTap}) {
    return InkWell(
      onTap: onTap,
      child: Column(
        children: [
          CircleAvatar(radius: 30, backgroundColor: color.withOpacity(0.1), child: Icon(icon, size: 30, color: color)),
          const SizedBox(height: 8),
          Text(label, style: const TextStyle(fontWeight: FontWeight.bold))
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text("Hệ thống Điểm danh"),
        actions: [
          IconButton(icon: const Icon(Icons.exit_to_app), onPressed: _logout)
        ],
      ),
      drawer: _buildDrawer(),
      body: Container(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Thẻ thông tin User
            Card(
              elevation: 4,
              color: Colors.blue.shade50,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              child: ListTile(
                leading: CircleAvatar(
                  backgroundColor: Colors.blue,
                  child: Text(_role.isNotEmpty ? _role.substring(0, 1) : "U", style: const TextStyle(color: Colors.white)),
                ),
                title: Text("Xin chào, $_username!", style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18)),
                subtitle: Text("Vai trò: $_role", style: const TextStyle(color: Colors.grey)),
              ),
            ),
            const SizedBox(height: 20),
            const Text("Chức năng", style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            const SizedBox(height: 10),

            // Lưới chức năng
            Expanded(
              child: GridView.count(
                crossAxisCount: 2,
                crossAxisSpacing: 16,
                mainAxisSpacing: 16,
                children: [
                  // 1. Nút ĐIỂM DANH (Admin KHÔNG thấy)
                  if (_role != 'Admin')
                    _buildMenuCard(
                        icon: Icons.fingerprint,
                        title: "Điểm danh",
                        color: Colors.green,
                        onTap: () {
                          // [UPDATE] Gọi menu chọn thay vì vào thẳng QR
                          _showAttendanceOptions();
                        }
                    ),

                  if (_role == 'Admin')
                    _buildMenuCard(
                      icon: Icons.qr_code_2,
                      title: "Cấp Mã QR",
                      color: Colors.purple,
                      onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const AdminQrScreen())),
                    ),

                  // 2. Nút LỊCH SỬ
                  _buildMenuCard(
                      icon: Icons.history,
                      title: "Lịch sử",
                      color: Colors.orange,
                      onTap: () {
                        Navigator.push(context, MaterialPageRoute(builder: (context) => const HistoryScreen()));
                      }
                  ),

                  if (_role == 'Admin' || _role == 'Manager')
                    _buildMenuCard(
                      icon: Icons.pie_chart, // Icon biểu đồ
                      title: "Thống kê",
                      color: Colors.purple,
                      onTap: () {
                        Navigator.push(context, MaterialPageRoute(builder: (context) => const ChartStatsScreen()));
                      },
                    ),

                  if (_role == "Admin" || _role == "Manager")
                    _buildMenuCard(
                      icon: Icons.analytics, // Icon biểu đồ
                      title: "Báo cáo & Gửi Mail",
                      color: Colors.purple,
                      onTap: () {
                        Navigator.push(context, MaterialPageRoute(builder: (context) => const StatisticsScreen()));
                      },
                    ),

                  // [NÚT QUẢN LÝ] Chấm công hộ
                  if (_role == 'Admin' || _role == 'Manager')
                    _buildMenuCard(
                      icon: Icons.edit_calendar, // Icon sửa lịch
                      title: "Chấm công Hộ",
                      color: Colors.brown,
                      onTap: () {
                        Navigator.push(context, MaterialPageRoute(builder: (context) => const ManualAttendanceScreen()));
                      },
                    ),

                  // 3. Nút QUẢN LÝ NHÂN VIÊN (Chỉ Admin & Manager thấy)
                  if (_role == 'Admin' || _role == 'Manager')
                    _buildMenuCard(
                        icon: Icons.people,
                        title: "DS Nhân viên",
                        color: Colors.blue,
                        onTap: () {
                          Navigator.push(context, MaterialPageRoute(builder: (context) => const EmployeeListScreen()));
                        }
                    ),

                  // [NÚT QUẢN LÝ] Tính Lương & Báo cáo
                  if (_role == 'Admin' || _deptId == 2)
                    _buildMenuCard(
                      // Đổi tên nút cho hợp vai
                      title: _role == 'Admin' ? "Duyệt Lương" : "Tính Lương",
                      icon: Icons.monetization_on,
                      color: Colors.green,
                      onTap: () {
                        if (_role == "Admin") {
                          // [MỚI] Sếp -> Vào màn hình Dashboard Tổng quan
                          Navigator.push(context, MaterialPageRoute(builder: (context) => const BossSalaryScreen()));
                        } else {
                          // Kế toán -> Vào màn hình Tính chi tiết cũ
                          Navigator.push(context, MaterialPageRoute(builder: (context) => const SalaryScreen()));
                        }
                      },
                    ),

                  // 4. Nút QUẢN LÝ PHÒNG BAN (Chỉ Admin thấy)
                  if (_role == 'Admin')
                    _buildMenuCard(
                        icon: Icons.apartment,
                        title: "QL Phòng ban",
                        color: Colors.purple,
                        onTap: () {
                          Navigator.push(context, MaterialPageRoute(builder: (context) => const DepartmentScreen()));
                        }
                    ),


                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDrawer() {
    return Drawer(
      child: ListView(
        padding: EdgeInsets.zero,
        children: [
          UserAccountsDrawerHeader(
            accountName: Text(_username),
            accountEmail: Text(_role),
            currentAccountPicture: const CircleAvatar(backgroundColor: Colors.white, child: Icon(Icons.person)),
          ),
          ListTile(
            leading: const Icon(Icons.home),
            title: const Text('Trang chủ'),
            onTap: () => Navigator.pop(context),
          ),

          ListTile(
            leading: const Icon(Icons.person),
            title: const Text('Hồ sơ & Thẻ NFC'),
            onTap: () {
              Navigator.pop(context);
              Navigator.push(context, MaterialPageRoute(builder: (context) => const ProfileScreen()));
            },
          ),

          if (_role == 'Admin')
            ListTile(
              leading: const Icon(Icons.settings),
              title: const Text('Cấu hình hệ thống'),
              onTap: () {},
            ),

          // [MỚI] Nút Bảo mật 2 lớp (Nên để trước nút Đăng xuất)
          ListTile(
            leading: const Icon(Icons.security),
            title: const Text('Bảo mật 2 lớp (2FA)'),
            onTap: () {
              Navigator.pop(context); // Đóng drawer trước
              Navigator.push(context, MaterialPageRoute(builder: (context) => const Setup2FAScreen()));
            },
          ),

          const Divider(),

          // Nút Đăng xuất (Thường để cuối cùng)
          ListTile(
            leading: const Icon(Icons.logout, color: Colors.red),
            title: const Text('Đăng xuất'),
            onTap: _logout,
          ),
        ],
      ),
    );
  }

  Widget _buildMenuCard({required IconData icon, required String title, required Color color, required VoidCallback onTap}) {
    return Card(
      elevation: 4,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: color.withOpacity(0.1),
                shape: BoxShape.circle,
              ),
              child: Icon(icon, size: 40, color: color),
            ),
            const SizedBox(height: 12),
            Text(title, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
          ],
        ),
      ),
    );
  }
}