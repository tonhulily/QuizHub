import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quizhub/core/design_system/app_colors.dart';
import 'package:quizhub/core/widgets/user_avatar.dart';

void main() {
  Future<void> pump(WidgetTester tester, {required bool border}) =>
      tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: UserAvatar(name: 'Sơn', size: 100, showBorder: border),
            ),
          ),
        ),
      );

  testWidgets('có viền: ảnh cắt tròn nhỏ hơn vòng ngoài một bề dày viền', (
    tester,
  ) async {
    await pump(tester, border: true);
    final border = (100 * 0.033).clamp(2.0, 6.0);
    final clip = tester.getSize(find.byType(ClipOval));
    expect(clip.width, closeTo(100 - 2 * border, 0.01));
    expect(clip.height, closeTo(100 - 2 * border, 0.01));

    final box = tester.widget<Container>(find.byType(Container).first);
    final deco = box.decoration! as BoxDecoration;
    expect(deco.shape, BoxShape.circle);
    expect(deco.color, AppColors.white);
  });

  testWidgets('không viền: ảnh cắt tròn đúng bằng vòng ngoài', (tester) async {
    await pump(tester, border: false);
    expect(tester.getSize(find.byType(ClipOval)), const Size(100, 100));
  });
}
