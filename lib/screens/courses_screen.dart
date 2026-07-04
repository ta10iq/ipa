import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:file_picker/file_picker.dart';
import '../config/theme.dart';
import '../services/auth_service.dart';
import '../services/api_service.dart';
import 'course_detail_screen.dart';

class CoursesScreen extends StatefulWidget {
  const CoursesScreen({super.key});

  @override
  State<CoursesScreen> createState() => _CoursesScreenState();
}

class _CoursesScreenState extends State<CoursesScreen> {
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
    _loadCourses();
  }

  Future<void> _loadCourses() async {
    setState(() => _loading = true);
    try {
      final rows = await _db
          .from('courses')
          .select()
          .eq('teacher_id', _teacherId)
          .order('id', ascending: false);

      final List<Map<String, dynamic>> courses = [];
      for (final row in rows) {
        final courseId = row['id'] as int;
        final data = Map<String, dynamic>.from(row);
        data['course_id'] = courseId;

        // Count lessons
        final lessons = await _db
            .from('lessons')
            .select('id')
            .eq('course_id', courseId);
        data['lesson_count'] = lessons.length;

        // Count enrolled students
        final enrollments = await _db
            .from('enrollments')
            .select('id')
            .eq('course_id', courseId)
            .eq('status', 'active');
        data['student_count'] = enrollments.length;

        courses.add(data);
      }
      _courses = courses;
    } catch (_) {}
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _createCourse() async {
    final titleController = TextEditingController();
    final descController = TextEditingController();
    double selectedPrice = 0;
    final promoVideoController = TextEditingController();
    String level = 'beginner';
    String status = 'draft';
    Uint8List? imageBytes;
    String? imageName;

    final result = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('إنشاء دورة جديدة'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                GestureDetector(
                  onTap: () async {
                    final picked = await FilePicker.pickFiles(
                      type: FileType.image,
                      withData: true,
                    );
                    if (picked != null && picked.files.single.bytes != null) {
                      setDialogState(() {
                        imageBytes = picked.files.single.bytes;
                        imageName = picked.files.single.name;
                      });
                    }
                  },
                  child: Container(
                    width: double.infinity,
                    height: 140,
                    decoration: BoxDecoration(
                      color: AppTheme.primaryColor.withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: AppTheme.primaryColor.withValues(alpha: 0.3),
                        style: BorderStyle.solid,
                      ),
                      image: imageBytes != null
                          ? DecorationImage(
                              image: MemoryImage(imageBytes!),
                              fit: BoxFit.cover,
                            )
                          : null,
                    ),
                    child: imageBytes == null
                        ? const Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(
                                Icons.add_photo_alternate,
                                size: 40,
                                color: AppTheme.primaryColor,
                              ),
                              SizedBox(height: 8),
                              Text(
                                'اضغط لإضافة صورة الدورة',
                                style: TextStyle(
                                  color: AppTheme.primaryColor,
                                  fontSize: 13,
                                ),
                              ),
                            ],
                          )
                        : null,
                  ),
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: titleController,
                  decoration: const InputDecoration(labelText: 'اسم الدورة *'),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: descController,
                  maxLines: 3,
                  decoration: const InputDecoration(labelText: 'وصف مختصر'),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<double>(
                  initialValue: selectedPrice,
                  decoration: const InputDecoration(labelText: 'السعر'),
                  items: const [
                    DropdownMenuItem(value: 0.0, child: Text('مجاني')),
                    DropdownMenuItem(value: 50000.0, child: Text('50,000 د.ع')),
                    DropdownMenuItem(value: 75000.0, child: Text('75,000 د.ع')),
                    DropdownMenuItem(
                      value: 100000.0,
                      child: Text('100,000 د.ع'),
                    ),
                    DropdownMenuItem(
                      value: 150000.0,
                      child: Text('150,000 د.ع'),
                    ),
                    DropdownMenuItem(
                      value: 175000.0,
                      child: Text('175,000 د.ع'),
                    ),
                    DropdownMenuItem(
                      value: 200000.0,
                      child: Text('200,000 د.ع'),
                    ),
                    DropdownMenuItem(
                      value: 250000.0,
                      child: Text('250,000 د.ع'),
                    ),
                    DropdownMenuItem(
                      value: 300000.0,
                      child: Text('300,000 د.ع'),
                    ),
                  ],
                  onChanged: (v) => setDialogState(() => selectedPrice = v!),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: level,
                  decoration: const InputDecoration(labelText: 'المستوى'),
                  items: const [
                    DropdownMenuItem(value: 'beginner', child: Text('مبتدئ')),
                    DropdownMenuItem(
                      value: 'intermediate',
                      child: Text('متوسط'),
                    ),
                    DropdownMenuItem(value: 'advanced', child: Text('متقدم')),
                  ],
                  onChanged: (v) => setDialogState(() => level = v!),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: status,
                  decoration: const InputDecoration(labelText: 'الحالة'),
                  items: const [
                    DropdownMenuItem(value: 'draft', child: Text('مسودة')),
                    DropdownMenuItem(value: 'published', child: Text('منشورة')),
                    DropdownMenuItem(value: 'hidden', child: Text('مخفية')),
                  ],
                  onChanged: (v) => setDialogState(() => status = v!),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: promoVideoController,
                  decoration: const InputDecoration(
                    labelText: 'رابط الفيديو التوضيحي (اختياري)',
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('إلغاء'),
            ),
            ElevatedButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('إنشاء'),
            ),
          ],
        ),
      ),
    );

    if (result == true && titleController.text.trim().isNotEmpty) {
      try {
        String coverUrl = '';
        if (imageBytes != null && imageName != null) {
          final fileName =
              '${DateTime.now().millisecondsSinceEpoch}_$imageName';
          coverUrl = await ApiService.uploadToStorage(
            'courses',
            imageBytes!,
            fileName,
          );
        }
        await _db.from('courses').insert({
          'teacher_id': _teacherId,
          'title': titleController.text.trim(),
          'short_description': descController.text.trim(),
          'full_description': '',
          'cover_image': coverUrl,
          'price': selectedPrice,
          'level': level,
          'status': status,
          'promo_video_url': promoVideoController.text.trim(),
        });
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('تم إنشاء الدورة بنجاح'),
              backgroundColor: AppTheme.successColor,
            ),
          );
          _loadCourses();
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

  Future<void> _editCourse(Map<String, dynamic> course) async {
    final courseId = course['course_id'] as int;
    final titleController = TextEditingController(text: course['title'] ?? '');
    final descController = TextEditingController(
      text: course['short_description'] ?? '',
    );
    final fullDescController = TextEditingController(
      text: course['full_description'] ?? '',
    );
    final promoVideoController = TextEditingController(
      text: course['promo_video_url'] ?? '',
    );
    final prices = [
      0.0,
      50000.0,
      75000.0,
      100000.0,
      150000.0,
      175000.0,
      200000.0,
      250000.0,
      300000.0,
    ];
    double currentPrice =
        (double.tryParse(course['price']?.toString() ?? '0') ?? 0);
    if (!prices.contains(currentPrice)) prices.add(currentPrice);
    double selectedEditPrice = currentPrice;
    String level = course['level'] ?? 'beginner';
    String status = course['status'] ?? 'draft';
    Uint8List? imageBytes;
    String? imageName;
    String existingImage = course['cover_image'] ?? '';

    final result = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('تعديل الدورة'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                GestureDetector(
                  onTap: () async {
                    final picked = await FilePicker.pickFiles(
                      type: FileType.image,
                      withData: true,
                    );
                    if (picked != null && picked.files.single.bytes != null) {
                      setDialogState(() {
                        imageBytes = picked.files.single.bytes;
                        imageName = picked.files.single.name;
                      });
                    }
                  },
                  child: Container(
                    width: double.infinity,
                    height: 140,
                    decoration: BoxDecoration(
                      color: AppTheme.primaryColor.withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: AppTheme.primaryColor.withValues(alpha: 0.3),
                      ),
                      image: imageBytes != null
                          ? DecorationImage(
                              image: MemoryImage(imageBytes!),
                              fit: BoxFit.cover,
                            )
                          : existingImage.isNotEmpty
                          ? DecorationImage(
                              image: NetworkImage(existingImage),
                              fit: BoxFit.cover,
                            )
                          : null,
                    ),
                    child: (imageBytes == null && existingImage.isEmpty)
                        ? const Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(
                                Icons.add_photo_alternate,
                                size: 40,
                                color: AppTheme.primaryColor,
                              ),
                              SizedBox(height: 8),
                              Text(
                                'اضغط لإضافة صورة الدورة',
                                style: TextStyle(
                                  color: AppTheme.primaryColor,
                                  fontSize: 13,
                                ),
                              ),
                            ],
                          )
                        : Align(
                            alignment: Alignment.topLeft,
                            child: Container(
                              margin: const EdgeInsets.all(8),
                              decoration: BoxDecoration(
                                color: Colors.black54,
                                borderRadius: BorderRadius.circular(20),
                              ),
                              child: const Padding(
                                padding: EdgeInsets.all(4),
                                child: Icon(
                                  Icons.edit,
                                  color: Colors.white,
                                  size: 18,
                                ),
                              ),
                            ),
                          ),
                  ),
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: titleController,
                  decoration: const InputDecoration(labelText: 'اسم الدورة *'),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: descController,
                  maxLines: 3,
                  decoration: const InputDecoration(labelText: 'وصف مختصر'),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: fullDescController,
                  maxLines: 5,
                  decoration: const InputDecoration(labelText: 'الوصف الكامل'),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<double>(
                  initialValue: selectedEditPrice,
                  decoration: const InputDecoration(labelText: 'السعر'),
                  items: prices
                      .map(
                        (p) => DropdownMenuItem(
                          value: p,
                          child: Text(
                            p == 0
                                ? 'مجاني'
                                : '${_formatNumber(p.toInt())} د.ع',
                          ),
                        ),
                      )
                      .toList(),
                  onChanged: (v) =>
                      setDialogState(() => selectedEditPrice = v!),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: level,
                  decoration: const InputDecoration(labelText: 'المستوى'),
                  items: const [
                    DropdownMenuItem(value: 'beginner', child: Text('مبتدئ')),
                    DropdownMenuItem(
                      value: 'intermediate',
                      child: Text('متوسط'),
                    ),
                    DropdownMenuItem(value: 'advanced', child: Text('متقدم')),
                  ],
                  onChanged: (v) => setDialogState(() => level = v!),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: status,
                  decoration: const InputDecoration(labelText: 'الحالة'),
                  items: const [
                    DropdownMenuItem(value: 'draft', child: Text('مسودة')),
                    DropdownMenuItem(value: 'published', child: Text('منشورة')),
                    DropdownMenuItem(value: 'hidden', child: Text('مخفية')),
                    DropdownMenuItem(value: 'archived', child: Text('مؤرشفة')),
                  ],
                  onChanged: (v) => setDialogState(() => status = v!),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: promoVideoController,
                  decoration: const InputDecoration(
                    labelText: 'رابط الفيديو التوضيحي (اختياري)',
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('إلغاء'),
            ),
            ElevatedButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('حفظ التعديلات'),
            ),
          ],
        ),
      ),
    );

    if (result == true && titleController.text.trim().isNotEmpty) {
      try {
        String coverUrl = existingImage;
        if (imageBytes != null && imageName != null) {
          final fileName =
              '${DateTime.now().millisecondsSinceEpoch}_$imageName';
          coverUrl = await ApiService.uploadToStorage(
            'courses',
            imageBytes!,
            fileName,
          );
        }
        await _db
            .from('courses')
            .update({
              'title': titleController.text.trim(),
              'short_description': descController.text.trim(),
              'full_description': fullDescController.text.trim(),
              'cover_image': coverUrl,
              'price': selectedEditPrice,
              'level': level,
              'status': status,
              'promo_video_url': promoVideoController.text.trim(),
            })
            .eq('id', courseId);

        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('تم تعديل الدورة بنجاح'),
              backgroundColor: AppTheme.successColor,
            ),
          );
          _loadCourses();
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

  Future<void> _deleteCourse(int courseId) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('تأكيد الحذف'),
        content: const Text(
          'هل أنت متأكد من حذف هذه الدورة؟ سيتم حذف جميع البيانات المرتبطة بها.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('إلغاء'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppTheme.errorColor,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('حذف'),
          ),
        ],
      ),
    );

    if (confirm == true) {
      try {
        // Delete lessons for this course
        await _db.from('lessons').delete().eq('course_id', courseId);

        // Delete sections for this course
        await _db.from('course_sections').delete().eq('course_id', courseId);

        // Delete related enrollment codes
        await _db.from('enrollment_codes').delete().eq('course_id', courseId);

        // Delete related enrollments
        await _db.from('enrollments').delete().eq('course_id', courseId);

        // Delete the course itself
        await _db.from('courses').delete().eq('id', courseId);

        _loadCourses();
      } catch (_) {}
    }
  }

  String _formatNumber(int n) {
    final s = n.toString();
    final buf = StringBuffer();
    for (var i = 0; i < s.length; i++) {
      if (i > 0 && (s.length - i) % 3 == 0) buf.write(',');
      buf.write(s[i]);
    }
    return buf.toString();
  }

  String _statusArabic(String status) {
    switch (status) {
      case 'draft':
        return 'مسودة';
      case 'published':
        return 'منشورة';
      case 'hidden':
        return 'مخفية';
      case 'archived':
        return 'مؤرشفة';
      default:
        return status;
    }
  }

  Color _statusColor(String status) {
    switch (status) {
      case 'published':
        return AppTheme.successColor;
      case 'draft':
        return AppTheme.warningColor;
      case 'hidden':
        return AppTheme.textSecondary;
      default:
        return AppTheme.errorColor;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('إدارة الدورات')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _createCourse,
        backgroundColor: AppTheme.primaryColor,
        icon: const Icon(Icons.add, color: Colors.white),
        label: const Text('دورة جديدة', style: TextStyle(color: Colors.white)),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _courses.isEmpty
          ? const Center(
              child: Text(
                'لا توجد دورات بعد',
                style: TextStyle(fontSize: 18, color: AppTheme.textSecondary),
              ),
            )
          : RefreshIndicator(
              onRefresh: _loadCourses,
              child: ListView.builder(
                padding: const EdgeInsets.all(16),
                itemCount: _courses.length,
                itemBuilder: (context, index) {
                  final c = _courses[index];
                  return Card(
                    margin: const EdgeInsets.only(bottom: 12),
                    child: ListTile(
                      onTap: () async {
                        await Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => CourseDetailScreen(course: c),
                          ),
                        );
                        _loadCourses();
                      },
                      contentPadding: const EdgeInsets.all(16),
                      leading: Container(
                        width: 52,
                        height: 52,
                        decoration: BoxDecoration(
                          color: AppTheme.primaryColor.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: const Icon(
                          Icons.school,
                          color: AppTheme.primaryColor,
                        ),
                      ),
                      title: Text(
                        c['title'] ?? '',
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                      subtitle: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const SizedBox(height: 4),
                          Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: _statusColor(
                                    c['status'] ?? '',
                                  ).withValues(alpha: 0.15),
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Text(
                                  _statusArabic(c['status'] ?? ''),
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: _statusColor(c['status'] ?? ''),
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Text(
                                '${c['student_count'] ?? 0} طالب',
                                style: const TextStyle(fontSize: 12),
                              ),
                              const SizedBox(width: 8),
                              Text(
                                '${c['lesson_count'] ?? 0} درس',
                                style: const TextStyle(fontSize: 12),
                              ),
                            ],
                          ),
                        ],
                      ),
                      trailing: PopupMenuButton<String>(
                        onSelected: (value) {
                          if (value == 'edit') {
                            _editCourse(c);
                          }
                          if (value == 'delete') {
                            _deleteCourse(c['course_id'] as int);
                          }
                        },
                        itemBuilder: (_) => const [
                          PopupMenuItem(
                            value: 'edit',
                            child: Row(
                              children: [
                                Icon(
                                  Icons.edit,
                                  size: 20,
                                  color: AppTheme.primaryColor,
                                ),
                                SizedBox(width: 8),
                                Text('تعديل'),
                              ],
                            ),
                          ),
                          PopupMenuItem(
                            value: 'delete',
                            child: Row(
                              children: [
                                Icon(
                                  Icons.delete_outline,
                                  size: 20,
                                  color: AppTheme.errorColor,
                                ),
                                SizedBox(width: 8),
                                Text(
                                  'حذف',
                                  style: TextStyle(color: AppTheme.errorColor),
                                ),
                              ],
                            ),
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
