import 'package:flutter/material.dart';

import '../../domain/entities/cart_item.dart';

/// Auto-scrolls a billing cart [ScrollController] after a frame when an item
/// is appended or an off-screen item's quantity increases.
void scheduleCartScrollOnChange({
  required ScrollController controller,
  required List<CartItem> previous,
  required List<CartItem> current,
}) {
  if (current.isEmpty) return;

  final isNewLineAdded = current.length > previous.length;
  int? incrementedIndex;
  if (!isNewLineAdded && current.length == previous.length) {
    for (int i = 0; i < current.length; i++) {
      if (current[i].product.id == previous[i].product.id &&
          current[i].quantity > previous[i].quantity) {
        incrementedIndex = i;
        break;
      }
    }
  }

  if (!isNewLineAdded && incrementedIndex == null) return;

  WidgetsBinding.instance.addPostFrameCallback((_) {
    if (!controller.hasClients) return;
    final pos = controller.position;
    if (pos.maxScrollExtent <= 0) return;

    if (isNewLineAdded) {
      controller.animateTo(
        pos.maxScrollExtent,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOut,
      );
      return;
    }

    if (incrementedIndex != null && current.length > 1) {
      final approxOffset =
          (incrementedIndex / (current.length - 1)) * pos.maxScrollExtent;
      final viewportTop = pos.pixels;
      final viewportBottom = pos.pixels + pos.viewportDimension;
      if (approxOffset < viewportTop || approxOffset > viewportBottom - 56) {
        controller.animateTo(
          approxOffset.clamp(0.0, pos.maxScrollExtent),
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOut,
        );
      }
    }
  });
}
