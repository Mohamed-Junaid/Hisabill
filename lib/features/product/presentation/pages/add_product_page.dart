import 'package:flutter/material.dart';
import '../widgets/product_form_widget.dart';

class AddProductPage extends StatelessWidget {
  final String? initialBarcode;
  const AddProductPage({super.key, this.initialBarcode});

  @override
  Widget build(BuildContext context) {
    return ProductFormWidget(initialBarcode: initialBarcode);
  }
}
