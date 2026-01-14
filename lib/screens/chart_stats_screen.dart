import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:fl_chart/fl_chart.dart'; // Đảm bảo đã thêm fl_chart vào pubspec.yaml
import '../services/api_client.dart';

class ChartStatsScreen extends StatefulWidget {
  const ChartStatsScreen({super.key});

  @override
  State<ChartStatsScreen> createState() => _ChartStatsScreenState();
}

class _ChartStatsScreenState extends State<ChartStatsScreen> {
  final ApiClient _apiClient = ApiClient();

  int _selectedYear = 2026; // Mặc định năm hiện tại
  bool _isLoading = true;
  List<dynamic> _chartData = [];

  @override
  void initState() {
    super.initState();
    _fetchChartData();
  }

  Future<void> _fetchChartData() async {
    setState(() => _isLoading = true);
    try {
      // Gọi API mới vừa viết
      final response = await _apiClient.get('StatisticsApi/monthly-attendance?year=$_selectedYear');

      if (response.statusCode == 200) {
        setState(() {
          _chartData = jsonDecode(response.body);
        });
      }
    } catch (e) {
      print("Lỗi chart: $e");
    } finally {
      setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text("Biểu đồ Chấm công"),
        actions: [
          // Dropdown chọn năm
          DropdownButton<int>(
            dropdownColor: Colors.blue,
            style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
            value: _selectedYear,
            items: [2024, 2025, 2026].map((y) => DropdownMenuItem(value: y, child: Text("$y"))).toList(),
            onChanged: (val) {
              if (val != null) {
                setState(() => _selectedYear = val);
                _fetchChartData();
              }
            },
          ),
          const SizedBox(width: 15),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          children: [
            const Text("Thống kê tình trạng đi làm (12 Tháng)",
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            const SizedBox(height: 20),

            // CHÚ THÍCH MÀU
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                _buildLegend(Colors.green, "Đúng giờ"),
                const SizedBox(width: 15),
                _buildLegend(Colors.orange, "Đi muộn"),
                const SizedBox(width: 15),
                _buildLegend(Colors.red, "Vắng"),
              ],
            ),
            const SizedBox(height: 20),

            // BIỂU ĐỒ CỘT
            Expanded(
              child: BarChart(
                BarChartData(
                  alignment: BarChartAlignment.spaceAround,
                  maxY: _calculateMaxY(), // Tự động tính chiều cao
                  barTouchData: BarTouchData(
                    touchTooltipData: BarTouchTooltipData(
                      getTooltipItem: (group, groupIndex, rod, rodIndex) {
                        String status = rodIndex == 0 ? "Đúng giờ" : (rodIndex == 1 ? "Đi muộn" : "Vắng");
                        return BarTooltipItem(
                          '$status\n',
                          const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 14),
                          children: [TextSpan(text: (rod.toY).toInt().toString())],
                        );
                      },
                    ),
                  ),
                  titlesData: FlTitlesData(
                    show: true,
                    bottomTitles: AxisTitles(
                      sideTitles: SideTitles(
                        showTitles: true,
                        getTitlesWidget: (value, meta) {
                          int index = value.toInt();
                          if (index >= 0 && index < _chartData.length) {
                            return Text(_chartData[index]['month'], style: const TextStyle(fontSize: 10));
                          }
                          return const Text('');
                        },
                      ),
                    ),
                    leftTitles: const AxisTitles(sideTitles: SideTitles(showTitles: true, reservedSize: 40)),
                    topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                    rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                  ),
                  borderData: FlBorderData(show: false),
                  barGroups: _chartData.asMap().entries.map((entry) {
                    int idx = entry.key;
                    var data = entry.value;
                    return BarChartGroupData(
                      x: idx,
                      barRods: [
                        BarChartRodData(toY: (data['onTime'] as int).toDouble(), color: Colors.green, width: 8),
                        BarChartRodData(toY: (data['late'] as int).toDouble(), color: Colors.orange, width: 8),
                        BarChartRodData(toY: (data['absent'] as int).toDouble(), color: Colors.red, width: 8),
                      ],
                    );
                  }).toList(),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  double _calculateMaxY() {
    double max = 0;
    for (var item in _chartData) {
      double total = (item['onTime'] + item['late'] + item['absent']).toDouble();
      if (total > max) max = total;
    }
    return max == 0 ? 100 : max + 20; // Thêm khoảng trống ở trên
  }

  Widget _buildLegend(Color color, String text) {
    return Row(
      children: [
        Container(width: 12, height: 12, color: color),
        const SizedBox(width: 5),
        Text(text),
      ],
    );
  }
}