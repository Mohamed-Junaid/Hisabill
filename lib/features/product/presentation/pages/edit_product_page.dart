import 'package:flutter/material.dart';
import '../../domain/entities/product.dart';
import '../widgets/product_form_widget.dart';

class EditProductPage extends StatelessWidget {
  final Product product;
  const EditProductPage({super.key, required this.product});

  @override
  Widget build(BuildContext context) {
    return ProductFormWidget(initialProduct: product);
  }
}
