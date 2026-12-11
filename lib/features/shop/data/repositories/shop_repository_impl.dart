import 'dart:async';

import 'package:fpdart/fpdart.dart';
import '../../../../core/cloud/cloud_auth_service.dart';
import '../../../../core/cloud/cloud_sync_service.dart';
import '../../../../core/data/hive_database.dart';
import '../../../../core/error/failure.dart';
import '../../domain/entities/shop.dart';
import '../../domain/repositories/shop_repository.dart';
import '../models/shop_model.dart';

class ShopRepositoryImpl implements ShopRepository {
  static const String shopKey = 'shop_details';

  @override
  Future<Either<Failure, Shop>> getShop() async {
    try {
      final box = HiveDatabase.shopBox;
      final shop = box.get(shopKey);
      if (shop != null) {
        return Right(shop);
      } else {
        // Return default shop if not found
        return const Right(Shop(
            name: 'My Store',
            addressLine1: '123 Main Street',
            addressLine2: 'City, State - 000000',
            phoneNumber: '+1 000-000-0000',
            upiId: 'store@upi',
            footerText: 'Thank you, Visit again!!!'));
      }
    } catch (e) {
      return Left(CacheFailure(e.toString()));
    }
  }

  @override
  Future<Either<Failure, void>> updateShop(Shop shop) async {
    try {
      final box = HiveDatabase.shopBox;
      final model = ShopModel.fromEntity(shop);
      await box.put(shopKey, model);
      if (CloudAuthService.instance.activeShopId != null) {
        unawaited(
          CloudSyncService.instance.enqueue('update_shop', model.toCloudJson()),
        );
      }
      return const Right(null);
    } catch (e) {
      return Left(CacheFailure(e.toString()));
    }
  }
}
