import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timetable_maker/widgets/common/shimmer_loading.dart';

void main() {
  testWidgets('a list skeleton taller than its box draws fewer rows, no overflow', (tester) async {
    // Acad Drives asks for 8 rows of 56 in a 520-high box: 512 needed, 488 free.
    await tester.pumpWidget(const MaterialApp(
      home: Scaffold(
        body: SizedBox(height: 520, child: GenericListSkeleton(count: 8, itemHeight: 56)),
      ),
    ));
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(find.byType(ShimmerBlock), findsNWidgets(7));
  });
}
