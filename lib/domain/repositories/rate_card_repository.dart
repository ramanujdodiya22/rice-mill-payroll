import '../entities/rate_card.dart';

abstract class RateCardRepository {
  Future<List<RateCard>> getAll({bool includeArchived = false, String? workDate});
  Future<RateCard?> getById(String id, {String? workDate});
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
    String? effectiveDate,
  });
  Future<void> setArchived(String id, bool isArchived);
}
