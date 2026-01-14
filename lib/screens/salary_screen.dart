import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart'; // Cần import thư viện này để format tiền
import '../services/api_client.dart';
import 'excel_table_screen.dart';

class SalaryScreen extends StatefulWidget {

  final int? initialMonth;
  final int? initialYear;
  final bool isBossView; // Có phải sếp đang xem không?
  final String? reportStatus;
  const SalaryScreen({
    super.key,
    this.initialMonth,
    this.initialYear,
    this.isBossView = false,
    this.reportStatus
  });

  @override
  State<SalaryScreen> createState() => _SalaryScreenState();
}

class _SalaryScreenState extends State<SalaryScreen> {
  final ApiClient _apiClient = ApiClient();

  // Mặc định chọn tháng hiện tại
  int _selectedMonth = 1;
  int _selectedYear = 2026;

  String? _currentReportStatus;

  bool _isLoading = false;
  List<dynamic> _salaryList = [];

  @override
  void initState() {
    super.initState();
    // Nếu Sếp truyền tháng qua thì dùng, không thì mặc định
    if (widget.initialMonth != null) _selectedMonth = widget.initialMonth!;
    if (widget.initialYear != null) _selectedYear = widget.initialYear!;
    _fetchSalaryData();
  }

  // Hàm gọi API lấy bảng lương
  Future<void> _fetchSalaryData() async {
    setState(() => _isLoading = true);

    // 1. Lấy dữ liệu lương chi tiết
    final response = await _apiClient.get('SalaryApi/calculate-detail?month=$_selectedMonth&year=$_selectedYear');

    // 2. [MỚI] Kiểm tra xem tháng này đã gửi báo cáo chưa
    // Cần gọi thêm API lấy report của tháng đó
    final reportRes = await _apiClient.get('SalaryApi/reports-by-year?year=$_selectedYear');
    String? status;
    if (reportRes.statusCode == 200) {
      List<dynamic> reports = jsonDecode(reportRes.body);
      // Tìm tháng đang chọn
      var report = reports.firstWhere((r) => r['month'] == _selectedMonth, orElse: () => null);
      if (report != null) status = report['status'];
    }

    if (response.statusCode == 200) {
      setState(() {
        _salaryList = jsonDecode(response.body);
        _currentReportStatus = status; // Cập nhật trạng thái
        _isLoading = false;
      });
    } else {
      setState(() => _isLoading = false);
      _showError("Lỗi tải dữ liệu");
    }
  }

