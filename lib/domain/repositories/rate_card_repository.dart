import '../entities/rate_card.dart';

abstract class RateCardRepository {
  Future<List<RateCard>> getAll({bool includeArchived = false});
  Future<RateCard?> getById(String id);
  Future<void> create({
    required String name,
    String? description,
    required int ratePaise,
    int sortOrder = 0,
  });
  Future<void> update({
    required String id,
    required String name,
    String? description,
    required int ratePaise,
    required int sortOrder,
  });
  Future<void> setArchived(String id, bool isArchived);
}
