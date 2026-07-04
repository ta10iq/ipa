import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:crypto/crypto.dart';
import 'api_service.dart';

class AuthService extends ChangeNotifier {
  bool _isLoggedIn = false;
  Map<String, dynamic>? _teacherData;

  bool get isLoggedIn => _isLoggedIn;
  Map<String, dynamic>? get teacherData => _teacherData;

  final _db = Supabase.instance.client;

  static String _hashPassword(String password) {
    return sha256.convert(utf8.encode(password)).toString();
  }

  Future<void> checkLogin() async {
    final data = await ApiService.getTeacherData();
    if (data != null) {
      _isLoggedIn = true;
      _teacherData = data;
      notifyListeners();
    }
  }

  Future<Map<String, dynamic>> login(String email, String password) async {
    try {
      final teacher = await _db
          .from('teachers')
          .select()
          .eq('email', email)
          .maybeSingle();

      if (teacher == null) {
        return {'status': false, 'message': 'البريد الإلكتروني غير مسجل'};
      }

      final hashedInput = _hashPassword(password);

      if (teacher['password_hash'] != hashedInput) {
        return {'status': false, 'message': 'كلمة المرور غير صحيحة'};
      }

      if (teacher['status'] == 'blocked') {
        return {'status': false, 'message': 'تم حظر حسابك'};
      }

      _teacherData = {
        'teacher_id': teacher['id'] as int,
        'full_name': teacher['full_name'] ?? '',
        'email': teacher['email'] ?? '',
        'phone': teacher['phone'] ?? '',
        'profile_image': teacher['profile_image'] ?? '',
      };
      await ApiService.saveTeacherData(_teacherData!);
      _isLoggedIn = true;
      notifyListeners();

      return {'status': true, 'message': 'تم تسجيل الدخول بنجاح'};
    } catch (e) {
      return {'status': false, 'message': 'خطأ في الاتصال: $e'};
    }
  }

  Future<Map<String, dynamic>> register(
      String name, String email, String phone, String password) async {
    try {
      // Check if email already exists
      final existing = await _db
          .from('teachers')
          .select('id')
          .eq('email', email)
          .maybeSingle();

      if (existing != null) {
        return {'status': false, 'message': 'البريد الإلكتروني مسجل مسبقاً'};
      }

      final result = await _db.from('teachers').insert({
        'full_name': name,
        'email': email,
        'phone': phone,
        'password_hash': _hashPassword(password),
        'profile_image': '',
        'status': 'active',
      }).select().single();

      _teacherData = {
        'teacher_id': result['id'] as int,
        'full_name': name,
        'email': email,
        'phone': phone,
      };
      await ApiService.saveTeacherData(_teacherData!);
      _isLoggedIn = true;
      notifyListeners();

      return {'status': true, 'message': 'تم إنشاء الحساب بنجاح'};
    } catch (e) {
      return {'status': false, 'message': 'خطأ في إنشاء الحساب: $e'};
    }
  }

  Future<void> logout() async {
    await ApiService.clearAuth();
    _isLoggedIn = false;
    _teacherData = null;
    notifyListeners();
  }
}
