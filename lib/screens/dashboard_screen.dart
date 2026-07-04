import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../config/theme.dart';
import '../services/auth_service.dart';
import 'courses_screen.dart';
import 'codes_screen.dart';
import 'students_screen.dart';
import 'notifications_screen.dart';

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  Map<String, dynamic> _stats = {};
  bool _loading = true;
  final _db = Supabase.instance.client;

  @override
  void initState() {
    super.initState();
    _loadStats();
  }

  Future<void> _loadStats() async {
    setState(() => _loading = true);
    try {
      final auth = context.read<AuthService>();
      final teacherId = auth.teacherData?['teacher_id'];
      if (teacherId == null) return;
      final int tid = teacherId is int
          ? teacherId
          : int.parse(teacherId.toString());

      // Count courses
      final courses = await _db
          .from('courses')
          .select('id')
          .eq('teacher_id', tid);
      // Get course IDs for further queries
      final courseIds = courses.map<int>((c) => c['id'] as int).toList();

      // Count enrolled students (unique)
      int totalStudents = 0;
      int activeDevices = 0;
      final studentIds = <dynamic>{};
      if (courseIds.isNotEmpty) {
        final enrollments = await _db
            .from('enrollments')
            .select('student_id')
            .inFilter('course_id', courseIds)
            .eq('status', 'active');
        studentIds.addAll(enrollments.map((e) => e['student_id']));
        totalStudents = studentIds.length;

        if (studentIds.isNotEmpty) {
          final devices = await _db
              .from('student_devices')
              .select('id')
              .inFilter('student_id', studentIds.toList())
              .eq('status', 'active');
          activeDevices = devices.length;
        }
      }

      // Count total views (lesson_progress records)
      int totalViews = 0;
      if (courseIds.isNotEmpty) {
        try {
          final views = await _db
              .from('lesson_progress')
              .select('id')
              .inFilter('course_id', courseIds);
          totalViews = views.length;
        } catch (_) {}
      }

      // Count completers (students who completed ALL published lessons in at least one course)
      int totalCompleters = 0;
      if (courseIds.isNotEmpty) {
        try {
          final completedStudents = <dynamic>{};
          for (final courseId in courseIds) {
            final publishedLessons = await _db
                .from('lessons')
                .select('id')
                .eq('course_id', courseId)
                .eq('is_published', true);
            final totalLessons = publishedLessons.length;
            if (totalLessons == 0) continue;

            final completedRecords = await _db
                .from('lesson_progress')
                .select('student_id')
                .eq('course_id', courseId)
                .eq('is_completed', true);

            final studentLessonCount = <dynamic, int>{};
            for (final r in completedRecords) {
              final sid = r['student_id'];
              studentLessonCount[sid] = (studentLessonCount[sid] ?? 0) + 1;
            }
            for (final entry in studentLessonCount.entries) {
              if (entry.value >= totalLessons) {
                completedStudents.add(entry.key);
              }
            }
          }
          totalCompleters = completedStudents.length;
        } catch (_) {}
      }

      // Calculate average progress
      int avgProgress = 0;
      if (courseIds.isNotEmpty) {
        try {
          int totalCompletedLessons = 0;
          int totalPossibleLessons = 0;
          for (final courseId in courseIds) {
            final publishedLessons = await _db
                .from('lessons')
                .select('id')
                .eq('course_id', courseId)
                .eq('is_published', true);
            final lessonCount = publishedLessons.length;
            if (lessonCount == 0) continue;

            final courseEnrollments = await _db
                .from('enrollments')
                .select('student_id')
                .eq('course_id', courseId)
                .eq('status', 'active');
            final enrolledCount = courseEnrollments.length;
            if (enrolledCount == 0) continue;

            final completed = await _db
                .from('lesson_progress')
                .select('id')
                .eq('course_id', courseId)
                .eq('is_completed', true);

            totalCompletedLessons += completed.length;
            totalPossibleLessons += lessonCount * enrolledCount;
          }
          if (totalPossibleLessons > 0) {
            avgProgress = (totalCompletedLessons / totalPossibleLessons * 100)
                .round();
          }
        } catch (_) {}
      }

      // Count used codes
      final usedCodes = await _db
          .from('enrollment_codes')
          .select('id')
          .eq('teacher_id', tid)
          .eq('status', 'used');

      // Count cancelled codes
      final cancelledCodes = await _db
          .from('enrollment_codes')
          .select('id')
          .eq('teacher_id', tid)
          .eq('status', 'cancelled');

      final pendingRequests = await _db
          .from('code_activation_requests')
          .select('id')
          .eq('teacher_id', tid)
          .eq('status', 'pending');

      _stats = {
        'total_students': totalStudents,
        'active_devices': activeDevices,
        'pending_requests': pendingRequests.length,
        'total_views': totalViews,
        'total_completers': totalCompleters,
        'avg_progress': avgProgress,
        'used_codes': usedCodes.length,
        'cancelled_codes': cancelledCodes.length,
      };
    } catch (_) {}
    if (mounted) setState(() => _loading = false);
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthService>();
    final name = auth.teacherData?['full_name'] ?? 'أستاذ';

    return Scaffold(
      appBar: AppBar(
        title: const Text('لوحة التحكم'),
        actions: [
          IconButton(icon: const Icon(Icons.refresh), onPressed: _loadStats),
          IconButton(
            icon: const Icon(Icons.logout),
            onPressed: () => auth.logout(),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _loadStats,
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(24),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [AppTheme.primaryColor, AppTheme.secondaryColor],
                    begin: Alignment.topRight,
                    end: Alignment.bottomLeft,
                  ),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'مرحباً، $name',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 24,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'إدارة الدورات والطلاب',
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.9),
                        fontSize: 16,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),
              const Text(
                'الإحصائيات',
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 12),
              if (_loading)
                const Center(
                  child: Padding(
                    padding: EdgeInsets.all(32),
                    child: CircularProgressIndicator(),
                  ),
                )
              else
                GridView.count(
                  crossAxisCount: 2,
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  crossAxisSpacing: 12,
                  mainAxisSpacing: 12,
                  childAspectRatio: 1.4,
                  children: [
                    _buildStatCard(
                      'الطلاب',
                      '${_stats['total_students'] ?? 0}',
                      Icons.people,
                      Colors.blue,
                    ),
                    _buildStatCard(
                      'الأجهزة الفعالة',
                      '${_stats['active_devices'] ?? 0}',
                      Icons.devices,
                      Colors.teal,
                    ),
                    _buildStatCard(
                      'طلبات معلقة',
                      '${_stats['pending_requests'] ?? 0}',
                      Icons.pending_actions,
                      AppTheme.warningColor,
                    ),
                    _buildStatCard(
                      'المشاهدات',
                      '${_stats['total_views'] ?? 0}',
                      Icons.visibility,
                      Colors.orange,
                    ),
                    _buildStatCard(
                      'المنهين',
                      '${_stats['total_completers'] ?? 0}',
                      Icons.emoji_events,
                      AppTheme.successColor,
                    ),
                    _buildStatCard(
                      'متوسط التقدم',
                      '${_stats['avg_progress'] ?? 0}%',
                      Icons.trending_up,
                      AppTheme.primaryColor,
                    ),
                    _buildStatCard(
                      'أكواد مستخدمة',
                      '${_stats['used_codes'] ?? 0}',
                      Icons.check_circle,
                      Colors.blue,
                    ),
                    _buildStatCard(
                      'أكواد ملغاة',
                      '${_stats['cancelled_codes'] ?? 0}',
                      Icons.cancel,
                      AppTheme.errorColor,
                    ),
                  ],
                ),
              const SizedBox(height: 32),
              const Text(
                'القائمة الرئيسية',
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 12),
              _buildMenuItem(
                'إدارة الدورات',
                'إنشاء وتعديل وحذف الدورات',
                Icons.school,
                AppTheme.primaryColor,
                () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => const CoursesScreen()),
                  );
                },
              ),
              _buildMenuItem(
                'إدارة الأكواد',
                'توليد وعرض أكواد الاشتراك',
                Icons.vpn_key,
                Colors.orange,
                () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => const CodesScreen()),
                  );
                },
              ),
              _buildMenuItem(
                'إدارة الطلاب',
                'عرض وإدارة الطلاب المشتركين',
                Icons.people,
                Colors.blue,
                () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => const StudentsScreen()),
                  );
                },
              ),
              _buildMenuItem(
                'الإشعارات',
                'إرسال إشعارات للطلاب',
                Icons.notifications,
                Colors.purple,
                () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => const NotificationsScreen(),
                    ),
                  );
                },
              ),
              const SizedBox(height: 24),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildStatCard(
    String title,
    String value,
    IconData icon,
    Color color,
  ) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(icon, color: color, size: 22),
                ),
                const Spacer(),
                Text(
                  value,
                  style: TextStyle(
                    fontSize: 28,
                    fontWeight: FontWeight.bold,
                    color: color,
                  ),
                ),
              ],
            ),
            const Spacer(),
            Align(
              alignment: Alignment.centerRight,
              child: Text(
                title,
                style: const TextStyle(
                  fontSize: 14,
                  color: AppTheme.textSecondary,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMenuItem(
    String title,
    String subtitle,
    IconData icon,
    Color color,
    VoidCallback onTap,
  ) {
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: ListTile(
        onTap: onTap,
        contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
        leading: Container(
          width: 48,
          height: 48,
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Icon(icon, color: color, size: 26),
        ),
        title: Text(
          title,
          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
        ),
        subtitle: Text(
          subtitle,
          style: const TextStyle(fontSize: 13, color: AppTheme.textSecondary),
        ),
        trailing: Icon(
          Icons.arrow_back_ios_new,
          size: 16,
          color: AppTheme.textSecondary.withValues(alpha: 0.5),
        ),
      ),
    );
  }
}
