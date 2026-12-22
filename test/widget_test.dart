import 'package:flutter_test/flutter_test.dart';
import 'package:mita_motivate/features/motivation/data/models/category_model.dart';
import 'package:mita_motivate/features/motivation/data/models/item_entity.dart';
import 'package:mita_motivate/features/motivation/data/models/quote_item_model.dart';

void main() {
  group('Mita content models', () {
    test('category maps the Supabase slug to its category type', () {
      final category = CategoryModel.fromJson({
        'id': 'music',
        'title': 'Music',
        'icon': 'music_note',
      });

      expect(category.id, 'music');
      expect(category.type, CategoryType.music);
      expect(category.icon, 'music_note');
    });

    test('quote model preserves the legacy content identifier', () {
      final quote = QuoteItemModel.fromJson(
        {
          'id': 'q1',
          'title': 'A small step',
          'content': 'One step at a time.',
        },
        categoryId: 'quotes',
        subcategoryId: 'law_of_attraction',
      );

      expect(quote.id, 'q1');
      expect(quote.categoryType, CategoryType.quotes);
      expect(quote.subcategoryId, 'law_of_attraction');
      expect(quote.content, 'One step at a time.');
    });
  });
}
