import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/cloud/cloud_auth_service.dart';
import '../../../../core/cloud/cloud_sync_service.dart';
import '../../../../core/cloud/supabase_config.dart';
import '../../../../core/services/app_settings_service.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/app_back_button.dart';
import '../../../shop/domain/entities/shop.dart';
import '../../../shop/presentation/bloc/shop_bloc.dart';

class CreateShopPage extends StatefulWidget {
  const CreateShopPage({super.key});

  @override
  State<CreateShopPage> createState() => _CreateShopPageState();
}

class _CreateShopPageState extends State<CreateShopPage> {
  final _formKey = GlobalKey<FormState>();
  final _shopNameController = TextEditingController();
  final _ownerNameController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _phoneController = TextEditingController();
  final _addressController = TextEditingController();
  final _trnController = TextEditingController();

  late AppCurrency _selectedCurrency;
  bool _obscurePassword = true;
  bool _showOptional = false;
  bool _isSubmitting = false;
  String? _errorText;

  @override
  void initState() {
    super.initState();
    _selectedCurrency = AppSettingsService.instance.currentCurrency;
  }

  @override
  void dispose() {
    _shopNameController.dispose();
    _ownerNameController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    _phoneController.dispose();
    _addressController.dispose();
    _trnController.dispose();
    super.dispose();
  }

