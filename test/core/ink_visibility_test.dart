import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quizhub/core/design_system/app_colors.dart';
import 'package:quizhub/core/design_system/app_theme.dart';
import 'package:quizhub/core/widgets/fb_widgets.dart';

// Flutter 3.47 báo lỗi khi ListTile nằm trong lớp có nền màu (Container.color,
// DecoratedBox...) vì lớp đó che hiệu ứng chạm. FlatSection phải vẽ nền bằng
// Material để các ListTile bên trong vẫn có hiệu ứng.
void main() {
  testWidgets(
    'ListTile trong FlatSection: chạm không lỗi, nền nằm trên Material',
    (tester) async {
      var taps = 0;
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          home: Scaffold(
            body: FlatSection(
              child: Column(
                children: [
                  ListTile(title: const Text('Mục A'), onTap: () => taps++),
                  ListTile(title: const Text('Mục B'), onTap: () {}),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      final material = tester.widget<Material>(
        find
            .descendant(
              of: find.byType(FlatSection),
              matching: find.byType(Material),
            )
            .first,
      );
      expect(material.color, AppColors.white);

      // Giữ ngón tay để hiệu ứng chạm hiện, rồi nhả.
      final gesture = await tester.startGesture(
        tester.getCenter(find.text('Mục A')),
      );
      await tester.pump(const Duration(milliseconds: 150));
      expect(tester.takeException(), isNull);
      await gesture.up();
      await tester.pumpAndSettle();
      expect(taps, 1);
    },
  );

  testWidgets('FlatSection giữ padding và chiều ngang đầy đủ', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        home: const Scaffold(
          body: Align(
            alignment: Alignment.topLeft,
            child: FlatSection(padding: EdgeInsets.all(10), child: Text('x')),
          ),
        ),
      ),
    );
    final box = tester.getRect(find.byType(FlatSection));
    expect(
      box.width,
      tester.view.physicalSize.width / tester.view.devicePixelRatio,
    );
    expect(
      tester.getTopLeft(find.text('x')) - box.topLeft,
      const Offset(10, 10),
    );
  });
}
