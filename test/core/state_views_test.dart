import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quizhub/core/bloc/paged_cubit.dart';
import 'package:quizhub/core/design_system/app_theme.dart';
import 'package:quizhub/core/widgets/paged_list.dart';
import 'package:quizhub/core/widgets/state_views.dart';
import 'package:quizhub/data/models/cursor_page.dart';

Widget _host({
  required Size size,
  required double textScale,
  bool compact = false,
}) => MaterialApp(
  theme: AppTheme.lightTheme,
  home: MediaQuery(
    data: MediaQueryData(size: size, textScaler: TextScaler.linear(textScale)),
    child: Scaffold(
      body: Center(
        child: SizedBox(
          width: size.width,
          height: size.height,
          child: EmptyView(
            title: 'Không tìm thấy kết quả phù hợp với từ khóa của bạn',
            message:
                'Hãy thử từ khóa khác hoặc kiểm tra lại chính tả rồi tìm lại.',
            compact: compact,
          ),
        ),
      ),
    ),
  ),
);

void main() {
  testWidgets('EmptyView không tràn khi vùng hẹp và chữ phóng to 2x', (
    tester,
  ) async {
    await tester.pumpWidget(_host(size: const Size(320, 300), textScale: 2));
    await tester.pumpAndSettle();
    
    expect(tester.takeException(), isNull);
    expect(find.byType(SingleChildScrollView), findsOneWidget);
    expect(
      find.text('Hãy thử từ khóa khác hoặc kiểm tra lại chính tả rồi tìm lại.'),
      findsOneWidget,
    );
  });

  testWidgets('EmptyView vẫn căn giữa khi đủ chỗ', (tester) async {
    await tester.pumpWidget(_host(size: const Size(400, 800), textScale: 1));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    final center = tester.getCenter(find.byType(EmptyView));
    final title = tester.getCenter(
      find.text('Không tìm thấy kết quả phù hợp với từ khóa của bạn'),
    );
    expect(title.dy, greaterThan(center.dy - 300));
    expect(title.dy, lessThan(center.dy + 300));
  });

  testWidgets('EmptyView trong vùng cao vô hạn (ListView) vẫn dựng được', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        home: const Scaffold(
          body: SingleChildScrollView(
            child: EmptyView(title: 'Trống', message: 'Chưa có dữ liệu'),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('Trống'), findsOneWidget);
  });

  testWidgets('PagedListView trống ở 320x640, chữ 2x: không tràn (ca của QA)', (
    tester,
  ) async {
    final cubit = PagedCubit<int>((_) async => const CursorPage<int>())..load();
    addTearDown(cubit.close);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        home: MediaQuery(
          data: const MediaQueryData(
            size: Size(320, 640),
            textScaler: TextScaler.linear(2),
          ),
          child: Scaffold(
            body: BlocProvider.value(
              value: cubit,
              child: PagedListView<int>(
                itemBuilder: (_, i) => Text('$i'),
                emptyView: const EmptyView(
                  title: 'Không tìm thấy cuộc trò chuyện',
                  message: 'Hãy thử từ khóa khác.',
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('Không tìm thấy cuộc trò chuyện'), findsOneWidget);
  });

  for (final compact in [false, true]) {
    testWidgets('ErrorView (compact=$compact) không tràn ở vùng hẹp, chữ 2x', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          home: MediaQuery(
            data: const MediaQueryData(
              size: Size(320, 300),
              textScaler: TextScaler.linear(2),
            ),
            child: Scaffold(
              body: SizedBox(
                width: 320,
                height: 300,
                child: ErrorView(
                  message: 'Lỗi kết nối. Vui lòng kiểm tra mạng và thử lại.',
                  onRetry: () {},
                  compact: compact,
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text('Thử lại'), findsOneWidget);
    });
  }

  testWidgets('EmptyView compact không tràn ở vùng hẹp, chữ 2x', (
    tester,
  ) async {
    await tester.pumpWidget(
      _host(size: const Size(320, 260), textScale: 2, compact: true),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
  });

  for (final scale in [1.0, 2.0]) {
    testWidgets('kéo để làm mới trong vùng trống vẫn hoạt động (chữ x$scale)', (
      tester,
    ) async {
      var loads = 0;
      final cubit = PagedCubit<int>((_) async {
        loads++;
        return const CursorPage<int>();
      })..load();
      addTearDown(cubit.close);
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          home: MediaQuery(
            data: MediaQueryData(
              size: const Size(320, 640),
              textScaler: TextScaler.linear(scale),
            ),
            child: Scaffold(
              body: BlocProvider.value(
                value: cubit,
                child: PagedListView<int>(
                  itemBuilder: (_, i) => Text('$i'),
                  emptyView: const EmptyView(
                    title: 'Không tìm thấy cuộc trò chuyện',
                    message: 'Hãy thử từ khóa khác.',
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final before = loads;
      await tester.dragFrom(const Offset(160, 200), const Offset(0, 300));
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump(const Duration(seconds: 2));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(loads - before, 1, reason: 'phải làm mới đúng 1 lần');
    });
  }
}