  Future<void> _onCreateShopPressed() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() {
      _isSubmitting = true;
      _errorText = null;
    });

    await AppSettingsService.instance.setCurrency(_selectedCurrency);
    if (!mounted) return;

    if (SupabaseConfig.isConfigured) {
      final res = await CloudAuthService.instance.createShopAccount(
        shopName: _shopNameController.text.trim(),
        ownerName: _ownerNameController.text.trim(),
        email: _emailController.text.trim(),
        password: _passwordController.text,
        currency: _selectedCurrency,
        phone: _phoneController.text.trim(),
        address1: _addressController.text.trim(),
        trn: _trnController.text.trim(),
      );
      if (!mounted) return;

      if (!res.success) {
        setState(() {
          _isSubmitting = false;
          _errorText = res.errorMessage ?? 'Could not create shop.';
        });
        return;
      }

      if (res.requiresEmailConfirmation) {
        setState(() => _isSubmitting = false);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Check your email to confirm, then log in.'),
          ),
        );
        context.go('/login');
        return;
      }
    }

    final shopState = context.read<ShopBloc>().state;
    final existing = shopState is ShopLoaded
        ? shopState.shop
        : const Shop(
            name: 'My Store',
            addressLine1: '',
            addressLine2: '',
            phoneNumber: '',
            upiId: '',
            footerText: 'Thank you, Visit again!',
          );

    final updatedShop = Shop(
      name: _shopNameController.text.trim(),
      addressLine1: _addressController.text.trim().isNotEmpty
          ? _addressController.text.trim()
          : existing.addressLine1,
      addressLine2: existing.addressLine2,
      phoneNumber: _phoneController.text.trim().isNotEmpty
          ? _phoneController.text.trim()
          : existing.phoneNumber,
      upiId: existing.upiId,
      footerText: existing.footerText,
      trn: _trnController.text.trim().isNotEmpty
          ? _trnController.text.trim()
          : existing.trn,
    );

    context.read<ShopBloc>().add(UpdateShopEvent(updatedShop));
    if (CloudAuthService.instance.isSignedIn) {
      CloudSyncService.instance.startRealtime();
      CloudSyncService.instance.setAppForeground(true);
      await CloudSyncService.instance.pushAllLocalToCloud();
    }
    if (!mounted) return;
    context.go('/');
  }

  void _showCurrencyPicker() {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.white,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetCtx) {
        return SafeArea(
          top: false,
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.of(sheetCtx).size.height * 0.7,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const SizedBox(height: 10),
                Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Colors.grey[300],
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                const Padding(
                  padding: EdgeInsets.fromLTRB(20, 16, 20, 10),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      'Select Currency',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        color: AppTheme.inkColor,
                      ),
                    ),
                  ),
                ),
                Flexible(
                  child: ListView.separated(
                    shrinkWrap: true,
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
                    itemCount: AppSettingsService.supportedCurrencies.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 6),
                    itemBuilder: (_, index) {
                      final curr = AppSettingsService.supportedCurrencies[index];
                      final isSelected = curr.code == _selectedCurrency.code;
                      return InkWell(
                        onTap: () {
                          setState(() => _selectedCurrency = curr);
                          Navigator.pop(sheetCtx);
                        },
                        borderRadius: BorderRadius.circular(14),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 12,
                          ),
                          decoration: BoxDecoration(
                            color: isSelected
                                ? AppTheme.softFill
                                : AppTheme.surfaceColor,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: isSelected
                                  ? AppTheme.primaryColor
                                  : AppTheme.borderColor,
                              width: isSelected ? 1.4 : 1,
                            ),
                          ),
                          child: Row(
                            children: [
                              Text(
                                curr.flag,
                                style: const TextStyle(fontSize: 22),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Text(
                                  curr.name,
                                  style: TextStyle(
                                    fontSize: 14.5,
                                    fontWeight: isSelected
                                        ? FontWeight.w700
                                        : FontWeight.w600,
                                    color: AppTheme.inkColor,
                                  ),
                                ),
                              ),
                              if (isSelected)
                                const Icon(
                                  Icons.check_circle_rounded,
                                  color: AppTheme.primaryColor,
                                  size: 20,
                                ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  InputDecoration _softInputDecoration({
    required String hint,
    required IconData icon,
    Widget? suffixIcon,
  }) {
    return InputDecoration(
      hintText: hint,
      filled: true,
      fillColor: AppTheme.backgroundColor,
      prefixIcon: Icon(icon, size: 20, color: AppTheme.mutedText),
      suffixIcon: suffixIcon,
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: AppTheme.borderColor),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: AppTheme.primaryColor, width: 1.6),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: AppTheme.errorColor, width: 1.4),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: AppTheme.errorColor, width: 1.6),
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.surfaceColor,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 12, 24, 28),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 460),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Top bar with curved-square back button & compact brand mark
                    Row(
                      children: [
                        const AppBackButton(fallbackRoute: '/login'),
                        const Spacer(),
                        Image.asset(
                          'assets/branding/hisabill_logo.png',
                          height: 28,
                          fit: BoxFit.contain,
                        ),
                        const Spacer(),
                        const SizedBox(width: 40),
                      ],
                    ),
                    const SizedBox(height: 22),

                    // Hero title
                    const Text(
                      'Create your shop',
                      style: TextStyle(
                        fontSize: 26,
                        fontWeight: FontWeight.w800,
                        color: AppTheme.inkColor,
                        letterSpacing: -0.5,
                      ),
                    ),
                    const SizedBox(height: 6),
                    const Text(
                      'Start billing in seconds — syncs across mobile & desktop.',
                      style: TextStyle(
                        fontSize: 14,
                        color: AppTheme.mutedText,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    const SizedBox(height: 26),

                    // Section 1: Shop Basics
                    _buildSectionLabel('SHOP DETAILS'),
                    const SizedBox(height: 10),
                    _buildFieldLabel('Shop Name *'),
                    TextFormField(
                      controller: _shopNameController,
                      textCapitalization: TextCapitalization.words,
                      textInputAction: TextInputAction.next,
                      validator: (val) => (val == null || val.trim().isEmpty)
                          ? 'Please enter your shop name'
                          : null,
                      decoration: _softInputDecoration(
                        hint: 'e.g. Al Noor Mart',
                        icon: Icons.storefront_outlined,
                      ),
                    ),
                    const SizedBox(height: 14),

                    _buildFieldLabel('Currency'),
                    InkWell(
                      onTap: _showCurrencyPicker,
                      borderRadius: BorderRadius.circular(14),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 13,
                        ),
                        decoration: BoxDecoration(
                          color: AppTheme.backgroundColor,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: AppTheme.borderColor),
                        ),
                        child: Row(
                          children: [
                            Text(
                              _selectedCurrency.flag,
                              style: const TextStyle(fontSize: 22),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    _selectedCurrency.name,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 14.5,
                                      fontWeight: FontWeight.w700,
                                      color: AppTheme.inkColor,
                                    ),
                                  ),
                                  Text(
                                    _selectedCurrency.defaultTaxEnabled
                                        ? 'Default tax: ${_selectedCurrency.defaultTaxRate.toStringAsFixed(0)}%'
                                        : 'Tax disabled by default',
                                    style: const TextStyle(
                                      fontSize: 12,
                                      color: AppTheme.mutedText,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const Icon(
                              Icons.keyboard_arrow_down_rounded,
                              color: AppTheme.mutedText,
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 22),

                    // Section 2: Owner Account
                    _buildSectionLabel('OWNER ACCOUNT'),
                    const SizedBox(height: 10),
                    _buildFieldLabel('Your Name'),
                    TextFormField(
                      controller: _ownerNameController,
                      textCapitalization: TextCapitalization.words,
                      textInputAction: TextInputAction.next,
                      decoration: _softInputDecoration(
                        hint: 'Shop owner name',
                        icon: Icons.person_outline_rounded,
                      ),
                    ),
                    const SizedBox(height: 14),

                    _buildFieldLabel('Email'),
                    TextFormField(
                      controller: _emailController,
                      keyboardType: TextInputType.emailAddress,
                      textInputAction: TextInputAction.next,
                      validator: (val) {
                        if (!SupabaseConfig.isConfigured) return null;
                        if (val == null || !val.contains('@')) {
                          return 'Enter a valid email';
                        }
                        return null;
                      },
                      decoration: _softInputDecoration(
                        hint: 'owner@example.com',
                        icon: Icons.mail_outline_rounded,
                      ),
                    ),
                    const SizedBox(height: 14),

                    _buildFieldLabel('Password'),
                    TextFormField(
                      controller: _passwordController,
                      obscureText: _obscurePassword,
                      textInputAction: TextInputAction.next,
                      validator: (val) {
                        if (!SupabaseConfig.isConfigured) return null;
                        if (val == null || val.length < 6) {
                          return 'Use at least 6 characters';
                        }
                        return null;
                      },
                      decoration: _softInputDecoration(
                        hint: 'Create a password',
                        icon: Icons.lock_outline_rounded,
                        suffixIcon: IconButton(
                          onPressed: () => setState(
                            () => _obscurePassword = !_obscurePassword,
                          ),
                          icon: Icon(
                            _obscurePassword
                                ? Icons.visibility_outlined
                                : Icons.visibility_off_outlined,
                            size: 20,
                            color: AppTheme.mutedText,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 18),

                    // Progressive disclosure pill for optional receipt details
                    InkWell(
                      onTap: () =>
                          setState(() => _showOptional = !_showOptional),
                      borderRadius: BorderRadius.circular(14),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 12,
                        ),
                        decoration: BoxDecoration(
                          color: AppTheme.softFill,
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              _showOptional
                                  ? Icons.remove_circle_outline_rounded
                                  : Icons.add_circle_outline_rounded,
                              color: AppTheme.primaryColor,
                              size: 19,
                            ),
                            const SizedBox(width: 8),
                            const Expanded(
                              child: Text(
                                'Phone, Address & Tax ID (Optional)',
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                  color: AppTheme.primaryColor,
                                ),
                              ),
                            ),
                            Icon(
                              _showOptional
                                  ? Icons.keyboard_arrow_up_rounded
                                  : Icons.keyboard_arrow_down_rounded,
                              color: AppTheme.primaryColor,
                              size: 20,
                            ),
                          ],
                        ),
                      ),
                    ),

                    if (_showOptional) ...[
                      const SizedBox(height: 14),
                      _buildFieldLabel('Phone Number'),
                      TextFormField(
                        controller: _phoneController,
                        keyboardType: TextInputType.phone,
                        textInputAction: TextInputAction.next,
                        decoration: _softInputDecoration(
                          hint: '+971 50 000 0000',
                          icon: Icons.phone_outlined,
                        ),
                      ),
                      const SizedBox(height: 14),
                      _buildFieldLabel('Shop Address'),
                      TextFormField(
                        controller: _addressController,
                        textCapitalization: TextCapitalization.sentences,
                        textInputAction: TextInputAction.next,
                        decoration: _softInputDecoration(
                          hint: 'Street, City',
                          icon: Icons.location_on_outlined,
                        ),
                      ),
                      const SizedBox(height: 14),
                      _buildFieldLabel('Tax / TRN / GST Number'),
                      TextFormField(
                        controller: _trnController,
                        textInputAction: TextInputAction.done,
                        decoration: _softInputDecoration(
                          hint: 'Optional tax registration number',
                          icon: Icons.receipt_outlined,
                        ),
                      ),
                    ],

                    if (_errorText != null) ...[
                      const SizedBox(height: 16),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 11,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFEF2F2),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: const Color(0xFFFECACA)),
                        ),
                        child: Text(
                          _errorText!,
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: AppTheme.errorColor,
                          ),
                        ),
                      ),
                    ],
                    const SizedBox(height: 26),
                    ElevatedButton(
                      onPressed: _isSubmitting ? null : _onCreateShopPressed,
                      style: ElevatedButton.styleFrom(
                        minimumSize: const Size.fromHeight(54),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                        ),
                      ),
                      child: _isSubmitting
                          ? const SizedBox(
                              width: 22,
                              height: 22,
                              child: CircularProgressIndicator(
                                color: Colors.white,
                                strokeWidth: 2.4,
                              ),
                            )
                          : const Text(
                              'Create Shop',
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                    ),
                    const SizedBox(height: 14),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Text(
                          'Already have a shop?',
                          style: TextStyle(
                            fontSize: 13.5,
                            color: AppTheme.mutedText,
                          ),
                        ),
                        TextButton(
                          onPressed: () {
                            if (context.canPop()) {
                              context.pop();
                            } else {
                              context.go('/login');
                            }
                          },
                          child: const Text(
                            'Login',
                            style: TextStyle(fontWeight: FontWeight.w700),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSectionLabel(String text) {
    return Text(
      text,
      style: const TextStyle(
        fontSize: 11.5,
        fontWeight: FontWeight.w800,
        letterSpacing: 1.1,
        color: AppTheme.secondaryColor,
      ),
    );
  }

  Widget _buildFieldLabel(String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Text(
        text,
        style: const TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w700,
          color: AppTheme.inkColor,
        ),
      ),
    );
  }
}
