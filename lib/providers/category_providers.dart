import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/models/category.dart';
import '../data/repositories/repositories.dart';
import 'database_providers.dart';
import 'quick_preset_providers.dart';

/// All expense and income categories.
final categoriesProvider =
    AsyncNotifierProvider<CategoriesNotifier, List<Category>>(
      CategoriesNotifier.new,
    );

class CategoriesNotifier extends AsyncNotifier<List<Category>> {
  CategoryRepository get _repo => ref.read(categoryRepositoryProvider);

  @override
  Future<List<Category>> build() => _repo.getAll();

  Future<void> reload() async {
    state = await AsyncValue.guard(_repo.getAll);
  }

  Future<Category> addCategory({
    required String name,
    required CategoryType type,
    String iconKey = 'category',
    int? sortOrder,
  }) async {
    final category = await _repo.create(
      name: name,
      type: type,
      iconKey: iconKey,
      sortOrder: sortOrder,
    );
    await reload();
    return category;
  }

  Future<Category> updateCategory(Category category) async {
    final updated = await _repo.update(category);
    await reload();
    return updated;
  }

  Future<void> deleteCategory(int id) async {
    await _repo.delete(id);
    await reload();
    // Presets that referenced the deleted category are cleared by the
    // database (`ON DELETE SET NULL`), so refresh their state as well.
    ref.invalidate(quickPresetsProvider);
  }
}

final expenseCategoriesProvider = Provider<AsyncValue<List<Category>>>((ref) {
  return ref
      .watch(categoriesProvider)
      .whenData(
        (categories) =>
            categories.where((c) => c.isExpense).toList(growable: false),
      );
});

final incomeCategoriesProvider = Provider<AsyncValue<List<Category>>>((ref) {
  return ref
      .watch(categoriesProvider)
      .whenData(
        (categories) =>
            categories.where((c) => c.isIncome).toList(growable: false),
      );
});
