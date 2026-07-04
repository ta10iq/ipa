import 'dart:convert';
import 'dart:typed_data';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class ApiService {
  static Future<void> saveTeacherData(Map<String, dynamic> data) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('teacher_data', jsonEncode(data));
  }

  static Future<Map<String, dynamic>?> getTeacherData() async {
    final prefs = await SharedPreferences.getInstance();
    final data = prefs.getString('teacher_data');
    if (data != null) return jsonDecode(data);
    return null;
  }

  static Future<int?> getTeacherId() async {
    final data = await getTeacherData();
    if (data == null) return null;
    final id = data['teacher_id'];
    if (id is int) return id;
    if (id is String) return int.tryParse(id);
    return null;
  }

  static Future<void> clearAuth() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('teacher_data');
  }

  /// Upload file bytes to Supabase Storage and return public URL
  static Future<String> uploadToStorage(
    String path,
    Uint8List fileBytes,
    String fileName,
  ) async {
    final ext = fileName.split('.').last.toLowerCase();
    final safeName = '${DateTime.now().millisecondsSinceEpoch}.$ext';
    final supabase = Supabase.instance.client;
    final storagePath = '$path/$safeName';
    await supabase.storage.from('uploads').uploadBinary(
      storagePath,
      fileBytes,
      fileOptions: FileOptions(contentType: _getContentType(fileName)),
    );
    return supabase.storage.from('uploads').getPublicUrl(storagePath);
  }

  static String _getContentType(String fileName) {
    final ext = fileName.split('.').last.toLowerCase();
    switch (ext) {
      case 'mp4':
      case 'mov':
      case 'avi':
        return 'video/$ext';
      case 'jpg':
      case 'jpeg':
        return 'image/jpeg';
      case 'png':
        return 'image/png';
      case 'gif':
        return 'image/gif';
      case 'pdf':
        return 'application/pdf';
      case 'doc':
      case 'docx':
        return 'application/msword';
      default:
        return 'application/octet-stream';
    }
  }
}
