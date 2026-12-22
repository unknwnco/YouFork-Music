import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:youpipe_music/innertube/models.dart';
import 'package:youpipe_music/ui/widgets/shelves.dart';

void main() {
  Future<void> mount(WidgetTester tester, Widget shelf, double width) => tester.pumpWidget(
    ProviderScope(
      child: MaterialApp(
        home: Scaffold(
          body: Align(
            alignment: Alignment.topLeft,
            child: SizedBox(width: width, child: shelf),
          ),
        ),
      ),
    ),
  );
  Finder list() => find.byType(ListView);
  ScrollPosition position(WidgetTester tester) =>
      tester.state<ScrollableState>(find.descendant(of: list(), matching: find.byType(Scrollable))).position;

  testWidgets('a mixed carousel aligns both the next card and the final group of cards', (tester) async {
    await mount(
      tester,
      const CardCarousel(
        items: [
          PlaylistItem(id: 'mix', title: 'Mix'),
          SongItem(videoId: 'clip', title: 'Clip', artists: [], isVideo: true),
          PlaylistItem(id: 'versions', title: 'Versions'),
          PlaylistItem(id: 'remixes', title: 'Remixes'),
        ],
      ),
      380,
    );
    await tester.drag(list(), const Offset(-136, 0));
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(find.text('Clip')).dx, closeTo(16, 1));

    await tester.drag(list(), const Offset(-360, 0));
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(find.text('Versions')).dx, closeTo(16, 1));
    expect(tester.getTopRight(find.text('Remixes')).dx, lessThan(380));
    expect(position(tester).pixels, closeTo(position(tester).maxScrollExtent, 1));
  });

  testWidgets('quick picks settle on columns measured from the shelf width', (tester) async {
    await mount(
      tester,
      const QuickPicksGrid(
        rows: 1,
        items: [
          PlaylistItem(id: 'first', title: 'First'),
          PlaylistItem(id: 'second', title: 'Second'),
          PlaylistItem(id: 'third', title: 'Third'),
        ],
      ),
      300,
    );
    final firstTitleX = tester.getTopLeft(find.text('First')).dx;
    await tester.drag(list(), const Offset(-180, 0));
    await tester.pumpAndSettle();
    expect(position(tester).pixels, closeTo(264, 1));
    expect(tester.getTopLeft(find.text('Second')).dx, closeTo(firstTitleX, 1));
  });
}
