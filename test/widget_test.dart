import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:teacher_app/main.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await Supabase.initialize(
      url: 'https://dveeuswurakkzuzkadlo.supabase.co',
      publishableKey:
          'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6ImR2ZWV1c3d1cmFra3p1emthZGxvIiwicm9sZSI6ImFub24iLCJpYXQiOjE3ODIzMDQwMTAsImV4cCI6MjA5Nzg4MDAxMH0.ylRxePr_s8QlDui3AiQmHTTukZGtVn6k5iBfkK7cXjI',
    );
  });

  testWidgets('App launches', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1080, 1920);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(const TeacherApp());
    await tester.pumpAndSettle();
  });
}
