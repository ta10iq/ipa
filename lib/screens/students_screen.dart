import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../config/theme.dart';
import '../services/auth_service.dart';

class StudentsScreen extends StatefulWidget {
  const StudentsScreen({super.key});

  @override
  State<StudentsScreen> createState() => _StudentsScreenState();
}

class _StudentsScreenState extends State<StudentsScreen> {
  List<Map<String, dynamic>> _students = [];
  List<Map<String, dynamic>> _enrollments = [];
  List<Map<String, dynamic>> _courses = [];
  bool _loading = true;
  final _db = Supabase.instance.client;

  int get _teacherId {
    final tid = context.read<AuthService>().teacherData?['teacher_id'];
    if (tid is int) return tid;
    return int.tryParse(tid?.toString() ?? '') ?? 0;
  }

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() => _loading = true);
    try {
      // Get teacher's courses
      final coursesRows = await _db
          .from('courses')
          .select('id, title')
          .eq('teacher_id', _teacherId);

      final courseIds = coursesRows.map<int>((c) => c['id'] as int).toList();
      final courseMap = <int, String>{};
      for (final c in coursesRows) {
        courseMap[c['id'] as int] = c['title'] ?? '';
      }

      if (courseIds.isEmpty) {
        _students = [];
        _enrollments = [];
        if (mounted) setState(() => _loading = false);
        return;
      }

      // Get enrollments for teacher's courses
      final enrollRows = await _db
          .from('enrollments')
          .select()
          .inFilter('course_id', courseIds);

      final List<Map<String, dynamic>> allEnrollments = [];
      final Set<int> studentIds = {};

      for (final row in enrollRows) {
        final data = Map<String, dynamic>.from(row);
        data['enrollment_id'] = data['id'];
        final cid = data['course_id'];
        data['course_title'] =
            courseMap[cid is int ? cid : int.tryParse(cid.toString())] ?? '';
        allEnrollments.add(data);
        final sid = data['student_id'];
        if (sid != null) {
          studentIds.add(sid is int ? sid : int.parse(sid.toString()));
        }
      }

      // Load student details
      final List<Map<String, dynamic>> students = [];
      final devicesByStudent = <int, List<Map<String, dynamic>>>{};
      if (studentIds.isNotEmpty) {
        final deviceRows = await _db
            .from('student_devices')
            .select()
            .inFilter('student_id', studentIds.toList());
        for (final row in deviceRows) {
          final data = Map<String, dynamic>.from(row);
          final sidRaw = data['student_id'];
          final sid = sidRaw is int ? sidRaw : int.tryParse(sidRaw.toString());
          if (sid == null) continue;
          devicesByStudent.putIfAbsent(sid, () => []).add(data);
        }
      }

      if (studentIds.isNotEmpty) {
        final studentRows = await _db
            .from('students')
            .select()
            .inFilter('id', studentIds.toList());

        for (final row in studentRows) {
          final data = Map<String, dynamic>.from(row);
          data['student_id'] = data['id'];

          // Count active courses for this student
          final sid = data['id'];
          final activeCourses = allEnrollments
              .where((e) => e['student_id'] == sid && e['status'] == 'active')
              .length;
          final sidInt = sid is int ? sid : int.tryParse(sid.toString()) ?? 0;
          final devices = devicesByStudent[sidInt] ?? [];
          final activeDevices = devices
              .where((d) => d['status'] == 'active')
              .length;
          devices.sort(
            (a, b) => (b['last_login_at'] ?? b['created_at'] ?? '')
                .toString()
                .compareTo(
                  (a['last_login_at'] ?? a['created_at'] ?? '').toString(),
                ),
          );
          data['active_courses'] = activeCourses;
          data['device_count'] = devices.length;
          data['active_device_count'] = activeDevices;
          data['last_device_seen'] = devices.isNotEmpty
              ? (devices.first['last_login_at'] ?? devices.first['created_at'])
              : null;
          students.add(data);
        }
      }

      // Resolve student names in enrollments
      for (final enrollment in allEnrollments) {
        final sid = enrollment['student_id'];
        final sidInt = sid is int ? sid : int.tryParse(sid.toString());
        final student = students.firstWhere(
          (s) => s['student_id'] == sidInt,
          orElse: () => {'full_name': 'غير معروف'},
        );
        enrollment['full_name'] = student['full_name'] ?? 'غير معروف';
      }

      _students = students;
      _enrollments = allEnrollments;
    } catch (_) {}
    await _loadCourses();
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _loadCourses() async {
    try {
      final rows = await _db
          .from('courses')
          .select('id, title')
          .eq('teacher_id', _teacherId);
      _courses = rows.map<Map<String, dynamic>>((r) {
        final d = Map<String, dynamic>.from(r);
        d['course_id'] = d['id'];
        return d;
      }).toList();
    } catch (_) {}
  }

  String _generateRandomCode() {
    const chars = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
    final random = Random.secure();
    return List.generate(8, (_) => chars[random.nextInt(chars.length)]).join();
  }

  Future<void> _quickGenerateCode(Map<String, dynamic> student) async {
    if (_courses.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('يجب إنشاء دورة أولاً'),
          backgroundColor: AppTheme.warningColor,
        ),
      );
      return;
    }

    int? selectedCourseId;

    final result = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('توليد كود سريع'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                student['full_name'] ?? '',
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: AppTheme.primaryColor,
                ),
              ),
              const SizedBox(height: 16),
              DropdownButtonFormField<int>(
                decoration: const InputDecoration(labelText: 'اختر الدورة *'),
                items: _courses
                    .map(
                      (c) => DropdownMenuItem<int>(
                        value: c['course_id'] as int,
                        child: Text(
                          c['title'] ?? '',
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    )
                    .toList(),
                onChanged: (v) => setDialogState(() => selectedCourseId = v),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('إلغاء'),
            ),
            ElevatedButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('توليد'),
            ),
          ],
        ),
      ),
    );

    if (result == true && selectedCourseId != null) {
      try {
        final code = _generateRandomCode();

        await _db.from('enrollment_codes').insert({
          'code': code,
          'teacher_id': _teacherId,
          'course_id': selectedCourseId,
          'student_id': student['student_id'],
          'student_name': student['full_name'] ?? '',
          'student_phone': student['phone'] ?? '',
          'status': 'unused',
          'used_at': null,
          'expires_at': null,
          'notes': 'كود سريع من شاشة الطلاب',
        });

        if (mounted) {
          await showDialog(
            context: context,
            builder: (ctx) => AlertDialog(
              title: const Text('تم توليد الكود بنجاح'),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: AppTheme.primaryColor.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: AppTheme.primaryColor.withValues(alpha: 0.3),
                      ),
                    ),
                    child: Text(
                      code,
                      style: const TextStyle(
                        fontSize: 28,
                        fontWeight: FontWeight.bold,
                        color: AppTheme.primaryColor,
                        letterSpacing: 4,
                      ),
                      textAlign: TextAlign.center,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'كود للطالب: ${student['full_name'] ?? ''}',
                    style: const TextStyle(color: AppTheme.textSecondary),
                  ),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () {
                    Clipboard.setData(ClipboardData(text: code));
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('تم نسخ الكود'),
                        backgroundColor: AppTheme.successColor,
                      ),
                    );
                  },
                  child: const Text('نسخ الكود'),
                ),
                ElevatedButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: const Text('حسناً'),
                ),
              ],
            ),
          );
        }
      } catch (_) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('حدث خطأ أثناء توليد الكود'),
              backgroundColor: AppTheme.errorColor,
            ),
          );
        }
      }
    }
  }

  Future<void> _toggleBlock(Map<String, dynamic> student) async {
    final isBlocked = student['status'] == 'blocked';
    final newStatus = isBlocked ? 'active' : 'blocked';
    final studentId = student['student_id'] as int;
    await _db
        .from('students')
        .update({'status': newStatus})
        .eq('id', studentId);
    _loadData();
  }

  Future<void> _toggleEnrollment(Map<String, dynamic> enrollment) async {
    final isActive = enrollment['status'] == 'active';
    final newStatus = isActive ? 'suspended' : 'active';
    final enrollmentId = enrollment['enrollment_id'] as int;
    await _db
        .from('enrollments')
        .update({'status': newStatus})
        .eq('id', enrollmentId);
    _loadData();
  }

  Future<void> _showDevices(Map<String, dynamic> student) async {
    final studentId = student['student_id'] as int;
    final rows = await _db
        .from('student_devices')
        .select()
        .eq('student_id', studentId)
        .order('last_login_at', ascending: false);
    final devices = rows
        .map<Map<String, dynamic>>((r) => Map<String, dynamic>.from(r))
        .toList();

    if (!mounted) return;

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          return AlertDialog(
            title: Text('أجهزة ${student['full_name'] ?? ''}'),
            content: SizedBox(
              width: double.maxFinite,
              child: devices.isEmpty
                  ? const Text('لا توجد أجهزة مسجلة')
                  : ListView.builder(
                      shrinkWrap: true,
                      itemCount: devices.length,
                      itemBuilder: (context, index) {
                        final d = devices[index];
                        final isActive = d['status'] == 'active';
                        return ListTile(
                          contentPadding: EdgeInsets.zero,
                          leading: Icon(
                            isActive ? Icons.devices : Icons.block,
                            color: isActive
                                ? AppTheme.successColor
                                : AppTheme.errorColor,
                          ),
                          title: Text(
                            d['device_name'] ?? d['device_id'] ?? '-',
                          ),
                          subtitle: Text(
                            '${d['platform'] ?? 'unknown'}\nآخر دخول: ${d['last_login_at'] ?? '-'}',
                            style: const TextStyle(fontSize: 12),
                          ),
                          isThreeLine: true,
                          trailing: TextButton(
                            onPressed: () async {
                              final newStatus = isActive ? 'blocked' : 'active';
                              await _db
                                  .from('student_devices')
                                  .update({'status': newStatus})
                                  .eq('id', d['id']);
                              d['status'] = newStatus;
                              setDialogState(() {});
                              _loadData();
                            },
                            child: Text(isActive ? 'حظر' : 'تفعيل'),
                          ),
                        );
                      },
                    ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('إغلاق'),
              ),
            ],
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('إدارة الطلاب'),
          bottom: const TabBar(
            indicatorColor: Colors.white,
            labelColor: Colors.white,
            unselectedLabelColor: Colors.white70,
            tabs: [
              Tab(text: 'الطلاب', icon: Icon(Icons.people)),
              Tab(text: 'الاشتراكات', icon: Icon(Icons.assignment)),
            ],
          ),
        ),
        body: _loading
            ? const Center(child: CircularProgressIndicator())
            : TabBarView(
                children: [_buildStudentsTab(), _buildEnrollmentsTab()],
              ),
      ),
    );
  }

  Widget _buildStudentsTab() {
    if (_students.isEmpty) {
      return const Center(
        child: Text(
          'لا يوجد طلاب',
          style: TextStyle(fontSize: 18, color: AppTheme.textSecondary),
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: _loadData,
      child: ListView.builder(
        padding: const EdgeInsets.all(16),
        itemCount: _students.length,
        itemBuilder: (context, index) {
          final s = _students[index];
          final isBlocked = s['status'] == 'blocked';
          return Card(
            margin: const EdgeInsets.only(bottom: 10),
            child: ListTile(
              contentPadding: const EdgeInsets.all(12),
              leading: CircleAvatar(
                backgroundColor: isBlocked
                    ? AppTheme.errorColor.withValues(alpha: 0.1)
                    : AppTheme.primaryColor.withValues(alpha: 0.1),
                child: Icon(
                  isBlocked ? Icons.block : Icons.person,
                  color: isBlocked
                      ? AppTheme.errorColor
                      : AppTheme.primaryColor,
                ),
              ),
              title: Text(
                s['full_name'] ?? '',
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
              subtitle: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(s['phone'] ?? '', style: const TextStyle(fontSize: 13)),
                  Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        '${s['active_courses'] ?? 0} دورة',
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppTheme.textSecondary,
                        ),
                      ),
                      Text(
                        '${s['active_device_count'] ?? 0}/${s['device_count'] ?? 0} جهاز',
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppTheme.textSecondary,
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color:
                              (isBlocked
                                      ? AppTheme.errorColor
                                      : AppTheme.successColor)
                                  .withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Text(
                          isBlocked ? 'محظور' : 'نشط',
                          style: TextStyle(
                            fontSize: 10,
                            color: isBlocked
                                ? AppTheme.errorColor
                                : AppTheme.successColor,
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (s['last_device_seen'] != null)
                    Text(
                      'آخر نشاط: ${s['last_device_seen']}',
                      style: const TextStyle(
                        fontSize: 11,
                        color: AppTheme.textSecondary,
                      ),
                    ),
                ],
              ),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    icon: const Icon(Icons.devices, color: Colors.blue),
                    onPressed: () => _showDevices(s),
                    tooltip: 'الأجهزة',
                  ),
                  IconButton(
                    icon: const Icon(
                      Icons.vpn_key,
                      color: AppTheme.primaryColor,
                    ),
                    onPressed: () => _quickGenerateCode(s),
                    tooltip: 'توليد كود سريع',
                  ),
                  IconButton(
                    icon: Icon(
                      isBlocked ? Icons.lock_open : Icons.block,
                      color: isBlocked
                          ? AppTheme.successColor
                          : AppTheme.errorColor,
                    ),
                    onPressed: () => _toggleBlock(s),
                    tooltip: isBlocked ? 'إلغاء الحظر' : 'حظر',
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildEnrollmentsTab() {
    if (_enrollments.isEmpty) {
      return const Center(
        child: Text(
          'لا توجد اشتراكات',
          style: TextStyle(fontSize: 18, color: AppTheme.textSecondary),
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: _loadData,
      child: ListView.builder(
        padding: const EdgeInsets.all(16),
        itemCount: _enrollments.length,
        itemBuilder: (context, index) {
          final e = _enrollments[index];
          final isActive = e['status'] == 'active';
          return Card(
            margin: const EdgeInsets.only(bottom: 10),
            child: ListTile(
              contentPadding: const EdgeInsets.all(12),
              leading: Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color:
                      (isActive ? AppTheme.successColor : AppTheme.warningColor)
                          .withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  isActive ? Icons.check_circle : Icons.pause_circle,
                  color: isActive
                      ? AppTheme.successColor
                      : AppTheme.warningColor,
                ),
              ),
              title: Text(
                e['full_name'] ?? '',
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
              subtitle: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    e['course_title'] ?? '',
                    style: const TextStyle(
                      fontSize: 13,
                      color: AppTheme.primaryColor,
                    ),
                  ),
                  Text(
                    isActive ? 'اشتراك فعال' : 'اشتراك معلق',
                    style: TextStyle(
                      fontSize: 12,
                      color: isActive
                          ? AppTheme.successColor
                          : AppTheme.warningColor,
                    ),
                  ),
                ],
              ),
              trailing: TextButton(
                onPressed: () => _toggleEnrollment(e),
                child: Text(
                  isActive ? 'تعليق' : 'تفعيل',
                  style: TextStyle(
                    color: isActive
                        ? AppTheme.warningColor
                        : AppTheme.successColor,
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
