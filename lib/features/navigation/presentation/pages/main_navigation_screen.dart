import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import '../../../../core/cloud/cloud_auth_service.dart';
import '../../../../core/cloud/cloud_sync_service.dart';
import '../../../../core/cloud/supabase_config.dart';
import '../../../../core/services/app_settings_service.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../billing/presentation/bloc/billing_bloc.dart';
import '../../../billing/presentation/pages/home_page.dart';
import '../../../customer/presentation/pages/customers_page.dart';
import '../../../home/presentation/pages/shop_home_page.dart';
import '../../../product/presentation/pages/product_list_page.dart';
import '../../../purchase/presentation/pages/purchase_history_page.dart';
import '../../../sales/presentation/pages/sales_history_page.dart';
import '../../../sales/presentation/pages/sales_report_page.dart';
import '../../../settings/presentation/pages/settings_page.dart';
import '../../../shop/presentation/bloc/shop_bloc.dart';
import '../../../supplier/presentation/pages/suppliers_page.dart';

class MainNavigationScreen extends StatefulWidget {
  const MainNavigationScreen({super.key});

  @override
  State<MainNavigationScreen> createState() => _MainNavigationScreenState();
}

class _MainNavigationScreenState extends State<MainNavigationScreen> {
  int _currentIndex = AppSettingsService.tabHome;

  static const int _tabCustomers = 5;
  static const int _tabSalesReports = 6;
  static const int _tabSuppliers = 7;
  static const int _tabPurchases = 8;

  // ooOoo order: Home (0), Inventory (1), SCAN (2), Transactions (3), More (4)
  // Desktop sidebar also adds shortcuts for Customers (5), Sales Reports (6), Suppliers (7), and Purchases (8).
  final List<Widget> _pages = const [
    ShopHomePage(),        // 0: Home
    ProductListPage(),     // 1: Inventory
    HomePage(),            // 2: SCAN
    SalesHistoryPage(),    // 3: Transactions
    SettingsPage(),        // 4: More
    CustomersPage(),       // 5: Customers (Desktop sidebar)
    SalesReportPage(),     // 6: Sales Reports (Desktop sidebar)
    SuppliersPage(),       // 7: Suppliers (Desktop sidebar)
    PurchaseHistoryPage(), // 8: Purchases (Desktop sidebar)
  ];

  @override
  void initState() {
    super.initState();
    _currentIndex = AppSettingsService.instance.navIndexNotifier.value;
    AppSettingsService.instance.navIndexNotifier
        .addListener(_onNavNotifierChanged);
  }

  @override
  void dispose() {
    AppSettingsService.instance.navIndexNotifier
        .removeListener(_onNavNotifierChanged);
    super.dispose();
  }

  void _onNavNotifierChanged() {
    final target = AppSettingsService.instance.navIndexNotifier.value;
    if (target != _currentIndex && target >= 0 && target < _pages.length) {
      setState(() {
        _currentIndex = target;
      });
    }
  }

  void _onTabSelected(int index) {
    setState(() {
      _currentIndex = index;
    });
    AppSettingsService.instance.navIndexNotifier.value = index;
  }

