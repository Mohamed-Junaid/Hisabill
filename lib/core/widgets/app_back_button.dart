import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../theme/app_theme.dart';

/// Curved-square icon button for AppBar back navigation.
class AppBackButton extends StatelessWidget {
  final VoidCallback? onPressed;
  final String fallbackRoute;

  const AppBackButton({
    super.key,
    this.onPressed,
    this.fallbackRoute = '/',
  });

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Tooltip(
        message: 'Back',
        child: Material(
          color: AppTheme.backgroundColor,
          borderRadius: BorderRadius.circular(12),
          child: InkWell(
            onTap: onPressed ??
                () {
                  if (context.canPop()) {
                    context.pop();
                  } else {
                    context.go(fallbackRoute);
                  }
                },
            borderRadius: BorderRadius.circular(12),
            child: Container(
              width: 40,
              height: 40,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppTheme.borderColor),
              ),
              child: const Icon(
                Icons.arrow_back_ios_new_rounded,
                size: 18,
                color: AppTheme.primaryColor,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
