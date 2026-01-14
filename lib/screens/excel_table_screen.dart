import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

class ExcelTableScreen extends StatelessWidget {
  final String title;
  final List<String> columns; // Tên cột
  final List<List<String>> rows; // Dữ liệu dòng
  final List<double>? columnWidths; // Độ rộng cột (tùy chọn)

  const ExcelTableScreen({
    super.key,
    required this.title,
    required this.columns,
    required this.rows,
    this.columnWidths,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(title),
        backgroundColor: Colors.green[700], // Màu xanh Excel
        actions: [
          IconButton(
            icon: const Icon(Icons.download),
            onPressed: () {
              ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text("Tính năng Xuất file .xlsx đang phát triển!"))
              );
            },
          )
        ],
      ),
      body: SingleChildScrollView(
        scrollDirection: Axis.vertical,
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal, // Cuộn ngang như Excel
          child: DataTable(
            border: TableBorder.all(color: Colors.grey.shade400), // Kẻ khung
            headingRowColor: MaterialStateProperty.all(Colors.green.shade100), // Màu nền header
            columns: columns.map((col) => DataColumn(
              label: Text(col, style: const TextStyle(fontWeight: FontWeight.bold)),
            )).toList(),
            rows: rows.map((row) => DataRow(
              cells: row.asMap().entries.map((entry) {
                return DataCell(
                    SizedBox(
                      // Nếu có config width thì dùng, ko thì mặc định
                      width: (columnWidths != null && entry.key < columnWidths!.length)
                          ? columnWidths![entry.key]
                          : null,
                      child: Text(entry.value),
                    )
                );
              }).toList(),
            )).toList(),
          ),
        ),
      ),
    );
  }
}