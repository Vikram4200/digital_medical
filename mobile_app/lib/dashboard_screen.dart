import 'package:flutter/material.dart';
import 'dart:convert';
import 'services/api_service.dart';
import 'add_medicine_screen.dart';
import 'billing_screen.dart';
import 'near_expiry_screen.dart';
import 'expired_screen.dart';
import 'todays_bills_screen.dart';
import 'low_stock_screen.dart';
import 'accounts_report_screen.dart';
import 'returns_screen.dart';

class DashboardScreen extends StatefulWidget {
  final int ownerId;

  const DashboardScreen({super.key, required this.ownerId});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen>
    with SingleTickerProviderStateMixin {
  // Stats variables
  int totalMedicines = 0;
  int lowStock = 0;
  double todaySales = 0;
  int todayBills = 0;
  int nearExpiry = 0;
  String shopName = 'Medical Store';
  bool isLoading = true;
  bool isRefreshing = false;

  late AnimationController _shimmerController;

  @override
  void initState() {
    super.initState();
    _shimmerController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1100),
    )..repeat(reverse: true);
    fetchDashboardStats();
  }

  @override
  void dispose() {
    _shimmerController.dispose();
    super.dispose();
  }

  String _formatINR(double amount) {
    final isNegative = amount < 0;
    final fixed = amount.abs().toStringAsFixed(2);
    final parts = fixed.split('.');
    final intPart = parts[0];
    final decPart = parts[1];

    String formattedInt;
    if (intPart.length <= 3) {
      formattedInt = intPart;
    } else {
      final last3 = intPart.substring(intPart.length - 3);
      final remaining = intPart.substring(0, intPart.length - 3);
      final buffer = StringBuffer();
      for (int i = 0; i < remaining.length; i++) {
        if (i > 0 && (remaining.length - i) % 2 == 0) {
          buffer.write(',');
        }
        buffer.write(remaining[i]);
      }
      formattedInt = '${buffer.toString()},$last3';
    }
    return '${isNegative ? '-' : ''}₹$formattedInt.$decPart';
  }

  void _showSnack(String message, {Color bgColor = const Color(0xFF059669)}) {
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Row(
          children: [
            const Icon(Icons.check_circle_rounded, color: Colors.white, size: 20),
            const SizedBox(width: 10),
            Expanded(
              child: Text(message, style: const TextStyle(fontWeight: FontWeight.w600)),
            ),
          ],
        ),
        behavior: SnackBarBehavior.floating,
        backgroundColor: bgColor,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        margin: const EdgeInsets.all(16),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  // Backend se Live Data aur Shop Name mangwane ka function
  Future<void> fetchDashboardStats({bool fromRefresh = false}) async {
    if (fromRefresh) {
      setState(() => isRefreshing = true);
    }

    try {
      final response = await ApiService.get('/dashboard-stats/${widget.ownerId}');

      if (response.statusCode == 200) {
        final data = json.decode(response.body)['data'];
        if (mounted && data != null) {
          setState(() {
            totalMedicines = (data['total_medicines'] as num?)?.toInt() ?? 0;
            lowStock = (data['low_stock'] as num?)?.toInt() ?? 0;
            todaySales = (data['today_sales'] as num?)?.toDouble() ?? 0.0;
            todayBills = (data['today_bills'] as num?)?.toInt() ?? 0;
            nearExpiry = (data['near_expiry'] as num?)?.toInt() ?? 0;

            if (data['shop_name'] != null && data['shop_name'].toString().isNotEmpty) {
              shopName = data['shop_name'].toString();
            }

            isLoading = false;
            isRefreshing = false;
          });
        }
      } else {
        if (mounted) {
          setState(() {
            isLoading = false;
            isRefreshing = false;
          });
        }
      }
    } catch (e) {
      debugPrint("Error fetching stats: $e");
      if (mounted) {
        setState(() {
          isLoading = false;
          isRefreshing = false;
        });
      }
    }
  }

  // Hero Today's Sales Banner
  Widget _buildHeroSalesCard() {
    return _StaggeredEntrance(
      delayMs: 0,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(22),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(24),
          gradient: const LinearGradient(
            colors: [Color(0xFF0F766E), Color(0xFF0D9488), Color(0xFF14B8A6)],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          boxShadow: [
            BoxShadow(
              color: const Color(0xFF0D9488).withValues(alpha: 0.35),
              blurRadius: 20,
              offset: const Offset(0, 10),
            ),
          ],
        ),
        child: Stack(
          children: [
            Positioned(
              right: -28,
              top: -28,
              child: Container(
                width: 120,
                height: 120,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Colors.white.withValues(alpha: 0.08),
                ),
              ),
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.18),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.trending_up_rounded, color: Colors.white, size: 15),
                          SizedBox(width: 6),
                          Text(
                            "TODAY'S SALES",
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.8,
                            ),
                          ),
                        ],
                      ),
                    ),
                    // Tappable Today's Bills Pill
                    _AnimatedPressCard(
                      onTap: () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (context) => TodaysBillsScreen(ownerId: widget.ownerId),
                          ),
                        );
                      },
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.receipt_long_rounded,
                              color: Color(0xFF0F766E),
                              size: 15,
                            ),
                            const SizedBox(width: 5),
                            Text(
                              '$todayBills Bills',
                              style: const TextStyle(
                                color: Color(0xFF0F766E),
                                fontSize: 12.5,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            const SizedBox(width: 2),
                            const Icon(
                              Icons.arrow_forward_ios_rounded,
                              color: Color(0xFF0F766E),
                              size: 11,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 18),
                TweenAnimationBuilder<double>(
                  tween: Tween<double>(begin: 0, end: todaySales),
                  duration: const Duration(milliseconds: 900),
                  curve: Curves.easeOutCubic,
                  builder: (context, value, _) {
                    return Text(
                      _formatINR(value),
                      style: const TextStyle(
                        fontSize: 33,
                        fontWeight: FontWeight.w900,
                        color: Colors.white,
                        letterSpacing: -0.5,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    );
                  },
                ),
                const SizedBox(height: 6),
                Text(
                  'Tap "$todayBills Bills" to view today\'s invoices',
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.82),
                    fontSize: 12.5,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  // Quick Action Tile
  Widget _buildQuickActionTile({
    required IconData icon,
    required String label,
    required Color color,
    required int delayMs,
    required VoidCallback onTap,
  }) {
    return _StaggeredEntrance(
      delayMs: delayMs,
      child: _AnimatedPressCard(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 8),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: Colors.grey.shade100),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.035),
                blurRadius: 12,
                offset: const Offset(0, 5),
              ),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [color.withValues(alpha: 0.18), color.withValues(alpha: 0.08)],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(15),
                ),
                child: Icon(icon, color: color, size: 25),
              ),
              const SizedBox(height: 10),
              Text(
                label,
                textAlign: TextAlign.center,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 12.5,
                  color: Color(0xFF1E293B),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // Inventory Health Grid Card
  Widget _buildInventoryMetricCard({
    required String title,
    required String value,
    required IconData icon,
    required Color color,
    required int delayMs,
    String? badgeText,
    bool showAlertDot = false,
    VoidCallback? onTap,
  }) {
    return _StaggeredEntrance(
      delayMs: delayMs,
      child: _AnimatedPressCard(
        onTap: onTap ?? () {},
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: showAlertDot ? color.withValues(alpha: 0.35) : Colors.grey.shade100,
              width: showAlertDot ? 1.4 : 1,
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.035),
                blurRadius: 12,
                offset: const Offset(0, 5),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: color.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(13),
                    ),
                    child: Icon(icon, color: color, size: 22),
                  ),
                  if (badgeText != null)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: color.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        badgeText,
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w800,
                          color: color,
                        ),
                      ),
                    )
                  else if (onTap != null)
                    Icon(
                      Icons.arrow_forward_ios_rounded,
                      size: 13,
                      color: Colors.grey.shade400,
                    ),
                ],
              ),
              const SizedBox(height: 14),
              Text(
                value,
                style: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w900,
                  color: color,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                title,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: Colors.grey.shade600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // Shimmer Skeleton Loader
  Widget _buildSkeletonLoader() {
    return AnimatedBuilder(
      animation: _shimmerController,
      builder: (context, _) {
        final shimmerColor = Color.lerp(
          Colors.grey.shade200,
          Colors.grey.shade300,
          _shimmerController.value,
        )!;
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Container(
              height: 155,
              decoration: BoxDecoration(
                color: shimmerColor,
                borderRadius: BorderRadius.circular(24),
              ),
            ),
            const SizedBox(height: 22),
            Row(
              children: List.generate(
                4,
                (i) => Expanded(
                  child: Container(
                    height: 96,
                    margin: EdgeInsets.only(right: i < 3 ? 10 : 0),
                    decoration: BoxDecoration(
                      color: shimmerColor,
                      borderRadius: BorderRadius.circular(18),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 24),
            Row(
              children: [
                Expanded(
                  child: Container(
                    height: 128,
                    decoration: BoxDecoration(
                      color: shimmerColor,
                      borderRadius: BorderRadius.circular(20),
                    ),
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Container(
                    height: 128,
                    decoration: BoxDecoration(
                      color: shimmerColor,
                      borderRadius: BorderRadius.circular(20),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: Container(
                    height: 128,
                    decoration: BoxDecoration(
                      color: shimmerColor,
                      borderRadius: BorderRadius.circular(20),
                    ),
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Container(
                    height: 128,
                    decoration: BoxDecoration(
                      color: shimmerColor,
                      borderRadius: BorderRadius.circular(20),
                    ),
                  ),
                ),
              ],
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF1F5F9),
      appBar: AppBar(
        elevation: 0,
        backgroundColor: const Color(0xFF0F766E),
        foregroundColor: Colors.white,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              shopName.toUpperCase(),
              style: const TextStyle(
                fontWeight: FontWeight.w900,
                fontSize: 17.5,
                letterSpacing: 0.4,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            const Text(
              'Pharmacy Seller Dashboard',
              style: TextStyle(fontSize: 11.5, color: Colors.white70),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Refresh Dashboard',
            onPressed: isRefreshing
                ? null
                : () => fetchDashboardStats(fromRefresh: true),
            icon: isRefreshing
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(
                      color: Colors.white,
                      strokeWidth: 2.2,
                    ),
                  )
                : const Icon(Icons.refresh_rounded),
          ),
          const SizedBox(width: 6),
        ],
      ),
      body: isLoading
          ? _buildSkeletonLoader()
          : RefreshIndicator(
              color: const Color(0xFF0F766E),
              onRefresh: () => fetchDashboardStats(fromRefresh: true),
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(
                  parent: BouncingScrollPhysics(),
                ),
                padding: const EdgeInsets.fromLTRB(16, 18, 16, 28),
                children: [
                  // 1. Hero Sales Card
                  _buildHeroSalesCard(),

                  const SizedBox(height: 22),
                  const Padding(
                    padding: EdgeInsets.only(left: 4, bottom: 12),
                    child: Text(
                      'QUICK ACTIONS',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 1.1,
                        color: Color(0xFF64748B),
                      ),
                    ),
                  ),

                  // 2. 4-Column Quick Actions Row
                  Row(
                    children: [
                      Expanded(
                        child: _buildQuickActionTile(
                          icon: Icons.add_shopping_cart_rounded,
                          label: 'New Sale',
                          color: const Color(0xFF0D9488),
                          delayMs: 60,
                          onTap: () {
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (context) => BillingScreen(ownerId: widget.ownerId),
                              ),
                            ).then((value) {
                              if (value == true) {
                                fetchDashboardStats(fromRefresh: true);
                              }
                            });
                          },
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _buildQuickActionTile(
                          icon: Icons.medication_rounded,
                          label: 'Add Meds',
                          color: const Color(0xFF2563EB),
                          delayMs: 110,
                          onTap: () {
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (context) => AddMedicineScreen(ownerId: widget.ownerId),
                              ),
                            ).then((_) => fetchDashboardStats(fromRefresh: true));
                          },
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _buildQuickActionTile(
                          icon: Icons.bar_chart_rounded,
                          label: 'Accounts',
                          color: const Color(0xFF7C3AED),
                          delayMs: 160,
                          onTap: () {
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (context) =>
                                    AccountsReportScreen(ownerId: widget.ownerId),
                              ),
                            );
                          },
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _buildQuickActionTile(
                          icon: Icons.assignment_return_rounded,
                          label: 'Returns',
                          color: const Color(0xFFDC2626),
                          delayMs: 210,
                          onTap: () {
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (context) => ReturnsScreen(ownerId: widget.ownerId),
                              ),
                            ).then((_) => fetchDashboardStats(fromRefresh: true));
                          },
                        ),
                      ),
                    ],
                  ),

                  const SizedBox(height: 24),
                  const Padding(
                    padding: EdgeInsets.only(left: 4, bottom: 12),
                    child: Text(
                      'INVENTORY HEALTH & ALERTS',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 1.1,
                        color: Color(0xFF64748B),
                      ),
                    ),
                  ),

                  // 3. Inventory 2x2 Grid
                  Row(
                    children: [
                      Expanded(
                        child: _buildInventoryMetricCard(
                          title: 'Total Medicines',
                          value: '$totalMedicines',
                          icon: Icons.inventory_2_rounded,
                          color: const Color(0xFF1E293B),
                          delayMs: 260,
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: _buildInventoryMetricCard(
                          title: 'Low Stock',
                          value: '$lowStock',
                          icon: Icons.warning_amber_rounded,
                          color: lowStock > 0
                              ? const Color(0xFFEA580C)
                              : const Color(0xFF059669),
                          badgeText: lowStock > 0 ? 'Alert' : 'Good',
                          showAlertDot: lowStock > 0,
                          delayMs: 310,
                          onTap: () {
                            if (lowStock > 0) {
                              Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (context) => LowStockScreen(ownerId: widget.ownerId),
                                ),
                              );
                            } else {
                              _showSnack('All stock levels are good! 👍');
                            }
                          },
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        child: _buildInventoryMetricCard(
                          title: 'Near Expiry',
                          value: '$nearExpiry',
                          icon: Icons.schedule_rounded,
                          color: nearExpiry > 0
                              ? const Color(0xFFDC2626)
                              : const Color(0xFF059669),
                          badgeText: nearExpiry > 0 ? 'Urgent' : 'Safe',
                          showAlertDot: nearExpiry > 0,
                          delayMs: 360,
                          onTap: () {
                            if (nearExpiry > 0) {
                              Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (context) => NearExpiryScreen(ownerId: widget.ownerId),
                                ),
                              );
                            } else {
                              _showSnack('No medicines expiring soon! 🥳');
                            }
                          },
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: _buildInventoryMetricCard(
                          title: 'Expired Meds',
                          value: 'View',
                          icon: Icons.delete_sweep_rounded,
                          color: const Color(0xFF92400E),
                          badgeText: 'Check',
                          delayMs: 410,
                          onTap: () {
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (context) => ExpiredScreen(ownerId: widget.ownerId),
                              ),
                            );
                          },
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
    );
  }
}

// Smooth Slide + Fade Entrance Animation
class _StaggeredEntrance extends StatelessWidget {
  final Widget child;
  final int delayMs;

  const _StaggeredEntrance({required this.child, required this.delayMs});

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0.0, end: 1.0),
      duration: Duration(milliseconds: 420 + delayMs),
      curve: Curves.easeOutCubic,
      builder: (context, value, child) {
        return Opacity(
          opacity: value,
          child: Transform.translate(
            offset: Offset(0, 20 * (1 - value)),
            child: child,
          ),
        );
      },
      child: child,
    );
  }
}

// Press-Scale Bounce Micro-Interaction
class _AnimatedPressCard extends StatefulWidget {
  final Widget child;
  final VoidCallback onTap;

  const _AnimatedPressCard({required this.child, required this.onTap});

  @override
  State<_AnimatedPressCard> createState() => _AnimatedPressCardState();
}

class _AnimatedPressCardState extends State<_AnimatedPressCard> {
  bool _isPressed = false;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTapDown: (_) => setState(() => _isPressed = true),
      onTapUp: (_) {
        setState(() => _isPressed = false);
        widget.onTap();
      },
      onTapCancel: () => setState(() => _isPressed = false),
      child: AnimatedScale(
        scale: _isPressed ? 0.96 : 1.0,
        duration: const Duration(milliseconds: 110),
        curve: Curves.easeOut,
        child: widget.child,
      ),
    );
  }
}
