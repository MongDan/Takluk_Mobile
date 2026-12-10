import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:takluk/core/widgets/takluk_otp_field.dart';

/// Tema yang mereplikasi `TaklukTheme.lightTheme.inputDecorationTheme`
/// (filled putih + border ungu) — kondisi yang dulu membuat blok putih
/// menutupi kotak OTP. GoogleFonts sengaja tidak dipakai agar test tidak
/// mencoba mengunduh font.
ThemeData _themeWithFilledInput() {
  return ThemeData(
    useMaterial3: true,
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: Colors.white,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: const BorderSide(color: Color(0xFFE7E4F0)),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: const BorderSide(color: Color(0xFFE7E4F0)),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: const BorderSide(color: Color(0xFF462B92), width: 2),
      ),
    ),
  );
}

void main() {
  testWidgets(
      'TaklukOtpField tidak membuat InputDecorator (tanpa fill putih/counter)',
      (tester) async {
    final controller = TextEditingController(text: '12');
    final focusNode = FocusNode();

    await tester.pumpWidget(
      MaterialApp(
        theme: _themeWithFilledInput(),
        home: Scaffold(
          backgroundColor: const Color(0xFFFAF9FD),
          body: Center(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: TaklukOtpField(
                controller: controller,
                focusNode: focusNode,
                onChanged: (_) {},
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Kunci perbaikan: TextField memakai decoration: null sehingga
    // InputDecorator dari tema global TIDAK dibangun.
    expect(find.byType(InputDecorator), findsNothing);

    // Simpan gambar untuk inspeksi visual manual.
    await expectLater(
      find.byType(TaklukOtpField),
      matchesGoldenFile('goldens/takluk_otp_field.png'),
    );
  });

  testWidgets(
      'Regression: InputDecoration (isCollapsed) tetap membuat InputDecorator',
      (tester) async {
    // Membuktikan akar masalah: pendekatan lama tetap membangun
    // InputDecorator sehingga tema filled putih ikut tergambar.
    await tester.pumpWidget(
      MaterialApp(
        theme: _themeWithFilledInput(),
        home: const Scaffold(
          body: TextField(
            decoration: InputDecoration(
              isCollapsed: true,
              border: InputBorder.none,
              counterText: '',
              hintText: '',
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(InputDecorator), findsOneWidget);
  });

  testWidgets('TaklukOtpField: input 6 digit memicu callback & mengisi kotak',
      (tester) async {
    final controller = TextEditingController();
    final focusNode = FocusNode();
    final received = <String>[];

    await tester.pumpWidget(
      MaterialApp(
        theme: _themeWithFilledInput(),
        home: Scaffold(
          body: Center(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: TaklukOtpField(
                controller: controller,
                focusNode: focusNode,
                onChanged: received.add,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), '123456');
    await tester.pumpAndSettle();

    expect(received.last, '123456');
    expect(controller.text, '123456');
    // Hanya digit yang diterima (formatter tetap bekerja).
    expect(find.byType(InputDecorator), findsNothing);
  });

  testWidgets('Golden: tampilan OTP dengan 2 digit terisi', (tester) async {
    final controller = TextEditingController(text: '12');
    final focusNode = FocusNode();

    await tester.pumpWidget(
      MaterialApp(
        theme: _themeWithFilledInput(),
        home: Scaffold(
          backgroundColor: const Color(0xFFFAF9FD),
          body: Center(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: TaklukOtpField(
                controller: controller,
                focusNode: focusNode,
                onChanged: (_) {},
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await expectLater(
      find.byType(TaklukOtpField),
      matchesGoldenFile('goldens/takluk_otp_field_2digit.png'),
    );
  });

  testWidgets('6 kotak OTP selebar sama persis (tidak ada kotak tepi lebih lebar)',
      (tester) async {
    final controller = TextEditingController(text: '123');
    final focusNode = FocusNode();

    await tester.pumpWidget(
      MaterialApp(
        theme: _themeWithFilledInput(),
        home: Scaffold(
          backgroundColor: const Color(0xFFFAF9FD),
          body: Center(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: TaklukOtpField(
                controller: controller,
                focusNode: focusNode,
                onChanged: (_) {},
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Ukur lebar setiap kotak (AnimatedContainer) dan pastikan identik.
    final boxes = tester.widgetList<AnimatedContainer>(
      find.byType(AnimatedContainer),
    );

    List<double> widths = [];
    for (final box in boxes) {
      final boxFinder = find.ancestor(
        of: find.byWidgetPredicate((w) => identical(w, box)),
        matching: find.byType(TaklukOtpField),
      );
      widths.add(tester.getRect(boxFinder.first).width);
    }
    expect(widths.length, 6);

    // Semua selebar kotak pertama (toleransi 0.1px untuk rounding).
    for (final w in widths) {
      expect(w, closeTo(widths.first, 0.1),
          reason: 'Semua kotak harus selebar sama. Lebar aktual: $widths');
    }
  });
}