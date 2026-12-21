import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:scotsnow/ui/core/theme/app_theme.dart';
import 'package:scotsnow/ui/features/hills/widgets/alpine_card_backdrop.dart';

void main() {
  testWidgets('backdrop repaints only when its visual inputs change', (
    tester,
  ) async {
    var seedKey = 'glencoe';
    var tintColor = AppTheme.iceCyan;
    var theme = AppTheme.darkAlpine();

    Widget buildBackdrop() {
      return MaterialApp(
        theme: theme,
        home: AlpineCardBackdrop(
          seedKey: seedKey,
          tintColor: tintColor,
          child: const SizedBox(width: 100, height: 100),
        ),
      );
    }

    CustomPainter painter() =>
        tester.widget<CustomPaint>(find.byType(CustomPaint)).painter!;

    await tester.pumpWidget(buildBackdrop());
    final initialPainter = painter();
    expect(initialPainter.shouldRepaint(initialPainter), isFalse);

    await tester.pumpWidget(buildBackdrop());
    final unchangedPainter = painter();
    expect(unchangedPainter.shouldRepaint(initialPainter), isFalse);

    seedKey = 'cairngorm';
    await tester.pumpWidget(buildBackdrop());
    var changedPainter = painter();
    expect(changedPainter.shouldRepaint(unchangedPainter), isTrue);

    seedKey = 'cairngorm';
    tintColor = AppTheme.amberWarn;
    await tester.pumpWidget(buildBackdrop());
    final tintedPainter = painter();
    expect(tintedPainter.shouldRepaint(changedPainter), isTrue);

    theme = AppTheme.daylightSnow();
    await tester.pumpWidget(buildBackdrop());
    changedPainter = painter();
    expect(changedPainter.shouldRepaint(tintedPainter), isTrue);
  });
}
