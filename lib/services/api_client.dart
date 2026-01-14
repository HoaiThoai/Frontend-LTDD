import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:shared_preferences/shared_preferences.dart';

class ApiClient {
  // [LƯU Ý] Conveyor đổi link liên tục.
  // Nếu đang gấp, cậu paste thẳng link mới vào chỗ dấu "" dưới đây để test cho lẹ, khỏi qua .env
  final String baseUrl = dotenv.env['BASE_URL'] ?? "HÃY_DÁN_LINK_CONVEYOR_MỚI_VÀO_ĐÂY_NẾU_CẦN";

  // Hàm lấy Header
  Future<Map<String, String>> _getHeaders() async {
    SharedPreferences prefs = await SharedPreferences.getInstance();
    String? token = prefs.getString('jwt_token');
    return {
      'Content-Type': 'application/json',
      if (token != null) 'Authorization': 'Bearer $token',
    };
  }

  // 1. Hàm POST (Có Log lỗi)
  Future<http.Response> post(String endpoint, dynamic body, {Map<String, String>? customHeaders}) async {
    final uri = Uri.parse('$baseUrl$endpoint');

    // [DEBUG] In ra để xem đang gọi đi đâu
    print("------------------------------------------------");
    print(" Đang gọi API: $uri");

    SharedPreferences prefs = await SharedPreferences.getInstance();
    String? token = prefs.getString('jwt_token');

    Map<String, String> headers = {
      "Content-Type": "application/json",
      if (token != null) "Authorization": "Bearer $token",
    };

    if (customHeaders != null) {
      headers.addAll(customHeaders);
    }

    try {
      final response = await http.post(
        uri,
        headers: headers,
        body: jsonEncode(body),
      );

      // [DEBUG] In ra kết quả server trả về
      print(" Status Code: ${response.statusCode}");
      print(" Body: ${response.body}");
      print("------------------------------------------------");

      return response;
    } catch (e) {
      print("LỖI KẾT NỐI: $e");
      // Trả về lỗi giả để App không bị Crash
      return http.Response('{"message": "Lỗi kết nối server: $e"}', 500);
    }
  }

  // 2. Hàm GET
  Future<http.Response> get(String endpoint) async {
    final uri = Uri.parse('$baseUrl$endpoint');
    print(" GET: $uri");

    final headers = await _getHeaders();
    final response = await http.get(uri, headers: headers);

    print(" Status: ${response.statusCode}");
    return response;
  }

  // 3. Hàm PUT
  Future<http.Response> put(String endpoint, dynamic body) async {
    final headers = await _getHeaders();
    return await http.put(
      Uri.parse('$baseUrl$endpoint'),
      headers: headers,
      body: jsonEncode(body),
    );
  }

  // 4. Hàm DELETE
  Future<http.Response> delete(String endpoint) async {
    final headers = await _getHeaders();
    return await http.delete(
      Uri.parse('$baseUrl$endpoint'),
      headers: headers,
    );
  }
}