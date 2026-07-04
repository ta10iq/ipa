import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../config/theme.dart';
import '../services/auth_service.dart';

class CodesScreen extends StatefulWidget {
  const CodesScreen({super.key});

  @override
  State<CodesScreen> createState() => _CodesScreenState();
}

class _CodesScreenState extends State<CodesScreen> {
  List<Map<String, dynamic>> _codes = [];
  List<Map<String, dynamic>> _activationRequests = [];
  List<Map<String, dynamic>> _courses = [];
  bool _loading = true;
  String? _filterStatus;
  final _db = Supabase.instance.client;

  List<Map<String, dynamic>> get _pendingRequests =>
      _activationRequests.where((r) => r['status'] == 'pending').toList();

  int get _teacherId {
    final tid = context.read<AuthService>().teacherData?['teacher_id'];
    if (tid is int) return tid;
    return int.tryParse(tid?.toString() ?? '') ?? 0;
  }

  @override
  void initState() {
    super.initState();
    _loadCourses();
    _loadCodes();
  }

  Future<void> _loadCourses() async {
    try {
      final rows = await _db
          .from('courses')
          .select('id, title')
          .eq('teacher_id', _teacherId);
      _courses = rows.map<Map<String, dynamic>>((row) {
        final data = Map<String, dynamic>.from(row);
        data['course_id'] = data['id'];
        return data;
      }).toList();
    } catch (_) {}
  }

  Future<void> _loadActivationRequests() async {
    final rows = await _db
        .from('code_activation_requests')
        .select(
          '*, courses(title), students(full_name, phone), enrollment_codes(code, student_name, student_phone)',
        )
        .eq('teacher_id', _teacherId)
        .order('created_at', ascending: false);

    _activationRequests = rows.map<Map<String, dynamic>>((row) {
      final data = Map<String, dynamic>.from(row);
      final course = data['courses'];
      final student = data['students'];
      final code = data['enrollment_codes'];
      data['course_title'] = course is Map ? course['title'] ?? '' : '';
      data['student_name'] = student is Map
          ? student['full_name'] ?? ''
          : code is Map
          ? code['student_name'] ?? ''
          : '';
      data['student_phone'] = student is Map
          ? student['phone'] ?? ''
          : code is Map
          ? code['student_phone'] ?? ''
          : '';
      data['code'] = code is Map ? code['code'] ?? '' : '';
      data.remove('courses');
      data.remove('students');
      data.remove('enrollment_codes');
      return data;
    }).toList();
  }

  Future<void> _loadCodes() async {
    setState(() => _loading = true);
    try {
      await _loadActivationRequests();
      var query = _db
          .from('enrollment_codes')
          .select('*, courses(title)')
          .eq('teacher_id', _teacherId);

      if (_filterStatus != null) {
        query = query.eq('status', _filterStatus!);
      }

      final rows = await query.order('id', ascending: false);

      final codes = <Map<String, dynamic>>[];
      for (final row in rows) {
        final data = Map<String, dynamic>.from(row);
        data['code_id'] = data['id'];
        // Extract course title from joined data
        final coursesData = data['courses'];
        if (coursesData is Map) {
          data['course_title'] = coursesData['title'] ?? '';
        } else {
          data['course_title'] = '';
        }
        data.remove('courses');
        codes.add(data);
      }
      _codes = codes;
    } catch (_) {}
    if (mounted) setState(() => _loading = false);
  }

  String _generateRandomCode() {
    const chars = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
    final random = Random.secure();
    return List.generate(8, (_) => chars[random.nextInt(chars.length)]).join();
  }

