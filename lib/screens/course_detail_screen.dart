import 'dart:io';
import 'package:flutter/material.dart';
import 'package:file_picker/file_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'dart:typed_data';
import '../config/theme.dart';
import '../services/api_service.dart';

class CourseDetailScreen extends StatefulWidget {
  final Map<String, dynamic> course;

  const CourseDetailScreen({super.key, required this.course});

  @override
  State<CourseDetailScreen> createState() => _CourseDetailScreenState();
}

class _CourseDetailScreenState extends State<CourseDetailScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  List<Map<String, dynamic>> _sections = [];
  List<Map<String, dynamic>> _lessons = [];
  bool _loadingSections = true;
  bool _loadingLessons = true;
  final _db = Supabase.instance.client;

  int get _courseId {
    final cid = widget.course['course_id'];
    if (cid is int) return cid;
    return int.tryParse(cid?.toString() ?? '') ?? 0;
  }

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _loadSections();
    _loadLessons();
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _loadSections() async {
    setState(() => _loadingSections = true);
    try {
      final rows = await _db
          .from('course_sections')
          .select()
          .eq('course_id', _courseId)
          .order('sort_order', ascending: true);
      _sections = rows.map<Map<String, dynamic>>((row) {
        final data = Map<String, dynamic>.from(row);
        data['section_id'] = data['id'];
        return data;
      }).toList();
    } catch (_) {}
    if (mounted) setState(() => _loadingSections = false);
  }

  Future<void> _loadLessons() async {
    setState(() => _loadingLessons = true);
    try {
      final rows = await _db
          .from('lessons')
          .select()
          .eq('course_id', _courseId)
          .order('sort_order', ascending: true);

      final lessons = <Map<String, dynamic>>[];
      for (final row in rows) {
        final data = Map<String, dynamic>.from(row);
        data['lesson_id'] = data['id'];

        // Resolve section title if section_id exists
        final sectionId = data['section_id'];
        if (sectionId != null && sectionId != 0) {
          final section = await _db
              .from('course_sections')
              .select('title')
              .eq('id', sectionId)
              .maybeSingle();
          data['section_title'] = section?['title'] ?? 'بدون قسم';
        } else {
          data['section_title'] = 'بدون قسم';
        }
        lessons.add(data);
      }
      _lessons = lessons;
    } catch (_) {}
    if (mounted) setState(() => _loadingLessons = false);
  }

  Future<void> _addSection() async {
    final controller = TextEditingController();
    final result = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('إضافة قسم جديد'),
        content: TextField(
          controller: controller,
          decoration: const InputDecoration(labelText: 'اسم القسم'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('إلغاء'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('إضافة'),
          ),
        ],
      ),
    );
    if (result == true && controller.text.trim().isNotEmpty) {
      await _db.from('course_sections').insert({
        'course_id': _courseId,
        'title': controller.text.trim(),
        'sort_order': _sections.length,
        'status': 'active',
      });
      _loadSections();
    }
  }

  Future<void> _addLesson() async {
    final titleCtrl = TextEditingController();
    final descCtrl = TextEditingController();
    final videoUrlCtrl = TextEditingController();
    final fileUrlCtrl = TextEditingController();
    String type = 'video';
    int? sectionId;
    String status = 'published';
    String? pickedFileName;
    String? pickedFilePath;

    final result = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('إضافة درس جديد'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: titleCtrl,
                  decoration: const InputDecoration(labelText: 'عنوان الدرس *'),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: descCtrl,
                  maxLines: 2,
                  decoration: const InputDecoration(labelText: 'وصف الدرس'),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: type,
                  decoration: const InputDecoration(labelText: 'نوع الدرس'),
                  items: const [
                    DropdownMenuItem(value: 'video', child: Text('فيديو')),
                    DropdownMenuItem(value: 'text', child: Text('نص')),
                    DropdownMenuItem(value: 'pdf', child: Text('PDF')),
                    DropdownMenuItem(value: 'image', child: Text('صورة')),
                    DropdownMenuItem(value: 'link', child: Text('رابط')),
                    DropdownMenuItem(value: 'file', child: Text('ملف')),
                  ],
                  onChanged: (v) => setDialogState(() {
                    type = v!;
                    pickedFileName = null;
                    pickedFilePath = null;
                  }),
                ),
                const SizedBox(height: 12),
                if (_sections.isNotEmpty)
                  DropdownButtonFormField<int?>(
                    initialValue: sectionId,
                    decoration: const InputDecoration(
                      labelText: 'القسم (اختياري)',
                    ),
                    items: [
                      const DropdownMenuItem(
                        value: null,
                        child: Text('بدون قسم'),
                      ),
                      ..._sections.map(
                        (s) => DropdownMenuItem(
                          value: s['section_id'] as int,
                          child: Text(s['title'] ?? ''),
                        ),
                      ),
                    ],
                    onChanged: (v) => setDialogState(() => sectionId = v),
                  ),
                const SizedBox(height: 16),
                if (type == 'video' ||
                    type == 'pdf' ||
                    type == 'file' ||
                    type == 'image') ...[
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: AppTheme.primaryColor.withValues(alpha: 0.05),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: AppTheme.primaryColor.withValues(alpha: 0.2),
                      ),
                    ),
                    child: Column(
                      children: [
                        Icon(
                          pickedFileName != null
                              ? Icons.check_circle
                              : Icons.cloud_upload_outlined,
                          size: 36,
                          color: pickedFileName != null
                              ? AppTheme.successColor
                              : AppTheme.primaryColor,
                        ),
                        const SizedBox(height: 8),
                        Text(
                          pickedFileName ?? _pickLabel(type),
                          style: TextStyle(
                            fontSize: 13,
                            color: pickedFileName != null
                                ? AppTheme.successColor
                                : AppTheme.textSecondary,
                          ),
                          textAlign: TextAlign.center,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 12),
                        SizedBox(
                          width: double.infinity,
                          child: OutlinedButton.icon(
                            onPressed: () async {
                              final fileType = type == 'video'
                                  ? FileType.video
                                  : type == 'image'
                                  ? FileType.image
                                  : FileType.any;
                              final picked = await FilePicker.pickFiles(
                                type: fileType,
                              );
                              if (picked != null) {
                                final file = picked.files.single;
                                setDialogState(() {
                                  pickedFileName = file.name;
                                  pickedFilePath = file.path;
                                });
                              }
                            },
                            icon: const Icon(Icons.folder_open),
                            label: Text(
                              pickedFileName != null
                                  ? 'تغيير الملف'
                                  : 'اختيار من الجهاز',
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  const Row(
                    children: [
                      Expanded(child: Divider()),
                      Padding(
                        padding: EdgeInsets.symmetric(horizontal: 12),
                        child: Text(
                          'أو أدخل رابط',
                          style: TextStyle(
                            color: AppTheme.textSecondary,
                            fontSize: 12,
                          ),
                        ),
                      ),
                      Expanded(child: Divider()),
                    ],
                  ),
                  const SizedBox(height: 12),
                ],
                if (type == 'video' || type == 'link')
                  TextField(
                    controller: videoUrlCtrl,
                    decoration: const InputDecoration(
                      labelText: 'رابط الفيديو / الرابط',
                    ),
                  ),
                if (type == 'pdf' || type == 'file' || type == 'image')
                  TextField(
                    controller: fileUrlCtrl,
                    decoration: const InputDecoration(labelText: 'رابط الملف'),
                  ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: status,
                  decoration: const InputDecoration(labelText: 'الحالة'),
                  items: const [
                    DropdownMenuItem(value: 'published', child: Text('منشور')),
                    DropdownMenuItem(value: 'draft', child: Text('مسودة')),
                    DropdownMenuItem(value: 'hidden', child: Text('مخفي')),
                  ],
                  onChanged: (v) => setDialogState(() => status = v!),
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
              child: const Text('إضافة'),
            ),
          ],
        ),
      ),
    );

    if (result == true && titleCtrl.text.trim().isNotEmpty) {
      String videoUrl = videoUrlCtrl.text.trim();
      String fileUrl = fileUrlCtrl.text.trim();

      if (pickedFileName != null && pickedFilePath != null) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('جاري رفع الملف... قد يستغرق وقتاً للملفات الكبيرة'),
          ),
        );
        try {
          final timestamp = DateTime.now().millisecondsSinceEpoch;
          final storagePath = 'lessons/$_courseId/${timestamp}_$pickedFileName';
          final file = File(pickedFilePath!);
          await _db.storage.from('uploads').upload(storagePath, file);
          final downloadUrl = _db.storage
              .from('uploads')
              .getPublicUrl(storagePath);

          if (type == 'video') {
            videoUrl = downloadUrl;
          } else {
            fileUrl = downloadUrl;
          }
        } catch (e) {
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text('خطأ في رفع الملف: $e'),
                backgroundColor: AppTheme.errorColor,
              ),
            );
          }
          return;
        }
      }

      await _db.from('lessons').insert({
        'course_id': _courseId,
        'title': titleCtrl.text.trim(),
        'description': descCtrl.text.trim(),
        'lesson_type': type,
        'video_url': videoUrl,
        'file_url': fileUrl,
        'thumbnail': '',
        'duration_minutes': 0,
        'section_id': sectionId,
        'sort_order': _lessons.length,
        'is_free_preview': false,
        'status': status,
      });

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('تم إضافة الدرس بنجاح'),
            backgroundColor: AppTheme.successColor,
          ),
        );
      }
      _loadLessons();
    }
  }

  String _pickLabel(String type) {
    switch (type) {
      case 'video':
        return 'اختر فيديو من المعرض';
      case 'pdf':
        return 'اختر ملف PDF';
      case 'image':
        return 'اختر صورة من المعرض';
      default:
        return 'اختر ملف';
    }
  }

  Future<void> _editCourseInfo() async {
    final titleController = TextEditingController(
      text: widget.course['title'] ?? '',
    );
    final descController = TextEditingController(
      text: widget.course['short_description'] ?? '',
    );
    final fullDescController = TextEditingController(
      text: widget.course['full_description'] ?? '',
    );
    final priceController = TextEditingController(
      text: (widget.course['price'] ?? 0).toString(),
    );
    final promoVideoController = TextEditingController(
      text: widget.course['promo_video_url'] ?? '',
    );
    String level = widget.course['level'] ?? 'beginner';
    String status = widget.course['status'] ?? 'draft';
    Uint8List? imageBytes;
    String? imageName;
    String existingImage = widget.course['cover_image'] ?? '';

    final result = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('تعديل معلومات الدورة'),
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
                                'اضغط لإضافة صورة',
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
                TextField(
                  controller: priceController,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'السعر'),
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
              child: const Text('حفظ'),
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
              'price': double.tryParse(priceController.text) ?? 0,
              'level': level,
              'status': status,
              'promo_video_url': promoVideoController.text.trim(),
            })
            .eq('id', _courseId);

        if (mounted) {
          widget.course['title'] = titleController.text.trim();
          widget.course['short_description'] = descController.text.trim();
          widget.course['full_description'] = fullDescController.text.trim();
          widget.course['cover_image'] = coverUrl;
          widget.course['price'] = double.tryParse(priceController.text) ?? 0;
          widget.course['level'] = level;
          widget.course['status'] = status;
          widget.course['promo_video_url'] = promoVideoController.text.trim();
          setState(() {});
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('تم تعديل الدورة بنجاح'),
              backgroundColor: AppTheme.successColor,
            ),
          );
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

  Future<void> _editSection(Map<String, dynamic> section) async {
    final controller = TextEditingController(text: section['title'] ?? '');
    final result = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('تعديل القسم'),
        content: TextField(
          controller: controller,
          decoration: const InputDecoration(labelText: 'اسم القسم'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('إلغاء'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('حفظ'),
          ),
        ],
      ),
    );
    if (result == true && controller.text.trim().isNotEmpty) {
      await _db
          .from('course_sections')
          .update({'title': controller.text.trim()})
          .eq('id', section['section_id'] as int);
      _loadSections();
      _loadLessons();
    }
  }

  Future<void> _editLesson(Map<String, dynamic> lesson) async {
    final lessonId = lesson['lesson_id'] as int;
    final titleCtrl = TextEditingController(text: lesson['title'] ?? '');
    final descCtrl = TextEditingController(text: lesson['description'] ?? '');
    final videoUrlCtrl = TextEditingController(text: lesson['video_url'] ?? '');
    final fileUrlCtrl = TextEditingController(text: lesson['file_url'] ?? '');
    String type = lesson['lesson_type'] ?? 'video';
    int? sectionId = lesson['section_id'];
    String status = lesson['status'] ?? 'published';
    bool isFreePreview = lesson['is_free_preview'] == true;
    String? pickedFileName;
    String? pickedFilePath;

    final result = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('تعديل الدرس'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: titleCtrl,
                  decoration: const InputDecoration(labelText: 'عنوان الدرس *'),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: descCtrl,
                  maxLines: 2,
                  decoration: const InputDecoration(labelText: 'وصف الدرس'),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: type,
                  decoration: const InputDecoration(labelText: 'نوع الدرس'),
                  items: const [
                    DropdownMenuItem(value: 'video', child: Text('فيديو')),
                    DropdownMenuItem(value: 'text', child: Text('نص')),
                    DropdownMenuItem(value: 'pdf', child: Text('PDF')),
                    DropdownMenuItem(value: 'image', child: Text('صورة')),
                    DropdownMenuItem(value: 'link', child: Text('رابط')),
                    DropdownMenuItem(value: 'file', child: Text('ملف')),
                  ],
                  onChanged: (v) => setDialogState(() {
                    type = v!;
                    pickedFileName = null;
                    pickedFilePath = null;
                  }),
                ),
                const SizedBox(height: 12),
                if (_sections.isNotEmpty)
                  DropdownButtonFormField<int?>(
                    initialValue:
                        _sections.any((s) => s['section_id'] == sectionId)
                        ? sectionId
                        : null,
                    decoration: const InputDecoration(
                      labelText: 'القسم (اختياري)',
                    ),
                    items: [
                      const DropdownMenuItem(
                        value: null,
                        child: Text('بدون قسم'),
                      ),
                      ..._sections.map(
                        (s) => DropdownMenuItem(
                          value: s['section_id'] as int,
                          child: Text(s['title'] ?? ''),
                        ),
                      ),
                    ],
                    onChanged: (v) => setDialogState(() => sectionId = v),
                  ),
                const SizedBox(height: 16),
                if (type == 'video' ||
                    type == 'pdf' ||
                    type == 'file' ||
                    type == 'image') ...[
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: AppTheme.primaryColor.withValues(alpha: 0.05),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: AppTheme.primaryColor.withValues(alpha: 0.2),
                      ),
                    ),
                    child: Column(
                      children: [
                        Icon(
                          pickedFileName != null
                              ? Icons.check_circle
                              : Icons.cloud_upload_outlined,
                          size: 36,
                          color: pickedFileName != null
                              ? AppTheme.successColor
                              : AppTheme.primaryColor,
                        ),
                        const SizedBox(height: 8),
                        Text(
                          pickedFileName ?? 'اختر ملف جديد (اختياري)',
                          style: TextStyle(
                            fontSize: 13,
                            color: pickedFileName != null
                                ? AppTheme.successColor
                                : AppTheme.textSecondary,
                          ),
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 12),
                        SizedBox(
                          width: double.infinity,
                          child: OutlinedButton.icon(
                            onPressed: () async {
                              final fileType = type == 'video'
                                  ? FileType.video
                                  : type == 'image'
                                  ? FileType.image
                                  : FileType.any;
                              final picked = await FilePicker.pickFiles(
                                type: fileType,
                              );
                              if (picked != null) {
                                final file = picked.files.single;
                                setDialogState(() {
                                  pickedFileName = file.name;
                                  pickedFilePath = file.path;
                                });
                              }
                            },
                            icon: const Icon(Icons.folder_open),
                            label: Text(
                              pickedFileName != null
                                  ? 'تغيير الملف'
                                  : 'اختيار ملف جديد',
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  const Row(
                    children: [
                      Expanded(child: Divider()),
                      Padding(
                        padding: EdgeInsets.symmetric(horizontal: 12),
                        child: Text(
                          'أو عدّل الرابط',
                          style: TextStyle(
                            color: AppTheme.textSecondary,
                            fontSize: 12,
                          ),
                        ),
                      ),
                      Expanded(child: Divider()),
                    ],
                  ),
                  const SizedBox(height: 12),
                ],
                if (type == 'video' || type == 'link')
                  TextField(
                    controller: videoUrlCtrl,
                    decoration: const InputDecoration(
                      labelText: 'رابط الفيديو / الرابط',
                    ),
                  ),
                if (type == 'pdf' || type == 'file' || type == 'image')
                  TextField(
                    controller: fileUrlCtrl,
                    decoration: const InputDecoration(labelText: 'رابط الملف'),
                  ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: status,
                  decoration: const InputDecoration(labelText: 'الحالة'),
                  items: const [
                    DropdownMenuItem(value: 'published', child: Text('منشور')),
                    DropdownMenuItem(value: 'draft', child: Text('مسودة')),
                    DropdownMenuItem(value: 'hidden', child: Text('مخفي')),
                  ],
                  onChanged: (v) => setDialogState(() => status = v!),
                ),
                const SizedBox(height: 12),
                SwitchListTile(
                  title: const Text('معاينة مجانية'),
                  subtitle: const Text(
                    'السماح بمشاهدة هذا الدرس مجاناً',
                    style: TextStyle(fontSize: 12),
                  ),
                  value: isFreePreview,
                  onChanged: (v) => setDialogState(() => isFreePreview = v),
                  activeTrackColor: AppTheme.primaryColor.withValues(
                    alpha: 0.4,
                  ),
                  contentPadding: EdgeInsets.zero,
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

    if (result == true && titleCtrl.text.trim().isNotEmpty) {
      String videoUrl = videoUrlCtrl.text.trim();
      String fileUrl = fileUrlCtrl.text.trim();

      if (pickedFileName != null && pickedFilePath != null) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('جاري رفع الملف... قد يستغرق وقتاً للملفات الكبيرة'),
          ),
        );
        try {
          final timestamp = DateTime.now().millisecondsSinceEpoch;
          final storagePath = 'lessons/$_courseId/${timestamp}_$pickedFileName';
          final file = File(pickedFilePath!);
          await _db.storage.from('uploads').upload(storagePath, file);
          final downloadUrl = _db.storage
              .from('uploads')
              .getPublicUrl(storagePath);
          if (type == 'video') {
            videoUrl = downloadUrl;
          } else {
            fileUrl = downloadUrl;
          }
        } catch (e) {
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text('خطأ في رفع الملف: $e'),
                backgroundColor: AppTheme.errorColor,
              ),
            );
          }
          return;
        }
      }

      await _db
          .from('lessons')
          .update({
            'title': titleCtrl.text.trim(),
            'description': descCtrl.text.trim(),
            'lesson_type': type,
            'video_url': videoUrl,
            'file_url': fileUrl,
            'section_id': sectionId,
            'is_free_preview': isFreePreview,
            'status': status,
          })
          .eq('id', lessonId);

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('تم تعديل الدرس بنجاح'),
            backgroundColor: AppTheme.successColor,
          ),
        );
      }
      _loadLessons();
    }
  }

  Future<void> _deleteSection(int sectionId) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('تأكيد الحذف'),
        content: const Text('هل أنت متأكد من حذف هذا القسم؟'),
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
    if (confirm != true) return;
    await _db.from('course_sections').delete().eq('id', sectionId);
    _loadSections();
    _loadLessons();
  }

  Future<void> _deleteLesson(int lessonId) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('تأكيد الحذف'),
        content: const Text('هل أنت متأكد من حذف هذا الدرس؟'),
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
    if (confirm != true) return;
    await _db.from('lessons').delete().eq('id', lessonId);
    _loadLessons();
  }

  Future<void> _toggleLessonVisibility(Map<String, dynamic> lesson) async {
    final lessonId = lesson['lesson_id'] as int;
    final currentStatus = lesson['status'] ?? 'published';
    final newStatus = currentStatus == 'published' ? 'hidden' : 'published';
    try {
      await _db
          .from('lessons')
          .update({'status': newStatus})
          .eq('id', lessonId);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              newStatus == 'published' ? 'تم نشر الدرس' : 'تم إخفاء الدرس',
            ),
            backgroundColor: AppTheme.successColor,
          ),
        );
      }
      _loadLessons();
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

  Future<void> _onReorderLessons(int oldIndex, int newIndex) async {
    final item = _lessons.removeAt(oldIndex);
    _lessons.insert(newIndex, item);
    setState(() {});
    for (int i = 0; i < _lessons.length; i++) {
      await _db
          .from('lessons')
          .update({'sort_order': i})
          .eq('id', _lessons[i]['lesson_id'] as int);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.course['title'] ?? 'تفاصيل الدورة'),
        actions: [
          IconButton(
            icon: const Icon(Icons.edit, color: Colors.white),
            tooltip: 'تعديل معلومات الدورة',
            onPressed: _editCourseInfo,
          ),
        ],
        bottom: TabBar(
          controller: _tabController,
          indicatorColor: Colors.white,
          labelColor: Colors.white,
          unselectedLabelColor: Colors.white70,
          tabs: const [
            Tab(text: 'الأقسام', icon: Icon(Icons.folder)),
            Tab(text: 'الدروس', icon: Icon(Icons.play_lesson)),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: [_buildSectionsTab(), _buildLessonsTab()],
      ),
    );
  }

  Widget _buildSectionsTab() {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(16),
          child: SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              onPressed: _addSection,
              icon: const Icon(Icons.add),
              label: const Text('إضافة قسم'),
            ),
          ),
        ),
        Expanded(
          child: _loadingSections
              ? const Center(child: CircularProgressIndicator())
              : _sections.isEmpty
              ? const Center(
                  child: Text(
                    'لا توجد أقسام',
                    style: TextStyle(color: AppTheme.textSecondary),
                  ),
                )
              : ListView.builder(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  itemCount: _sections.length,
                  itemBuilder: (context, index) {
                    final s = _sections[index];
                    return Card(
                      margin: const EdgeInsets.only(bottom: 8),
                      child: ListTile(
                        leading: CircleAvatar(
                          backgroundColor: AppTheme.primaryColor.withValues(
                            alpha: 0.1,
                          ),
                          child: Text(
                            '${index + 1}',
                            style: const TextStyle(
                              color: AppTheme.primaryColor,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                        title: Text(
                          s['title'] ?? '',
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        trailing: PopupMenuButton<String>(
                          onSelected: (value) {
                            if (value == 'edit') {
                              _editSection(s);
                            }
                            if (value == 'delete') {
                              _deleteSection(s['section_id'] as int);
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
                                    style: TextStyle(
                                      color: AppTheme.errorColor,
                                    ),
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
      ],
    );
  }

  Widget _buildLessonsTab() {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(16),
          child: SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              onPressed: _addLesson,
              icon: const Icon(Icons.add),
              label: const Text('إضافة درس'),
            ),
          ),
        ),
        Expanded(
          child: _loadingLessons
              ? const Center(child: CircularProgressIndicator())
              : _lessons.isEmpty
              ? const Center(
                  child: Text(
                    'لا توجد دروس',
                    style: TextStyle(color: AppTheme.textSecondary),
                  ),
                )
              : ReorderableListView.builder(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  itemCount: _lessons.length,
                  onReorderItem: _onReorderLessons,
                  itemBuilder: (context, index) {
                    final l = _lessons[index];
                    final typeIcons = {
                      'video': Icons.play_circle_fill,
                      'text': Icons.article,
                      'pdf': Icons.picture_as_pdf,
                      'image': Icons.image,
                      'link': Icons.link,
                      'file': Icons.attach_file,
                    };
                    final isPublished = l['status'] == 'published';
                    return Card(
                      key: ValueKey(l['lesson_id']),
                      margin: const EdgeInsets.only(bottom: 8),
                      child: ListTile(
                        leading: Container(
                          width: 40,
                          height: 40,
                          decoration: BoxDecoration(
                            color: AppTheme.accentColor.withValues(alpha: 0.15),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Icon(
                            typeIcons[l['lesson_type']] ?? Icons.description,
                            color: AppTheme.primaryColor,
                            size: 22,
                          ),
                        ),
                        title: Text(
                          l['title'] ?? '',
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        subtitle: Text(
                          '${l['section_title'] ?? 'بدون قسم'} • ${isPublished
                              ? 'منشور'
                              : l['status'] == 'hidden'
                              ? 'مخفي'
                              : 'مسودة'}',
                          style: const TextStyle(fontSize: 12),
                        ),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              icon: Icon(
                                isPublished
                                    ? Icons.visibility
                                    : Icons.visibility_off,
                                color: isPublished
                                    ? AppTheme.successColor
                                    : AppTheme.textSecondary,
                              ),
                              tooltip: isPublished
                                  ? 'إخفاء الدرس'
                                  : 'نشر الدرس',
                              onPressed: () => _toggleLessonVisibility(l),
                            ),
                            PopupMenuButton<String>(
                              onSelected: (value) {
                                if (value == 'edit') {
                                  _editLesson(l);
                                }
                                if (value == 'delete') {
                                  _deleteLesson(l['lesson_id'] as int);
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
                                        style: TextStyle(
                                          color: AppTheme.errorColor,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                            const Icon(
                              Icons.drag_handle,
                              color: AppTheme.textSecondary,
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }
}