  @override
  Widget build(BuildContext context) {
    final screenWidth = MediaQuery.sizeOf(context).width;
    if (screenWidth >= 600) {
      final isCompactRail = screenWidth < 1100;
      return Scaffold(
        backgroundColor: AppTheme.backgroundColor,
        body: Row(
          children: [
            isCompactRail ? _buildTabletRail() : _buildDesktopSidebar(),
            Expanded(
              child: IndexedStack(
                index: _currentIndex,
                children: _pages,
              ),
            ),
          ],
        ),
      );
    }

    return Scaffold(
      backgroundColor: AppTheme.backgroundColor,
      body: IndexedStack(
        index: _currentIndex,
        children: _pages,
      ),
      bottomNavigationBar: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 4, 14, 10),
          child: BlocBuilder<BillingBloc, BillingState>(
            builder: (context, billingState) {
              final cartCount = billingState.cartItems
                  .fold<int>(0, (sum, i) => sum + i.quantity);

              return Stack(
                alignment: Alignment.bottomCenter,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(top: 14),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 6, vertical: 8),
                      decoration: BoxDecoration(
                        color: AppTheme.primaryColor,
                        borderRadius: BorderRadius.circular(24),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.16),
                            blurRadius: 20,
                            offset: const Offset(0, 8),
                          ),
                        ],
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceAround,
                        children: [
                          _buildNavItem(
                            index: AppSettingsService.tabHome,
                            icon: Icons.grid_view_outlined,
                            selectedIcon: Icons.grid_view_rounded,
                            label: 'Home',
                          ),
                          _buildNavItem(
                            index: AppSettingsService.tabInventory,
                            icon: Icons.inventory_2_outlined,
                            selectedIcon: Icons.inventory_2_rounded,
                            label: 'Inventory',
                          ),
                          // Spacer slot for center elevated SCAN button
                          const Expanded(child: SizedBox(height: 36)),
                          _buildNavItem(
                            index: AppSettingsService.tabTransactions,
                            icon: Icons.receipt_long_outlined,
                            selectedIcon: Icons.receipt_long_rounded,
                            label: 'Transactions',
                          ),
                          _buildNavItem(
                            index: AppSettingsService.tabMore,
                            icon: Icons.settings_outlined,
                            selectedIcon: Icons.settings_rounded,
                            label: 'More',
                          ),
                        ],
                      ),
                    ),
                  ),

                  // Center prominent SCAN button (ooOoo)
                  Positioned(
                    top: 0,
                    bottom: 6,
                    child: _buildCenterScanButton(cartCount),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _buildNavItem({
    required int index,
    required IconData icon,
    required IconData selectedIcon,
    required String label,
  }) {
    final isSelected = _currentIndex == index ||
        (index == AppSettingsService.tabMore && _currentIndex >= 5);
    final color = isSelected ? Colors.white : const Color(0xFFA5B4D4);

    return Expanded(
      child: InkWell(
        onTap: () => _onTabSelected(index),
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                isSelected ? selectedIcon : icon,
                color: color,
                size: 22,
              ),
              const SizedBox(height: 3),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                  color: color,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildCenterScanButton(int cartCount) {
    final isSelected = _currentIndex == AppSettingsService.tabScan;

    return GestureDetector(
      onTap: () => _onTabSelected(AppSettingsService.tabScan),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Stack(
            clipBehavior: Clip.none,
            children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                width: 54,
                height: 54,
                decoration: BoxDecoration(
                  color: isSelected ? Colors.white : AppTheme.secondaryColor,
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: isSelected
                        ? AppTheme.primaryColor
                        : Colors.white.withValues(alpha: 0.18),
                    width: 3,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.28),
                      blurRadius: 12,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: Icon(
                  Icons.qr_code_scanner_rounded,
                  color: isSelected ? AppTheme.primaryColor : Colors.white,
                  size: 26,
                ),
              ),
              if (cartCount > 0)
                Positioned(
                  right: -2,
                  top: -2,
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 5.5, vertical: 1.5),
                    decoration: BoxDecoration(
                      color: AppTheme.errorColor,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: AppTheme.primaryColor, width: 1.5),
                    ),
                    child: Text(
                      '$cartCount',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 9.5,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 2),
          Text(
            'SCAN',
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.6,
              color: isSelected ? Colors.white : const Color(0xFFD4D4D8),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTabletRail() {
    return Container(
      width: 84,
      color: AppTheme.primaryColor,
      child: SafeArea(
        right: false,
        child: Column(
          children: [
            const SizedBox(height: 12),
            // Compact brand emblem
            Container(
              width: 48,
              height: 48,
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Image.asset(
                'assets/branding/app_icon_1024.png',
                fit: BoxFit.contain,
              ),
            ),
            const SizedBox(height: 16),
            Expanded(
              child: BlocBuilder<BillingBloc, BillingState>(
                builder: (context, billingState) {
                  final cartCount = billingState.cartItems
                      .fold<int>(0, (sum, i) => sum + i.quantity);
                  return ListView(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    children: [
                      _buildRailItem(
                        index: AppSettingsService.tabHome,
                        icon: Icons.grid_view_outlined,
                        selectedIcon: Icons.grid_view_rounded,
                        label: 'Home',
                      ),
                      _buildRailItem(
                        index: AppSettingsService.tabBilling,
                        icon: Icons.point_of_sale_outlined,
                        selectedIcon: Icons.point_of_sale_rounded,
                        label: 'Billing',
                        badgeCount: cartCount,
                      ),
                      _buildRailItem(
                        index: AppSettingsService.tabInventory,
                        icon: Icons.inventory_2_outlined,
                        selectedIcon: Icons.inventory_2_rounded,
                        label: 'Stock',
                      ),
                      _buildRailItem(
                        index: AppSettingsService.tabTransactions,
                        icon: Icons.receipt_long_outlined,
                        selectedIcon: Icons.receipt_long_rounded,
                        label: 'Sales',
                      ),
                      _buildRailItem(
                        index: AppSettingsService.tabMore,
                        icon: Icons.settings_outlined,
                        selectedIcon: Icons.settings_rounded,
                        label: 'More',
                      ),
                    ],
                  );
                },
              ),
            ),
            // Compact Sync Dot + Logout
            ValueListenableBuilder<CloudSyncStatus>(
              valueListenable: CloudSyncService.instance.statusNotifier,
              builder: (context, syncStatus, _) {
                final dotColor = !CloudAuthService.instance.isSignedIn
                    ? const Color(0xFF94A3B8)
                    : syncStatus == CloudSyncStatus.syncing
                        ? Colors.amberAccent
                        : syncStatus == CloudSyncStatus.offline
                            ? AppTheme.secondaryColor
                            : AppTheme.pulseGreen;
                return Tooltip(
                  message: 'Sync (${SupabaseConfig.environmentLabel})',
                  child: Container(
                    width: 10,
                    height: 10,
                    margin: const EdgeInsets.only(bottom: 10),
                    decoration: BoxDecoration(
                      color: dotColor,
                      shape: BoxShape.circle,
                    ),
                  ),
                );
              },
            ),
            IconButton(
              onPressed: () async {
                CloudSyncService.instance.stopRealtime();
                await CloudAuthService.instance.signOut();
                if (!mounted) return;
                context.go('/login');
              },
              tooltip: 'Log Out',
              icon: const Icon(
                Icons.logout_rounded,
                size: 20,
                color: Color(0xFFA5B4D4),
              ),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }

  Widget _buildRailItem({
    required int index,
    required IconData icon,
    required IconData selectedIcon,
    required String label,
    int badgeCount = 0,
  }) {
    final isSelected = _currentIndex == index ||
        (index == AppSettingsService.tabMore && _currentIndex >= 5);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: isSelected
            ? Colors.white.withValues(alpha: 0.14)
            : Colors.transparent,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          onTap: () => _onTabSelected(index),
          borderRadius: BorderRadius.circular(14),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Icon(
                      isSelected ? selectedIcon : icon,
                      size: 22,
                      color:
                          isSelected ? Colors.white : const Color(0xFFA5B4D4),
                    ),
                    if (badgeCount > 0)
                      Positioned(
                        right: -8,
                        top: -4,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 5,
                            vertical: 1,
                          ),
                          decoration: BoxDecoration(
                            color: AppTheme.secondaryColor,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            '$badgeCount',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 9.5,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight:
                        isSelected ? FontWeight.w700 : FontWeight.w500,
                    color: isSelected
                        ? Colors.white
                        : const Color(0xFFD0D9EC),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildDesktopSidebar() {
    return Container(
      width: 224,
      color: AppTheme.primaryColor,
      child: Column(
        children: [
          // Brand + Active Shop Header
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 18, 16, 14),
            child: Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Image.asset(
                          'assets/branding/hisabill_logo.png',
                          height: 24,
                          alignment: Alignment.centerLeft,
                          fit: BoxFit.contain,
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: AppTheme.softFill,
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          SupabaseConfig.environmentLabel,
                          style: const TextStyle(
                            fontSize: 9.5,
                            fontWeight: FontWeight.w800,
                            color: AppTheme.primaryColor,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  BlocBuilder<ShopBloc, ShopState>(
                    builder: (context, shopState) {
                      final name = shopState is ShopLoaded &&
                              shopState.shop.name.trim().isNotEmpty
                          ? shopState.shop.name
                          : 'My Store';
                      return Text(
                        name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: AppTheme.inkColor,
                        ),
                      );
                    },
                  ),
                ],
              ),
            ),
          ),

          // 5 Primary Destinations
          Expanded(
            child: BlocBuilder<BillingBloc, BillingState>(
              builder: (context, billingState) {
                final cartCount = billingState.cartItems
                    .fold<int>(0, (sum, i) => sum + i.quantity);
                return ListView(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  children: [
                    _buildSidebarItem(
                      index: AppSettingsService.tabHome,
                      icon: Icons.grid_view_outlined,
                      selectedIcon: Icons.grid_view_rounded,
                      label: 'Home',
                    ),
                    _buildSidebarItem(
                      index: AppSettingsService.tabBilling,
                      icon: Icons.point_of_sale_outlined,
                      selectedIcon: Icons.point_of_sale_rounded,
                      label: 'Billing',
                      badgeCount: cartCount,
                    ),
                    _buildSidebarItem(
                      index: AppSettingsService.tabInventory,
                      icon: Icons.inventory_2_outlined,
                      selectedIcon: Icons.inventory_2_rounded,
                      label: 'Inventory',
                    ),
                    _buildSidebarItem(
                      index: AppSettingsService.tabTransactions,
                      icon: Icons.receipt_long_outlined,
                      selectedIcon: Icons.receipt_long_rounded,
                      label: 'Transactions',
                    ),
                    _buildSidebarItem(
                      index: AppSettingsService.tabMore,
                      icon: Icons.settings_outlined,
                      selectedIcon: Icons.settings_rounded,
                      label: 'More',
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(12, 12, 12, 6),
                      child: Divider(
                        height: 1,
                        color: Colors.white.withValues(alpha: 0.14),
                      ),
                    ),
                    const Padding(
                      padding: EdgeInsets.fromLTRB(14, 4, 12, 6),
                      child: Text(
                        'MORE',
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 1.1,
                          color: Color(0xFF94A3B8),
                        ),
                      ),
                    ),
                    _buildSidebarItem(
                      index: _tabCustomers,
                      icon: Icons.people_outline_rounded,
                      selectedIcon: Icons.people_rounded,
                      label: 'Customers',
                    ),
                    _buildSidebarItem(
                      index: _tabSuppliers,
                      icon: Icons.local_shipping_outlined,
                      selectedIcon: Icons.local_shipping_outlined,
                      label: 'Suppliers',
                    ),
                    _buildSidebarItem(
                      index: _tabPurchases,
                      icon: Icons.inventory_2_outlined,
                      selectedIcon: Icons.inventory_2_rounded,
                      label: 'Purchases',
                    ),
                    _buildSidebarItem(
                      index: _tabSalesReports,
                      icon: Icons.bar_chart_outlined,
                      selectedIcon: Icons.bar_chart_rounded,
                      label: 'Sales Reports',
                    ),
                  ],
                );
              },
            ),
          ),

          // Live Sync / Offline Status & Sign Out
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 16),
            child: Column(
              children: [
                ValueListenableBuilder<CloudSyncStatus>(
                  valueListenable: CloudSyncService.instance.statusNotifier,
                  builder: (context, syncStatus, _) {
                    return ValueListenableBuilder<int>(
                      valueListenable:
                          CloudSyncService.instance.pendingCountNotifier,
                      builder: (context, pending, _) {
                        final Color dotColor;
                        final String label;
                        if (!CloudAuthService.instance.isSignedIn) {
                          dotColor = const Color(0xFF94A3B8);
                          label = 'Local Offline Mode';
                        } else if (syncStatus == CloudSyncStatus.syncing) {
                          dotColor = Colors.amberAccent;
                          label = 'Syncing...';
                        } else if (syncStatus == CloudSyncStatus.offline ||
                            pending > 0) {
                          dotColor = AppTheme.secondaryColor;
                          label = pending > 0
                              ? 'Offline • $pending pending'
                              : 'Offline Mode';
                        } else {
                          dotColor = AppTheme.pulseGreen;
                          label = 'Cloud Synced';
                        }
                        return Container(
                          width: double.infinity,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 9,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.08),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Row(
                            children: [
                              Container(
                                width: 8,
                                height: 8,
                                decoration: BoxDecoration(
                                  color: dotColor,
                                  shape: BoxShape.circle,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  label,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        );
                      },
                    );
                  },
                ),
                const SizedBox(height: 8),
                InkWell(
                  onTap: () async {
                    CloudSyncService.instance.stopRealtime();
                    await CloudAuthService.instance.signOut();
                    if (!mounted) return;
                    context.go('/login');
                  },
                  borderRadius: BorderRadius.circular(10),
                  child: Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 9,
                    ),
                    child: const Row(
                      children: [
                        Icon(
                          Icons.logout_rounded,
                          size: 16,
                          color: Color(0xFFA5B4D4),
                        ),
                        SizedBox(width: 8),
                        Text(
                          'Log Out',
                          style: TextStyle(
                            color: Color(0xFFA5B4D4),
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSidebarItem({
    required int index,
    required IconData icon,
    required IconData selectedIcon,
    required String label,
    int badgeCount = 0,
  }) {
    final isSelected = _currentIndex == index;
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Material(
        color: isSelected
            ? Colors.white.withValues(alpha: 0.14)
            : Colors.transparent,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          onTap: () => _onTabSelected(index),
          borderRadius: BorderRadius.circular(12),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
            child: Row(
              children: [
                Container(
                  width: 3,
                  height: 18,
                  decoration: BoxDecoration(
                    color: isSelected
                        ? AppTheme.secondaryColor
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                const SizedBox(width: 10),
                Icon(
                  isSelected ? selectedIcon : icon,
                  size: 20,
                  color: isSelected ? Colors.white : const Color(0xFFA5B4D4),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    label,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight:
                          isSelected ? FontWeight.w700 : FontWeight.w500,
                      color:
                          isSelected ? Colors.white : const Color(0xFFD0D9EC),
                    ),
                  ),
                ),
                if (badgeCount > 0)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 7,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: AppTheme.secondaryColor,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      '$badgeCount',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
