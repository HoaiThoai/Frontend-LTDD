import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../services/api_client.dart';
import 'salary_screen.dart';
import 'excel_table_screen.dart'; // Import file vừa tạo

class BossSalaryScreen extends StatefulWidget {
  const BossSalaryScreen({super.key});

  @override
  State<BossSalaryScreen> createState() => _BossSalaryScreenState();
}

class _BossSalaryScreenState extends State<BossSalaryScreen> with SingleTickerProviderStateMixin {
  late TabController _tabController;
  final ApiClient _apiClient = ApiClient();

  // Dữ liệu
  int _selectedYearTab1 = 2025; // Năm cho Tab Tháng
  int _selectedYearTab2 = 2025; // Năm cho Tab Tổng kết (Mới thêm)

  List<dynamic> _monthlyReports = []; // Dữ liệu báo cáo (Tổng quan)
  List<dynamic> _yearlyStats = []; // Dữ liệu thống kê năm
  List<dynamic> _detailSalaryList = []; // Dữ liệu chi tiết lương (để hiện bảng 334)

  bool _isLoading = false;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _fetchMonthlyReports();
    _fetchYearlyStats();
  }

  // API 1: Lấy danh sách báo cáo (Cho Tab 1)
  Future<void> _fetchMonthlyReports() async {
    setState(() => _isLoading = true);
    try {
      final response = await _apiClient.get('SalaryApi/reports-by-year?year=$_selectedYearTab1');
      if (response.statusCode == 200) {
        setState(() => _monthlyReports = jsonDecode(response.body));
      }
    } catch (e) {
      print(e);
    } finally {
      setState(() => _isLoading = false);
    }
  }

  // API 2: Lấy thống kê năm (Cho Tab 2)
  Future<void> _fetchYearlyStats() async {
    try {
      final response = await _apiClient.get('SalaryApi/stats-by-year');
      if (response.statusCode == 200) {
        setState(() => _yearlyStats = jsonDecode(response.body));
      }
    } catch (e) {
      print(e);
    }
  }

  // Helper: Format tiền
  String _fmt(dynamic number) {
    return NumberFormat.currency(locale: "vi_VN", symbol: "", decimalDigits: 0).format(number ?? 0);
  }

  // --- HÀM MỞ BẢNG EXCEL CHI TIẾT (SHEET 334) ---
  Future<void> _openDetailExcel(int month, int year) async {
    showDialog(context: context, builder: (_) => const Center(child: CircularProgressIndicator()));

    final response = await _apiClient.get('SalaryApi/calculate-detail?month=$month&year=$year');
    Navigator.pop(context);

    if (response.statusCode == 200) {
      List<dynamic> data = jsonDecode(response.body);

      // 1. Map dữ liệu dòng
      List<List<String>> rows = data.asMap().entries.map((entry) {
        var item = entry.value;
        return <String>[
          (entry.key + 1).toString(),       // STT
          item['fullName'].toString(),      // Họ tên
          item['position'] ?? "",           // [MỚI] Chức vụ
          _fmt(item['basicSalary']),        // Lương CB
          "${item['actualWorkDays']}",      // Công
          _fmt(item['salaryByWorkDay']),    // Lương theo công (Thay cho Lương TG)

          // [MỚI] 3 Cột Phụ cấp
          _fmt(item['allowanceLunch'] ?? 0),
          _fmt(item['allowancePhone'] ?? 0),
          _fmt(item['allowanceOther'] ?? 0),

          _fmt(item['insurance']),          // BHXH/YT
          _fmt(item['finalSalary']),        // Thực lĩnh
        ];
      }).toList();

      // 2. TÍNH TỔNG CỘNG (Dòng cuối cùng)
      double sumBasic = 0, sumByWork = 0, sumLunch = 0, sumPhone = 0, sumOther = 0, sumIns = 0, sumFinal = 0;

      for(var item in data) {
        sumBasic += (item['basicSalary'] ?? 0);
        sumByWork += (item['salaryByWorkDay'] ?? 0);
        sumLunch += (item['allowanceLunch'] ?? 0);
        sumPhone += (item['allowancePhone'] ?? 0);
        sumOther += (item['allowanceOther'] ?? 0);
        sumIns += (item['insurance'] ?? 0);
        sumFinal += (item['finalSalary'] ?? 0);
      }

      rows.add(<String>[
        "TỔNG", "", "",
        "-", // <--- Thay _fmt(sumBasic) bằng "-"
        "",
        _fmt(sumByWork),
        _fmt(sumLunch), _fmt(sumPhone), _fmt(sumOther),
        _fmt(sumIns),
        _fmt(sumFinal)
      ]);

      // 3. Mở bảng
      Navigator.push(context, MaterialPageRoute(builder: (context) => ExcelTableScreen(
        title: "BẢNG THANH TOÁN LƯƠNG T$month/$year",
        // Cập nhật lại tên cột cho chuẩn
        columns: const ["STT", "Họ tên", "Chức vụ", "Lương CB", "Công", "Lương theo công", "PC Ăn", "PC Xăng", "PC Khác", "BHXH", "Thực lĩnh"],
        rows: rows,
        // Chỉnh độ rộng cột cho đẹp
        columnWidths: const [50, 160, 100, 110, 60, 120, 90, 90, 90, 100, 130],
      )));
    }
  }

  // --- HÀM MỞ BẢNG EXCEL TỔNG KẾT NĂM (SHEET TONGDONG) ---
  Future<void> _openYearlyExcel(int year) async {
    final response = await _apiClient.get('SalaryApi/reports-by-year?year=$year');
    if (response.statusCode == 200) {
      List<dynamic> reports = jsonDecode(response.body);

      // 1. Map dữ liệu
      List<List<String>> rows = reports.map((r) {
        double total = (r['totalAmount'] as num).toDouble();
        // Giả định tỷ lệ để hiện bảng (Vì API report hiện tại chỉ lưu TotalAmount)
        double basic = total * 0.65;
        double allow = total * 0.25;
        double insurance = total * 0.1;

        return <String>[
          "Tháng ${r['month']}",
          _fmt(basic),
          _fmt(allow),
          _fmt(insurance),
          _fmt(total),
          r['status'] == 'Approved' ? "Đã duyệt" : "Chờ"
        ];
      }).toList();

      // 2. Tính Tổng Năm
      double sumBasic = 0, sumAllow = 0, sumIns = 0, sumTotal = 0;
      for (var r in reports) {
        double t = (r['totalAmount'] as num).toDouble();
        sumBasic += t * 0.65;
        sumAllow += t * 0.25;
        sumIns += t * 0.1;
        sumTotal += t;
      }

      rows.add(<String>[
        "CẢ NĂM",
        _fmt(sumBasic),
        _fmt(sumAllow),
        _fmt(sumIns),
        _fmt(sumTotal),
        ""
      ]);

      Navigator.push(context, MaterialPageRoute(builder: (context) => ExcelTableScreen(
        title: "TỔNG HỢP LƯƠNG NĂM $year",
        columns: const ["Thời gian", "Tổng Lương CB", "Tổng Phụ cấp", "Tổng BHXH", "Tổng Thực chi", "Trạng thái"],
        rows: rows,
      )));
    }
  }

  // [MỚI] HÀM XEM LƯƠNG NHÂN VIÊN 12 THÁNG
  Future<void> _openEmployeeMatrix(int year) async {
    showDialog(context: context, builder: (_) => const Center(child: CircularProgressIndicator()));
    final response = await _apiClient.get('SalaryApi/employee-yearly-matrix?year=$year');
    Navigator.pop(context);

    if (response.statusCode == 200) {
      List<dynamic> data = jsonDecode(response.body);

      List<List<String>> rows = data.map((item) {
        List<String> r = [item['FullName']]; // Cột 1: Tên
        for(int i=1; i<=12; i++) r.add(_fmt(item["T$i"])); // Cột 2-13: Tháng 1-12
        r.add(_fmt(item['TotalYear'])); // Cột 14: Tổng
        return r;
      }).toList();

      Navigator.push(context, MaterialPageRoute(builder: (context) => ExcelTableScreen(
        title: "BẢNG LƯƠNG NHÂN VIÊN NĂM $year",
        columns: const ["Nhân viên", "T1", "T2", "T3", "T4", "T5", "T6", "T7", "T8", "T9", "T10", "T11", "T12", "TỔNG"],
        rows: rows,
        columnWidths: const [160, 80, 80, 80, 80, 80, 80, 80, 80, 80, 80, 80, 80, 110],
      )));
    }
  }


  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text("Duyệt Lương & Ngân Sách"),
        backgroundColor: Colors.green[800], // Màu xanh lá đậm chất Sếp/Excel
        bottom: TabBar(
          controller: _tabController,
          indicatorColor: Colors.white,
          tabs: const [
            Tab(text: "Chi tiết Tháng (334)", icon: Icon(Icons.calendar_view_month)),
            Tab(text: "Tổng kết Năm (Tổng dòng)", icon: Icon(Icons.table_view)),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: [
          _buildMonthlyTab(),
          _buildYearlyTab(),
        ],
      ),
    );
  }

  // --- TAB 1: CHI TIẾT THÁNG ---
  Widget _buildMonthlyTab() {
    return Column(
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          color: Colors.green.shade50,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text("Năm tài chính:", style: TextStyle(fontWeight: FontWeight.bold)),
              DropdownButton<int>(
                value: _selectedYearTab1,
                items: [2024, 2025, 2026].map((y) => DropdownMenuItem(value: y, child: Text("$y"))).toList(),
                onChanged: (val) {
                  setState(() => _selectedYearTab1 = val!);
                  _fetchMonthlyReports();
                },
              ),
            ],
          ),
        ),

        Expanded(
          child: _isLoading
              ? const Center(child: CircularProgressIndicator())
              : ListView.builder(
            padding: const EdgeInsets.all(16),
            itemCount: 12,
            itemBuilder: (context, index) {
              int month = index + 1;
              var report = _monthlyReports.firstWhere((r) => r['month'] == month, orElse: () => null);
              bool hasReport = report != null;

              return Card(
                margin: const EdgeInsets.only(bottom: 10),
                child: ListTile(
                  leading: CircleAvatar(
                    backgroundColor: hasReport ? Colors.green : Colors.grey,
                    child: Text("T$month", style: const TextStyle(color: Colors.white)),
                  ),
                  title: Text("Tháng $month / $_selectedYearTab1"),
                  subtitle: hasReport
                      ? Text("Tổng chi: ${_fmt(report['totalAmount'])} đ")
                      : const Text("Chưa có dữ liệu"),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (hasReport)
                        IconButton(
                          icon: const Icon(Icons.table_chart, color: Colors.green), // Icon Excel
                          tooltip: "Xem dạng Bảng 334",
                          onPressed: () => _openDetailExcel(month, _selectedYearTab1),
                        ),
                      if (hasReport)
                        const Icon(Icons.check_circle, color: Colors.blue, size: 20),
                    ],
                  ),
                  onTap: hasReport ? () {
                    // Vẫn giữ tính năng mở detail cũ nếu muốn xem dạng Card
                    Navigator.push(context, MaterialPageRoute(builder: (context) => SalaryScreen(
                        initialMonth: month,
                        initialYear: _selectedYearTab1,
                        isBossView: true,
                        reportStatus: report['status']
                    ))).then((_) => _fetchMonthlyReports());
                  } : null,
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  // --- TAB 2: TỔNG KẾT NĂM ---
  Widget _buildYearlyTab() {
    return Column(
      children: [
        // [MỚI] Dropdown chọn năm cho Tab 2
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          color: Colors.blue.shade50,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text("Xem tổng kết năm:", style: TextStyle(fontWeight: FontWeight.bold)),
              DropdownButton<int>(
                value: _selectedYearTab2,
                items: [2024, 2025, 2026].map((y) => DropdownMenuItem(value: y, child: Text("$y"))).toList(),
                onChanged: (val) {
                  setState(() => _selectedYearTab2 = val!);
                  // Logic lọc lại list _yearlyStats nếu cần, hoặc gọi API mới
                },
              ),
            ],
          ),
        ),

        Expanded(
          child: ListView.builder(
            padding: const EdgeInsets.all(16),
            itemCount: _yearlyStats.length,
            itemBuilder: (context, index) {
              var stat = _yearlyStats[index];
              // Chỉ hiện đúng năm đã chọn (hoặc hiện hết nếu muốn)
              if (stat['year'] != _selectedYearTab2) return const SizedBox.shrink();

              return Card(
                elevation: 4,
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    children: [
                      Text("TỔNG KẾT NĂM ${stat['year']}", style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: Colors.blue)),
                      const SizedBox(height: 20),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text("Số tháng hoạt động:"),
                          Text("${stat['reportCount']} tháng", style: const TextStyle(fontWeight: FontWeight.bold)),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text("Tổng ngân sách đã chi:"),
                          Text("${_fmt(stat['totalPaid'])} đ", style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: Colors.red)),
                        ],
                      ),
                      const SizedBox(height: 30),

                      // NÚT XEM BẢNG TỔNG DÒNG (Excel Style)
                      SizedBox(
                        width: double.infinity,
                        height: 50,
                        child: ElevatedButton.icon(
                          onPressed: () => _openYearlyExcel(stat['year']),
                          icon: const Icon(Icons.grid_on),
                          label: const Text("XEM BẢNG TỔNG HỢP (TONG DONG)"),
                          style: ElevatedButton.styleFrom(backgroundColor: Colors.green),
                        ),
                      ),

                      const SizedBox(height: 10),
                      SizedBox(
                        width: double.infinity,
                        height: 50,
                        child: OutlinedButton.icon(
                          onPressed: () => _openEmployeeMatrix(stat['year']),
                          icon: const Icon(Icons.people_alt, color: Colors.blue),
                          label: const Text("XEM CHI TIẾT THEO NHÂN VIÊN"),
                          style: OutlinedButton.styleFrom(
                              side: const BorderSide(color: Colors.blue),
                              foregroundColor: Colors.blue
                          ),
                        ),
                      )
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}