import 'package:hive/hive.dart';
import '../../domain/entities/shop.dart';

part 'shop_model.g.dart';

@HiveType(typeId: 1)
class ShopModel extends Shop {
  @override
  @HiveField(0)
  final String name;
  @override
  @HiveField(1)
  final String addressLine1;
  @override
  @HiveField(2)
  final String addressLine2;
  @override
  @HiveField(3)
  final String phoneNumber;
  @override
  @HiveField(4)
  final String upiId;
  @override
  @HiveField(5)
  final String footerText;
  @override
  @HiveField(6, defaultValue: '')
  final String trn;

  const ShopModel({
    required this.name,
    required this.addressLine1,
    required this.addressLine2,
    required this.phoneNumber,
    required this.upiId,
    required this.footerText,
    this.trn = '',
  }) : super(
          name: name,
          addressLine1: addressLine1,
          addressLine2: addressLine2,
          phoneNumber: phoneNumber,
          upiId: upiId,
          footerText: footerText,
          trn: trn,
        );

  factory ShopModel.fromEntity(Shop shop) {
    return ShopModel(
      name: shop.name,
      addressLine1: shop.addressLine1,
      addressLine2: shop.addressLine2,
      phoneNumber: shop.phoneNumber,
      upiId: shop.upiId,
      footerText: shop.footerText,
      trn: shop.trn,
    );
  }

  Shop toEntity() => this;

  Map<String, dynamic> toCloudJson() => {
        'name': name,
        'address_line1': addressLine1,
        'address_line2': addressLine2,
        'phone_number': phoneNumber,
        'upi_id': upiId,
        'footer_text': footerText,
        'trn': trn,
      };

  factory ShopModel.fromCloudJson(Map<String, dynamic> json) {
    return ShopModel(
      name: (json['name'] as String?) ?? '',
      addressLine1: (json['address_line1'] as String?) ?? '',
      addressLine2: (json['address_line2'] as String?) ?? '',
      phoneNumber: (json['phone_number'] as String?) ?? '',
      upiId: (json['upi_id'] as String?) ?? '',
      footerText: (json['footer_text'] as String?) ?? '',
      trn: (json['trn'] as String?) ?? '',
    );
  }
}