  Future<void> _generateCode() async {
    if (_courses.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('يجب إنشاء دورة أولاً'),
          backgroundColor: AppTheme.warningColor,
        ),
      );
      return;
    }

    final nameCtrl = TextEditingController();
    final phoneCtrl = TextEditingController();
    final notesCtrl = TextEditingController();
    int? selectedCourseId;

    final result = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('توليد كود اشتراك'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<int>(
                  initialValue: selectedCourseId,
                  decoration: const InputDecoration(labelText: 'الدورة *'),
                  items: _courses
                      .map(
                        (c) => DropdownMenuItem(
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
                const SizedBox(height: 12),
                TextField(
                  controller: nameCtrl,
                  decoration: const InputDecoration(labelText: 'اسم الطالب *'),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: phoneCtrl,
                  keyboardType: TextInputType.phone,
                  decoration: const InputDecoration(
                    labelText: 'رقم هاتف الطالب *',
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: notesCtrl,
                  maxLines: 2,
                  decoration: const InputDecoration(labelText: 'ملاحظات'),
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
              child: const Text('توليد الكود'),
            ),
          ],
        ),
      ),
    );

    if (result == true &&
        selectedCourseId != null &&
        nameCtrl.text.trim().isNotEmpty &&
        phoneCtrl.text.trim().isNotEmpty) {
      try {
        final code = _generateRandomCode();

        await _db.from('enrollment_codes').insert({
          'code': code,
          'teacher_id': _teacherId,
          'course_id': selectedCourseId,
          'student_name': nameCtrl.text.trim(),
          'student_phone': phoneCtrl.text.trim(),
          'status': 'unused',
          'used_at': null,
          'expires_at': null,
          'notes': notesCtrl.text.trim(),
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
                  const Text(
                    'أرسل هذا الكود للطالب لتفعيل اشتراكه',
                    style: TextStyle(color: AppTheme.textSecondary),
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
          _loadCodes();
        }
      } catch (_) {}
    }
  }

  Future<void> _cancelCode(int codeId) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('إلغاء الكود'),
        content: const Text('هل أنت متأكد من إلغاء هذا الكود؟'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('لا'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppTheme.errorColor,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('إلغاء الكود'),
          ),
        ],
      ),
    );
    if (confirm == true) {
      await _db
          .from('enrollment_codes')
          .update({'status': 'cancelled'})
          .eq('id', codeId);
      _loadCodes();
    }
  }

  Future<void> _approveRequest(Map<String, dynamic> request) async {
    try {
      await _db.rpc(
        'approve_code_activation_request',
        params: {'p_request_id': request['id']},
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('تمت الموافقة على دخول الطالب'),
            backgroundColor: AppTheme.successColor,
          ),
        );
      }
      _loadCodes();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('تعذرت الموافقة: $e'),
            backgroundColor: AppTheme.errorColor,
          ),
        );
      }
    }
  }

  Future<void> _rejectRequest(Map<String, dynamic> request) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('رفض طلب الدخول'),
        content: const Text(
          'هل تريد رفض هذا الطلب ومنع الطالب من فتح الكورس بهذا الكود؟',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('لا'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppTheme.errorColor,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('رفض'),
          ),
        ],
      ),
    );

    if (confirm != true) return;

    try {
      await _db.rpc(
        'reject_code_activation_request',
        params: {'p_request_id': request['id']},
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('تم رفض طلب الدخول'),
            backgroundColor: AppTheme.warningColor,
          ),
        );
      }
      _loadCodes();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('تعذر الرفض: $e'),
            backgroundColor: AppTheme.errorColor,
          ),
        );
      }
    }
  }

  String _statusArabic(String status) {
    switch (status) {
      case 'unused':
        return 'غير مستخدم';
      case 'pending':
        return 'بانتظار الموافقة';
      case 'used':
        return 'مستخدم';
      case 'rejected':
        return 'مرفوض';
      case 'expired':
        return 'منتهي';
      case 'cancelled':
        return 'ملغي';
      default:
        return status;
    }
  }

  Color _statusColor(String status) {
    switch (status) {
      case 'unused':
        return AppTheme.successColor;
      case 'pending':
        return AppTheme.warningColor;
      case 'used':
        return Colors.blue;
      case 'rejected':
        return AppTheme.errorColor;
      case 'expired':
        return AppTheme.warningColor;
      case 'cancelled':
        return AppTheme.errorColor;
      default:
        return AppTheme.textSecondary;
    }
  }

  IconData _statusIcon(String status) {
    switch (status) {
      case 'unused':
        return Icons.vpn_key;
      case 'pending':
        return Icons.pending_actions;
      case 'used':
        return Icons.check_circle;
      case 'rejected':
        return Icons.do_not_disturb_on;
      case 'expired':
        return Icons.timer_off;
      case 'cancelled':
        return Icons.cancel;
      default:
        return Icons.help;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('إدارة الأكواد')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _generateCode,
        backgroundColor: AppTheme.primaryColor,
        icon: const Icon(Icons.add, color: Colors.white),
        label: const Text('توليد كود', style: TextStyle(color: Colors.white)),
      ),
      body: Column(
        children: [
          if (_pendingRequests.isNotEmpty) _buildPendingRequestsPanel(),
          Container(
            padding: const EdgeInsets.all(12),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  _buildFilterChip('الكل', _filterStatus == null, () {
                    _filterStatus = null;
                    _loadCodes();
                  }),
                  _buildFilterChip('غير مستخدم', _filterStatus == 'unused', () {
                    _filterStatus = 'unused';
                    _loadCodes();
                  }),
                  _buildFilterChip(
                    'بانتظار الموافقة',
                    _filterStatus == 'pending',
                    () {
                      _filterStatus = 'pending';
                      _loadCodes();
                    },
                  ),
                  _buildFilterChip('مستخدم', _filterStatus == 'used', () {
                    _filterStatus = 'used';
                    _loadCodes();
                  }),
                  _buildFilterChip('مرفوض', _filterStatus == 'rejected', () {
                    _filterStatus = 'rejected';
                    _loadCodes();
                  }),
                  _buildFilterChip('منتهي', _filterStatus == 'expired', () {
                    _filterStatus = 'expired';
                    _loadCodes();
                  }),
                  _buildFilterChip('ملغي', _filterStatus == 'cancelled', () {
                    _filterStatus = 'cancelled';
                    _loadCodes();
                  }),
                ],
              ),
            ),
          ),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _codes.isEmpty
                ? const Center(
                    child: Text(
                      'لا توجد أكواد',
                      style: TextStyle(
                        fontSize: 18,
                        color: AppTheme.textSecondary,
                      ),
                    ),
                  )
                : RefreshIndicator(
                    onRefresh: _loadCodes,
                    child: ListView.builder(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 80),
                      itemCount: _codes.length,
                      itemBuilder: (context, index) {
                        final c = _codes[index];
                        final status = c['status'] ?? '';
                        return Card(
                          margin: const EdgeInsets.only(bottom: 10),
                          child: Padding(
                            padding: const EdgeInsets.all(16),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Icon(
                                      _statusIcon(status),
                                      color: _statusColor(status),
                                      size: 20,
                                    ),
                                    const SizedBox(width: 8),
                                    Text(
                                      c['code'] ?? '',
                                      style: const TextStyle(
                                        fontSize: 18,
                                        fontWeight: FontWeight.bold,
                                        letterSpacing: 2,
                                      ),
                                    ),
                                    const Spacer(),
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                        vertical: 3,
                                      ),
                                      decoration: BoxDecoration(
                                        color: _statusColor(
                                          status,
                                        ).withValues(alpha: 0.15),
                                        borderRadius: BorderRadius.circular(6),
                                      ),
                                      child: Text(
                                        _statusArabic(status),
                                        style: TextStyle(
                                          fontSize: 11,
                                          color: _statusColor(status),
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                const Divider(height: 20),
                                _buildInfoRow(
                                  'الدورة',
                                  c['course_title'] ?? '',
                                ),
                                _buildInfoRow(
                                  'الطالب',
                                  c['student_name'] ?? '-',
                                ),
                                _buildInfoRow(
                                  'الهاتف',
                                  c['student_phone'] ?? '-',
                                ),
                                if (status == 'unused')
                                  Align(
                                    alignment: Alignment.centerLeft,
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        TextButton.icon(
                                          onPressed: () {
                                            Clipboard.setData(
                                              ClipboardData(
                                                text: c['code'] ?? '',
                                              ),
                                            );
                                            ScaffoldMessenger.of(
                                              context,
                                            ).showSnackBar(
                                              const SnackBar(
                                                content: Text('تم نسخ الكود'),
                                              ),
                                            );
                                          },
                                          icon: const Icon(
                                            Icons.copy,
                                            size: 16,
                                          ),
                                          label: const Text('نسخ'),
                                        ),
                                        TextButton.icon(
                                          onPressed: () =>
                                              _cancelCode(c['code_id'] as int),
                                          icon: const Icon(
                                            Icons.cancel,
                                            size: 16,
                                            color: AppTheme.errorColor,
                                          ),
                                          label: const Text(
                                            'إلغاء',
                                            style: TextStyle(
                                              color: AppTheme.errorColor,
                                            ),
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
          ),
        ],
      ),
    );
  }

  Widget _buildFilterChip(String label, bool selected, VoidCallback onTap) {
    return Padding(
      padding: const EdgeInsets.only(left: 8),
      child: FilterChip(
        label: Text(label),
        selected: selected,
        onSelected: (_) => onTap(),
        selectedColor: AppTheme.primaryColor.withValues(alpha: 0.15),
        checkmarkColor: AppTheme.primaryColor,
      ),
    );
  }

  Widget _buildPendingRequestsPanel() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
      color: AppTheme.warningColor.withValues(alpha: 0.08),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.pending_actions, color: AppTheme.warningColor),
              const SizedBox(width: 8),
              Text(
                'طلبات دخول معلقة (${_pendingRequests.length})',
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          SizedBox(
            height: 190,
            child: ListView.builder(
              scrollDirection: Axis.horizontal,
              itemCount: _pendingRequests.length,
              itemBuilder: (context, index) {
                final r = _pendingRequests[index];
                return SizedBox(
                  width: 320,
                  child: Card(
                    margin: const EdgeInsets.only(left: 10, bottom: 4),
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              const Icon(
                                Icons.vpn_key,
                                size: 18,
                                color: AppTheme.primaryColor,
                              ),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  r['code'] ?? '',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.bold,
                                    letterSpacing: 1.5,
                                  ),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          _buildInfoRow('الطالب', r['student_name'] ?? '-'),
                          _buildInfoRow('الهاتف', r['student_phone'] ?? '-'),
                          _buildInfoRow('الدورة', r['course_title'] ?? '-'),
                          _buildInfoRow(
                            'الجهاز',
                            '${r['platform'] ?? 'unknown'} / ${r['device_id'] ?? '-'}',
                          ),
                          const Spacer(),
                          Row(
                            children: [
                              Expanded(
                                child: ElevatedButton.icon(
                                  onPressed: () => _approveRequest(r),
                                  icon: const Icon(Icons.check, size: 16),
                                  label: const Text('موافقة'),
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: AppTheme.successColor,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: OutlinedButton.icon(
                                  onPressed: () => _rejectRequest(r),
                                  icon: const Icon(Icons.close, size: 16),
                                  label: const Text('رفض'),
                                  style: OutlinedButton.styleFrom(
                                    foregroundColor: AppTheme.errorColor,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildInfoRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Row(
        children: [
          Text(
            '$label: ',
            style: const TextStyle(fontSize: 13, color: AppTheme.textSecondary),
          ),
          Expanded(
            child: Text(
              value,
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500),
            ),
          ),
        ],
      ),
    );
  }
}
