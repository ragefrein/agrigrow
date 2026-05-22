import 'dart:convert';
import 'dart:io';
import 'package:http/http.dart' as http;
import 'auth_service.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';

class ApiService {
  final AuthService _authService = AuthService();
  // Ensure BACKEND_URL is in api.env (e.g. http://10.0.2.2:8000 for Android emulator)
  String get baseUrl => dotenv.env['BACKEND_URL'] ?? 'http://127.0.0.1:8000';

  Future<bool> checkScanLimit() async {
    final token = await _authService.getIdToken();
    if (token == null) return false;

    try {
      final response = await http.post(
        Uri.parse('$baseUrl/scan/check-limit'),
        headers: {
          'Authorization': 'Bearer $token',
          'Content-Type': 'application/json',
        },
      );

      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        return data['allowed'] == true;
      }
      return false;
    } catch (e) {
      print("Error checking scan limit: $e");
      return false; 
    }
  }

  Future<Map<String, dynamic>?> analyzeImage(File imageFile, bool isPremium) async {
    final token = await _authService.getIdToken();
    if (token == null) return null;

    try {
      var request = http.MultipartRequest(
        'POST',
        Uri.parse('$baseUrl/scan/analyze'),
      );

      request.headers['Authorization'] = 'Bearer $token';
      request.fields['is_premium'] = isPremium.toString();
      request.files.add(await http.MultipartFile.fromPath('file', imageFile.path));

      var streamedResponse = await request.send();
      var response = await http.Response.fromStream(streamedResponse);

      if (response.statusCode == 200) {
        return json.decode(response.body);
      } else {
        print("Backend Analysis Error: \${response.statusCode} - \${response.body}");
        return null;
      }
    } catch (e) {
      print("Network error during analysis: \$e");
      return null;
    }
  }
  Future<Map<String, dynamic>?> createDokuPayment(String plan) async {
    final token = await _authService.getIdToken();
    if (token == null) return null;

    try {
      final response = await http.post(
        Uri.parse('$baseUrl/payment/create'),
        headers: {
          'Authorization': 'Bearer $token',
          'Content-Type': 'application/json',
        },
        body: json.encode({'plan': plan}),
      );

      if (response.statusCode == 200) {
        return json.decode(response.body);
      }

      print('DOKU create error: ${response.statusCode} - ${response.body}');
      return null;
    } catch (e) {
      print('Error creating DOKU payment: $e');
      return null;
    }
  }

  Future<bool> verifyDokuPayment(String orderId) async {
    final token = await _authService.getIdToken();
    if (token == null) return false;

    try {
      final response = await http.get(
        Uri.parse('$baseUrl/payment/verify/$orderId'),
        headers: {
          'Authorization': 'Bearer $token',
          'Content-Type': 'application/json',
        },
      );

      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        return data['is_premium'] == true;
      }

      print('DOKU verify error: ${response.statusCode} - ${response.body}');
      return false;
    } catch (e) {
      print('Error verifying DOKU payment: $e');
      return false;
    }
  }

  Future<bool> updateDisplayName(String displayName) async {
    final token = await _authService.getIdToken();
    if (token == null) return false;

    try {
      final response = await http.post(
        Uri.parse('$baseUrl/user/update-profile'),
        headers: {
          'Authorization': 'Bearer $token',
          'Content-Type': 'application/json',
        },
        body: json.encode({'display_name': displayName}),
      );

      if (response.statusCode == 200) {
        return true;
      }

      print('Update display name error: ${response.statusCode} - ${response.body}');
      return false;
    } catch (e) {
      print('Error updating display name: $e');
      return false;
    }
  }

  Future<bool> isPremium() async {
    final status = await getUserStatus();
    if (status == null) return false;
    final plan = status['subscription_plan']?.toString() ?? '';
    return status['is_premium'] == true || plan.isNotEmpty;
  }

  Future<Map<String, dynamic>?> createPlantEntry({
    required String plantType,
    required String plantingDate,
    required double latitude,
    required double longitude,
    required double elevation,
    required String farmerName,
    required double landArea,
  }) async {
    final token = await _authService.getIdToken();
    if (token == null) return null;

    try {
      final response = await http.post(
        Uri.parse('$baseUrl/plants'),
        headers: {
          'Authorization': 'Bearer $token',
          'Content-Type': 'application/json',
        },
        body: json.encode({
          'plant_type': plantType,
          'planting_date': plantingDate,
          'latitude': latitude,
          'longitude': longitude,
          'elevation': elevation,
          'farmer_name': farmerName,
          'land_area_m2': landArea,
        }),
      );

      if (response.statusCode == 200) {
        return json.decode(response.body);
      }

      print('Create plant error: ${response.statusCode} - ${response.body}');
      return null;
    } catch (e) {
      print('Error creating plant entry: $e');
      return null;
    }
  }

  Future<Map<String, dynamic>?> updatePlantEntry({
    required String plantId,
    String? plantType,
    String? plantingDate,
    double? latitude,
    double? longitude,
    double? elevation,
    String? farmerName,
    double? landArea,
  }) async {
    final token = await _authService.getIdToken();
    if (token == null) return null;

    final body = <String, dynamic>{};
    if (plantType != null) body['plant_type'] = plantType;
    if (plantingDate != null) body['planting_date'] = plantingDate;
    if (latitude != null) body['latitude'] = latitude;
    if (longitude != null) body['longitude'] = longitude;
    if (elevation != null) body['elevation'] = elevation;
    if (farmerName != null) body['farmer_name'] = farmerName;
    if (landArea != null) body['land_area_m2'] = landArea;

    if (body.isEmpty) return null;

    try {
      final response = await http.patch(
        Uri.parse('$baseUrl/plants/$plantId'),
        headers: {
          'Authorization': 'Bearer $token',
          'Content-Type': 'application/json',
        },
        body: json.encode(body),
      );

      if (response.statusCode == 200) {
        return json.decode(response.body);
      }

      print('Update plant error: ${response.statusCode} - ${response.body}');
      return null;
    } catch (e) {
      print('Error updating plant entry: $e');
      return null;
    }
  }

  Future<bool> deletePlantEntry({
    required String plantId,
  }) async {
    final token = await _authService.getIdToken();
    if (token == null) return false;

    try {
      final response = await http.delete(
        Uri.parse('$baseUrl/plants/$plantId'),
        headers: {
          'Authorization': 'Bearer $token',
          'Content-Type': 'application/json',
        },
      );

      if (response.statusCode == 200) {
        return true;
      }

      print('Delete plant error: ${response.statusCode} - ${response.body}');
      return false;
    } catch (e) {
      print('Error deleting plant entry: $e');
      return false;
    }
  }

  Future<Map<String, dynamic>?> addActivityLog({
    required String plantId,
    required DateTime date,
    required String activity,
  }) async {
    final token = await _authService.getIdToken();
    if (token == null) return null;

    try {
      final response = await http.post(
        Uri.parse('$baseUrl/plants/$plantId/activity_logs'),
        headers: {
          'Authorization': 'Bearer $token',
          'Content-Type': 'application/json',
        },
        body: json.encode({
          'date': date.toIso8601String().split('T').first,
          'activity': activity,
        }),
      );

      if (response.statusCode == 200) {
        return json.decode(response.body);
      }

      print('Create activity error: ${response.statusCode} - ${response.body}');
      return null;
    } catch (e) {
      print('Error creating activity log: $e');
      return null;
    }
  }

  Future<Map<String, dynamic>?> getUserStatus() async {
    final token = await _authService.getIdToken();
    if (token == null) return null;

    try {
      final response = await http.get(
        Uri.parse('$baseUrl/user/status'),
        headers: {
          'Authorization': 'Bearer $token',
          'Content-Type': 'application/json',
        },
      );

      if (response.statusCode == 200) {
        return json.decode(response.body);
      }

      print('Get user status error: ${response.statusCode} - ${response.body}');
      return null;
    } catch (e) {
      print('Error fetching user status: $e');
      return null;
    }
  }
}

