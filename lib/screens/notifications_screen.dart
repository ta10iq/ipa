import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../config/theme.dart';
import '../services/auth_service.dart';

class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key});

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  List<Map<String, dynamic>> _notifications = [];
  List<Map<String, dynamic>> _courses = [];
  List<Map<String, dynamic>> _students = [];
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
      // Load notifications sent by this teacher
      final notifRows = await _db
          .from('notifications')
          .select()
          .eq('teacher_id', _teacherId)
          .order('id', ascending: false);

      _notifications = notifRows.map<Map<String, dynamic>>((row) {
        final data = Map<String, dynamic>.from(row);
        data['notification_id'] = data['id'];
        // Format created_at timestamp
        final createdAt = data['created_at'];
        if (createdAt != null && createdAt is String) {
          try {
            final dt = DateTime.parse(createdAt);
            data['created_at_formatted'] =
                '${dt.year}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')} ${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';
          } catch (_) {
            data['created_at_formatted'] = '';
          }
        } else {
          data['created_at_formatted'] = '';
        }
        return data;
      }).toList();

      // Load courses for dropdown
      final coursesRows = await _db
          .from('courses')
          .select('id, title')
          .eq('teacher_id', _teacherId);
      _courses = coursesRows.map<Map<String, dynamic>>((row) {
        final data = Map<String, dynamic>.from(row);
        data['course_id'] = data['id'];
        return data;
      }).toList();

      // Load students enrolled in teacher's courses
      final courseIds = _courses.map<int>((c) => c['course_id'] as int).toList();
      final Set<int> studentIds = {};
      if (courseIds.isNotEmpty) {
        final enrollRows = await _db
            .from('enrollments')
            .select('student_id')
            .inFilter('course_id', courseIds)
            .eq('status', 'active');
        for (final row in enrollRows) {
          final sid = row['student_id'];
          if (sid != null) {
            studentIds.add(sid is int ? sid : int.parse(sid.toString()));
          }
        }
      }

      final List<Map<String, dynamic>> students = [];
      if (studentIds.isNotEmpty) {
        final studentRows = await _db
            .from('students')
            .select('id, full_name')
            .inFilter('id', studentIds.toList());
        for (final row in studentRows) {
          final data = Map<String, dynamic>.from(row);
          data['student_id'] = data['id'];
          students.add(data);
        }
      }
      _students = students;
    } catch (_) {}
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _sendNotification() async {
    final titleCtrl = TextEditingController();
    final bodyCtrl = TextEditingController();
    String targetType = 'all';
    int? courseId;
    int? studentId;

    final result = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('إرسال إشعار'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(controller: titleCtrl, decoration: const InputDecoration(labelText: 'عنوان الإشعار *')),
                const SizedBox(height: 12),
                TextField(controller: bodyCtrl, maxLines: 3, decoration: const InputDecoration(labelText: 'نص الإشعار *')),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: targetType,
                  decoration: const InputDecoration(labelText: 'إرسال إلى'),
                  items: const [
                    DropdownMenuItem(value: 'all', child: Text('جميع الطلاب')),
                    DropdownMenuItem(value: 'course', child: Text('طلاب دورة محددة')),
                    DropdownMenuItem(value: 'student', child: Text('طالب محدد')),
                  ],
                  onChanged: (v) => setDialogState(() {
                    targetType = v!;
                    courseId = null;
                    studentId = null;
                  }),
                ),
                if (targetType == 'course' && _courses.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  DropdownButtonFormField<int>(
                    initialValue: courseId,
                    decoration: const InputDecoration(labelText: 'اختر الدورة'),
                    items: _courses.map((c) => DropdownMenuItem(
                      value: c['course_id'] as int,
                      child: Text(c['title'] ?? '', overflow: TextOverflow.ellipsis),
                    )).toList(),
                    onChanged: (v) => setDialogState(() => courseId = v),
                  ),
                ],
                if (targetType == 'student' && _students.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  DropdownButtonFormField<int>(
                    initialValue: studentId,
                    decoration: const InputDecoration(labelText: 'اختر الطالب'),
                    items: _students.map((s) => DropdownMenuItem(
                      value: s['student_id'] as int,
                      child: Text(s['full_name'] ?? '', overflow: TextOverflow.ellipsis),
                    )).toList(),
                    onChanged: (v) => setDialogState(() => studentId = v),
                  ),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
            ElevatedButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('إرسال')),
          ],
        ),
      ),
    );

    if (result == true && titleCtrl.text.trim().isNotEmpty && bodyCtrl.text.trim().isNotEmpty) {
      try {
        final notifData = <String, dynamic>{
          'teacher_id': _teacherId,
          'title': titleCtrl.text.trim(),
          'body': bodyCtrl.text.trim(),
          'target_type': targetType,
          'course_id': courseId,
          'student_id': studentId,
          'is_read': false,
        };

        await _db.from('notifications').insert(notifData);

        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('تم إرسال الإشعار بنجاح'),
              backgroundColor: AppTheme.successColor,
            ),
          );
          _loadData();
        }
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('خطأ: $e'),
              backgroundColor: AppTheme.errorColor,
            ),
          );
        }
      }
    }
  }

  String _targetArabic(String type) {
    switch (type) {
      case 'all': return 'جميع الطلاب';
      case 'course': return 'دورة محددة';
      case 'student': return 'طالب محدد';
      default: return type;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('الإشعارات')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _sendNotification,
        backgroundColor: AppTheme.primaryColor,
        icon: const Icon(Icons.send, color: Colors.white),
        label: const Text('إرسال إشعار', style: TextStyle(color: Colors.white)),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _notifications.isEmpty
              ? const Center(child: Text('لا توجد إشعارات', style: TextStyle(fontSize: 18, color: AppTheme.textSecondary)))
              : RefreshIndicator(
                  onRefresh: _loadData,
                  child: ListView.builder(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 80),
                    itemCount: _notifications.length,
                    itemBuilder: (context, index) {
                      final n = _notifications[index];
                      return Card(
                        margin: const EdgeInsets.only(bottom: 10),
                        child: ListTile(
                          contentPadding: const EdgeInsets.all(16),
                          leading: CircleAvatar(
                            backgroundColor: Colors.purple.withValues(alpha: 0.1),
                            child: const Icon(Icons.notifications, color: Colors.purple),
                          ),
                          title: Text(n['title'] ?? '', style: const TextStyle(fontWeight: FontWeight.bold)),
                          subtitle: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const SizedBox(height: 4),
                              Text(n['body'] ?? '', maxLines: 2, overflow: TextOverflow.ellipsis),
                              const SizedBox(height: 8),
                              Row(
                                children: [
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                    decoration: BoxDecoration(
                                      color: Colors.purple.withValues(alpha: 0.1),
                                      borderRadius: BorderRadius.circular(4),
                                    ),
                                    child: Text(
                                      _targetArabic(n['target_type'] ?? ''),
                                      style: const TextStyle(fontSize: 11, color: Colors.purple),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Text(n['created_at_formatted'] ?? '', style: const TextStyle(fontSize: 11, color: AppTheme.textSecondary)),
                                ],
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
    );
  }
}
