import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:intl/date_symbol_data_local.dart'; // Hỗ trợ format ngày tháng VN
import 'screens/kiosk_home_screen.dart'; // Màn hình Kiosk mới

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized(); // Đảm bảo binding
  await dotenv.load(fileName: ".env");
  await initializeDateFormatting('vi_VN', null); // Khởi tạo format ngày tiếng Việt

  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'Hệ thống Chấm công',
      theme: ThemeData(
        primarySwatch: Colors.blue,
        scaffoldBackgroundColor: Colors.grey.shade100, // Màu nền nhẹ nhàng
      ),
      home: const KioskHomeScreen(), // <--- Vào thẳng Kiosk
    );
  }
}