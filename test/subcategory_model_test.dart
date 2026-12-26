import 'package:flutter_test/flutter_test.dart';
import 'package:mita_motivate/features/motivation/data/models/subcategory_model.dart';

void main() {
  group('SubcategoryModel identifiers', () {
    test('keeps route slug separate from the Supabase database UUID', () {
      final model = SubcategoryModel(
        id: 'daily_motivation',
        databaseId: '169094f8-cb5f-4af9-b2a3-217ba885f1fd',
        title: 'Daily motivation',
        categoryId: 'mindfulness',
        accessLevel: 'paid',
      );

      final restored = SubcategoryModel.fromJsonV2(model.toJson());

      expect(restored.id, 'daily_motivation');
      expect(restored.databaseId, '169094f8-cb5f-4af9-b2a3-217ba885f1fd');
      expect(restored.isPaid, isTrue);
    });

    test('legacy cached payload remains readable without a database UUID', () {
      final restored = SubcategoryModel.fromJsonV2({
        'id': 'daily_motivation',
        'title': 'Daily motivation',
        'categoryId': 'mindfulness',
        'accessLevel': 'paid',
      });

      expect(restored.id, 'daily_motivation');
      expect(restored.databaseId, isNull);
      expect(restored.isPaid, isTrue);
    });
  });
}