  Future<void> _approveReport() async {
    try {
      final response = await _apiClient.post('SalaryApi/approve-report', {
        "month": _selectedMonth,
        "year": _selectedYear
      });
      if (response.statusCode == 200) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("✅ Đã DUYỆT bảng lương này!"), backgroundColor: Colors.green));
        Navigator.pop(context); // Quay về dashboard
      }
    } catch (e) {
      _showError("Lỗi: $e");
    }
  }

  // Hàm gửi Email phiếu lương
  Future<void> _sendPayslipEmail(Map<String, dynamic> item) async {
    // Hiện loading dialog
    showDialog(
        context: context,
        barrierDismissible: false,
        builder: (ctx) => const Center(child: CircularProgressIndicator())
    );

    try {
      final body = {
        "email": item['email'],
        "fullName": item['fullName'],
        "month": _selectedMonth,
        "year": _selectedYear,
        "basicSalary": item['basicSalary'],
        "totalAllowance": item['totalAllowance'],
        "actualWorkDays": item['actualWorkDays'],
        "salaryByWorkDay": item['salaryByWorkDay'],
        "insurance": item['insurance'],
        "finalSalary": item['finalSalary'],
        "kpiGrade": item['kpiGrade'] ?? "B", // Dự phòng
        "bonus": item['bonus'] ?? 0
      };

      final response = await _apiClient.post('SalaryApi/send-payslip', body);

      Navigator.pop(context); // Tắt loading

      if (response.statusCode == 200) {
        ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text("✅ Đã gửi mail cho ${item['fullName']}"), backgroundColor: Colors.green)
        );
      } else {
        _showError("Gửi thất bại: ${response.body}");
      }
    } catch (e) {
      Navigator.pop(context);
      _showError("Lỗi kết nối: $e");
    }
  }

  // [MỚI] Hàm gửi báo cáo tổng hợp cho Sếp
  Future<void> _submitReportToBoss() async {
    // 1. Tính tổng tiền hiện tại đang hiển thị
    double totalAmount = 0;
    for (var item in _salaryList) {
      // Ép kiểu về double hoặc int tùy dữ liệu, đảm bảo không lỗi cộng
      totalAmount += (item['finalSalary'] is int)
          ? (item['finalSalary'] as int).toDouble()
          : (item['finalSalary'] ?? 0.0);
    }

    // 2. Gọi API
    try {
      final response = await _apiClient.post('SalaryApi/submit-report', {
        "month": _selectedMonth,
        "year": _selectedYear,
        "totalAmount": totalAmount,
        "status": "Pending"
      });

      if (response.statusCode == 200) {
        ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(" Đã gửi báo cáo Tháng $_selectedMonth cho Sếp! Tổng: ${_formatMoney(totalAmount)}"), backgroundColor: Colors.green)
        );
      } else {
        _showError("Gửi thất bại: ${response.body}");
      }
    } catch (e) {
      _showError("Lỗi: $e");
    }
  }

  // Hàm mở bảng Excel chi tiết
  void _openTableDetail() {
    if (_salaryList.isEmpty) return;

    // 1. Chuẩn bị dữ liệu dòng
    List<List<String>> rows = _salaryList.map((item) {
      return <String>[
        item['fullName'],
        item['position'] ?? "NV", // Chức vụ
        _formatMoney(item['basicSalary']),
        "${item['actualWorkDays']}",
        _formatMoney(item['salaryByWorkDay']), // Lương TG
        // 3 cột phụ cấp nhỏ
        _formatMoney(item['allowanceLunch'] ?? 0),
        _formatMoney(item['allowancePhone'] ?? 0),
        _formatMoney(item['allowanceOther'] ?? 0),
        _formatMoney(item['insurance']),
        _formatMoney(item['finalSalary']),
      ];
    }).toList();

    // 2. Tính TỔNG CỘNG dòng cuối
    double sumBasic = 0, sumTG = 0, sumLunch = 0, sumPhone = 0, sumOther = 0, sumIns = 0, sumFinal = 0;
    for(var i in _salaryList) {
      sumBasic += (i['basicSalary'] ?? 0);
      sumTG += (i['salaryByWorkDay'] ?? 0);
      sumLunch += (i['allowanceLunch'] ?? 0);
      sumPhone += (i['allowancePhone'] ?? 0);
      sumOther += (i['allowanceOther'] ?? 0);
      sumIns += (i['insurance'] ?? 0);
      sumFinal += (i['finalSalary'] ?? 0);
    }

    rows.add(<String>[
      "TỔNG CỘNG", "",
      "-", "",
      _formatMoney(sumTG),
      _formatMoney(sumLunch), _formatMoney(sumPhone), _formatMoney(sumOther),
      _formatMoney(sumIns),
      _formatMoney(sumFinal)
    ]);

    // 3. Mở màn hình Excel
    // Import 'excel_table_screen.dart' ở đầu file nhé
    Navigator.push(context, MaterialPageRoute(builder: (context) => ExcelTableScreen(
      title: "BẢNG LƯƠNG T$_selectedMonth/$_selectedYear",
      columns: const ["Họ tên", "Chức vụ", "Lương CB", "Công", "Lương TG", "PC Ăn", "PC Xăng/ĐT", "PC Khác", "BHXH", "Thực Lĩnh"],
      rows: rows,
      columnWidths: const [160, 80, 110, 50, 110, 90, 90, 90, 100, 120],
    )));
  }

  void _showError(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg), backgroundColor: Colors.red));
  }

  // Hàm format tiền tệ (VD: 10,000,000 đ)
  String _formatMoney(dynamic amount) {
    if (amount == null) return "0 đ";
    final formatCurrency = NumberFormat.currency(locale: "vi_VN", symbol: "đ", decimalDigits: 0);
    return formatCurrency.format(amount);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text("Quản lý Lương"),
        backgroundColor: Colors.teal,
      ),

      floatingActionButton: _salaryList.isEmpty ? null :
      // TRƯỜNG HỢP 1: LÀ SẾP ĐANG XEM (Giữ nguyên logic cũ của Sếp)
      widget.isBossView
          ? (widget.reportStatus == "Pending"
          ? FloatingActionButton.extended(
        onPressed: _approveReport,
        label: const Text("DUYỆT CHI LƯƠNG"),
        icon: const Icon(Icons.check_circle),
        backgroundColor: Colors.green,
      )
          : null)

      // TRƯỜNG HỢP 2: LÀ KẾ TOÁN (Logic mới)
          : _currentReportStatus == null
          ? FloatingActionButton.extended( // Chưa gửi -> Hiện nút Gửi
        onPressed: _submitReportToBoss,
        label: const Text("Gửi Sếp Duyệt"),
        icon: const Icon(Icons.send_to_mobile),
        backgroundColor: Colors.orange,
      )
          : FloatingActionButton.extended( // Đã gửi/Duyệt -> Hiện trạng thái (Không bấm được)
        onPressed: null, // Disable
        label: Text(_currentReportStatus == 'Pending' ? "Đang chờ duyệt" : "Đã chốt sổ"),
        icon: Icon(_currentReportStatus == 'Pending' ? Icons.hourglass_top : Icons.lock),
        backgroundColor: Colors.grey,
      ),
      body: Column(
        children: [
          // 1. THANH CÔNG CỤ (Chọn Tháng/Năm)
          Container(
            padding: const EdgeInsets.all(16),
            color: Colors.teal.shade50,
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  const Text("Kỳ lương:", style: TextStyle(fontWeight: FontWeight.bold)),
                  const SizedBox(width: 10),
                  DropdownButton<int>(
                    value: _selectedMonth,
                    items: List.generate(12, (index) => index + 1)
                        .map((m) => DropdownMenuItem(value: m, child: Text("Tháng $m")))
                        .toList(),
                    onChanged: (val) => setState(() => _selectedMonth = val!),
                  ),
                  const SizedBox(width: 10),
                  DropdownButton<int>(
                    value: _selectedYear,
                    items: [2024, 2025, 2026].map((y) => DropdownMenuItem(value: y, child: Text("$y"))).toList(),
                    onChanged: (val) => setState(() => _selectedYear = val!),
                  ),

                  // [SỬA Ở ĐÂY] Bỏ Spacer(), thay bằng khoảng cách cứng
                  const SizedBox(width: 20),

                  ElevatedButton.icon(
                    onPressed: _fetchSalaryData,
                    icon: const Icon(Icons.search),
                    label: const Text("Xem"),
                    style: ElevatedButton.styleFrom(backgroundColor: Colors.teal),
                  ),
                  const SizedBox(width: 10),
                  IconButton(
                    onPressed: _openTableDetail,
                    icon: const Icon(Icons.table_view, color: Colors.green),
                    tooltip: "Xem dạng bảng",
                  )
                ],
              ),
            ),
          ),

          // 2. DANH SÁCH BẢNG LƯƠNG
          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator())
                : _salaryList.isEmpty
                ? const Center(child: Text("Không có dữ liệu chấm công tháng này!"))
                : ListView.builder(
              padding: const EdgeInsets.all(8),
              itemCount: _salaryList.length,
              itemBuilder: (context, index) {
                final item = _salaryList[index];
                return _buildSalaryCard(item);
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSalaryCard(Map<String, dynamic> item) {
    return Card(
      elevation: 4,
      margin: const EdgeInsets.symmetric(vertical: 8),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Header: Tên + Email
            Row(
              children: [
                CircleAvatar(
                  backgroundColor: Colors.teal.shade100,
                  child: Text(item['fullName'][0], style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.teal)),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(item['fullName'], style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                      Text(item['email'] ?? "Chưa có email", style: const TextStyle(color: Colors.grey, fontSize: 12)),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(color: Colors.blue.shade50, borderRadius: BorderRadius.circular(8)),
                  child: Text("${item['actualWorkDays']} / ${item['standardDays']} công", style: const TextStyle(color: Colors.blue, fontWeight: FontWeight.bold)),
                )
              ],
            ),
            const Divider(),

            // Body: Chi tiết tiền
            _buildRowDetail("Lương cứng:", _formatMoney(item['basicSalary'])),
            _buildRowDetail("Tổng phụ cấp:", "+ ${_formatMoney(item['totalAllowance'])}", color: Colors.green),
            _buildRowDetail("Lương theo công:", _formatMoney(item['salaryByWorkDay'])),
            _buildRowDetail("Trừ Bảo hiểm (10.5%):", "- ${_formatMoney(item['insurance'])}", color: Colors.red),

            const Divider(),

            // Footer: Thực lĩnh + Nút Gửi
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text("THỰC LĨNH:", style: TextStyle(fontSize: 12, color: Colors.grey)),
                    Text(_formatMoney(item['finalSalary']), style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: Colors.teal)),
                  ],
                ),
                ElevatedButton.icon(
                  onPressed: () => _sendPayslipEmail(item),
                  icon: const Icon(Icons.send, size: 16),
                  label: const Text("Gửi Email"),
                  style: ElevatedButton.styleFrom(backgroundColor: Colors.orange),
                )
              ],
            )
          ],
        ),
      ),
    );
  }

  Widget _buildRowDetail(String label, String value, {Color color = Colors.black87}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: const TextStyle(color: Colors.grey)),
          Text(value, style: TextStyle(fontWeight: FontWeight.w500, color: color)),
        ],
      ),
    );
  }
}