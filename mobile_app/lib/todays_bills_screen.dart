import 'package:flutter/material.dart';
import 'dart:convert';
import 'services/api_service.dart';

class TodaysBillsScreen extends StatefulWidget {
  final int ownerId;

  const TodaysBillsScreen({super.key, required this.ownerId});

  @override
  State<TodaysBillsScreen> createState() => _TodaysBillsScreenState();
}

class _TodaysBillsScreenState extends State<TodaysBillsScreen>
    with SingleTickerProviderStateMixin {
  List<dynamic> billsList = [];
  List<dynamic> filteredBills = [];
  bool isLoading = true;
  bool isRefreshing = false;

  final TextEditingController searchController = TextEditingController();
  late AnimationController _shimmerController;

  @override
  void initState() {
    super.initState();
    _shimmerController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1100),
    )..repeat(reverse: true);
    fetchTodaysBills();
  }

  @override
  void dispose() {
    searchController.dispose();
    _shimmerController.dispose();
    super.dispose();
  }

  double _toDouble(dynamic val) {
    if (val == null) return 0.0;
    return double.tryParse(val.toString()) ?? 0.0;
  }

  double get _totalRevenueToday {
    double total = 0.0;
    for (var bill in billsList) {
      total += _toDouble(bill['total_amount']);
    }
    return total;
  }

  void _showSnack(String message, {bool isError = false}) {
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Row(
          children: [
            Icon(
              isError ? Icons.error_outline_rounded : Icons.check_circle_rounded,
              color: Colors.white,
              size: 20,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                message,
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
            ),
          ],
        ),
        behavior: SnackBarBehavior.floating,
        backgroundColor:
            isError ? const Color(0xFFDC2626) : const Color(0xFF059669),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        margin: const EdgeInsets.all(16),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  void _filterBills(String query) {
    setState(() {
      if (query.trim().isEmpty) {
        filteredBills = List<dynamic>.from(billsList);
      } else {
        final q = query.toLowerCase();
        filteredBills = billsList.where((bill) {
          final inv = (bill['invoice_no'] ?? '').toString().toLowerCase();
          final name = (bill['customer_name'] ?? '').toString().toLowerCase();
          final mobile =
              (bill['customer_mobile'] ?? '').toString().toLowerCase();
          return inv.contains(q) || name.contains(q) || mobile.contains(q);
        }).toList();
      }
    });
  }

  Future<void> fetchTodaysBills({bool fromRefresh = false}) async {
    if (fromRefresh) {
      setState(() => isRefreshing = true);
    }

    try {
      final response = await ApiService.get('/todays-bills/${widget.ownerId}');

      if (!mounted) return;
      if (response.statusCode == 200) {
        final decoded = json.decode(response.body);
        setState(() {
          billsList = decoded['data'] ?? [];
          _filterBills(searchController.text);
          isLoading = false;
          isRefreshing = false;
        });
      } else {
        setState(() {
          isLoading = false;
          isRefreshing = false;
        });
        _showSnack('Failed to load bills!', isError: true);
      }
    } catch (e) {
      debugPrint("Error fetching bills: $e");
      if (mounted) {
        setState(() {
          isLoading = false;
          isRefreshing = false;
        });
        _showSnack('Connection error while loading bills.', isError: true);
      }
    }
  }

  Widget _buildInfoChip(IconData icon, String text, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12.5, color: color),
          const SizedBox(width: 4),
          Text(
            text,
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
              color: color,
            ),
          ),
        ],
      ),
    );
  }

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
              height: 110,
              decoration: BoxDecoration(
                color: shimmerColor,
                borderRadius: BorderRadius.circular(20),
              ),
            ),
            const SizedBox(height: 16),
            ...List.generate(
              4,
              (_) => Container(
                height: 150,
                margin: const EdgeInsets.only(bottom: 12),
                decoration: BoxDecoration(
                  color: shimmerColor,
                  borderRadius: BorderRadius.circular(18),
                ),
              ),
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
        title: const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              "Today's Bills",
              style: TextStyle(fontWeight: FontWeight.w800, fontSize: 18.5),
            ),
            Text(
              'Live Daily Invoices & Details',
              style: TextStyle(fontSize: 11.5, color: Colors.white70),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Refresh Bills',
            onPressed: isRefreshing
                ? null
                : () => fetchTodaysBills(fromRefresh: true),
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
          : billsList.isEmpty
              ? RefreshIndicator(
                  color: const Color(0xFF0F766E),
                  onRefresh: () => fetchTodaysBills(fromRefresh: true),
                  child: ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    children: [
                      SizedBox(
                        height: MediaQuery.of(context).size.height * 0.22,
                      ),
                      Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              width: 90,
                              height: 90,
                              decoration: BoxDecoration(
                                color: const Color(0xFFECFDF5),
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: const Color(
                                    0xFF14B8A6,
                                  ).withValues(alpha: 0.3),
                                  width: 6,
                                ),
                              ),
                              child: const Icon(
                                Icons.receipt_long_rounded,
                                color: Color(0xFF0F766E),
                                size: 44,
                              ),
                            ),
                            const SizedBox(height: 18),
                            const Text(
                              'No Bills Generated Today',
                              style: TextStyle(
                                fontSize: 20,
                                fontWeight: FontWeight.w900,
                                color: Color(0xFF0F172A),
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              'New invoices created today will appear here live.',
                              style: TextStyle(
                                fontSize: 14,
                                color: Colors.grey.shade600,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                )
              : Column(
                  children: [
                    // 1. Top Summary Banner + Search Bar
                    Container(
                      color: const Color(0xFF0F766E),
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                      child: Column(
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 14,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.14),
                              borderRadius: BorderRadius.circular(18),
                              border: Border.all(
                                color: Colors.white.withValues(alpha: 0.22),
                              ),
                            ),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        "TODAY'S COLLECTION",
                                        style: TextStyle(
                                          color: Colors.white.withValues(
                                            alpha: 0.8,
                                          ),
                                          fontSize: 10.5,
                                          fontWeight: FontWeight.w800,
                                          letterSpacing: 0.7,
                                        ),
                                      ),
                                      const SizedBox(height: 4),
                                      TweenAnimationBuilder<double>(
                                        tween: Tween<double>(
                                          begin: 0,
                                          end: _totalRevenueToday,
                                        ),
                                        duration: const Duration(
                                          milliseconds: 800,
                                        ),
                                        curve: Curves.easeOutCubic,
                                        builder: (context, val, _) {
                                          return Text(
                                            '₹${val.toStringAsFixed(2)}',
                                            style: const TextStyle(
                                              color: Colors.white,
                                              fontSize: 23,
                                              fontWeight: FontWeight.w900,
                                            ),
                                          );
                                        },
                                      ),
                                    ],
                                  ),
                                ),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 14,
                                    vertical: 8,
                                  ),
                                  decoration: BoxDecoration(
                                    color: Colors.white,
                                    borderRadius: BorderRadius.circular(14),
                                  ),
                                  child: Column(
                                    children: [
                                      Text(
                                        '${billsList.length}',
                                        style: const TextStyle(
                                          color: Color(0xFF0F766E),
                                          fontSize: 18,
                                          fontWeight: FontWeight.w900,
                                        ),
                                      ),
                                      const Text(
                                        'BILLS',
                                        style: TextStyle(
                                          color: Color(0xFF0F766E),
                                          fontSize: 9.5,
                                          fontWeight: FontWeight.w800,
                                          letterSpacing: 0.5,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 12),
                          // Search Bar
                          Container(
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(14),
                            ),
                            child: TextField(
                              controller: searchController,
                              onChanged: _filterBills,
                              decoration: InputDecoration(
                                hintText:
                                    'Search invoice, customer or mobile...',
                                hintStyle: TextStyle(
                                  color: Colors.grey.shade400,
                                  fontSize: 14,
                                ),
                                prefixIcon: Icon(
                                  Icons.search_rounded,
                                  color: Colors.grey.shade500,
                                ),
                                suffixIcon: searchController.text.isNotEmpty
                                    ? IconButton(
                                        icon: Icon(
                                          Icons.close_rounded,
                                          size: 18,
                                          color: Colors.grey.shade500,
                                        ),
                                        onPressed: () {
                                          searchController.clear();
                                          _filterBills('');
                                        },
                                      )
                                    : null,
                                border: InputBorder.none,
                                contentPadding: const EdgeInsets.symmetric(
                                  vertical: 14,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),

                    // 2. Bills List
                    Expanded(
                      child: RefreshIndicator(
                        color: const Color(0xFF0F766E),
                        onRefresh: () => fetchTodaysBills(fromRefresh: true),
                        child: filteredBills.isEmpty
                            ? Center(
                                child: Text(
                                  'No matching bills found.',
                                  style: TextStyle(
                                    color: Colors.grey.shade500,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              )
                            : ListView.builder(
                                physics: const AlwaysScrollableScrollPhysics(
                                  parent: BouncingScrollPhysics(),
                                ),
                                padding: const EdgeInsets.fromLTRB(
                                  14,
                                  14,
                                  14,
                                  24,
                                ),
                                itemCount: filteredBills.length,
                                itemBuilder: (context, index) {
                                  final bill = filteredBills[index];

                                  String timeStr = '';
                                  if (bill['sale_date'] != null) {
                                    final dt = DateTime.tryParse(
                                      bill['sale_date'].toString(),
                                    )?.toLocal();
                                    if (dt != null) {
                                      timeStr =
                                          "${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}";
                                    }
                                  }

                                  final List items = bill['items'] ?? [];
                                  final String custName =
                                      (bill['customer_name'] != null &&
                                              bill['customer_name']
                                                  .toString()
                                                  .trim()
                                                  .isNotEmpty)
                                          ? bill['customer_name'].toString()
                                          : 'Walk-in Customer';
                                  final String custMobile =
                                      (bill['customer_mobile'] != null &&
                                              bill['customer_mobile']
                                                  .toString()
                                                  .trim()
                                                  .isNotEmpty)
                                          ? bill['customer_mobile'].toString()
                                          : 'N/A';

                                  return _StaggeredEntrance(
                                    delayMs: (index * 45).clamp(0, 320),
                                    child: Container(
                                      margin: const EdgeInsets.only(bottom: 12),
                                      padding: const EdgeInsets.all(15),
                                      decoration: BoxDecoration(
                                        color: Colors.white,
                                        borderRadius: BorderRadius.circular(18),
                                        border: Border.all(
                                          color: Colors.grey.shade100,
                                        ),
                                        boxShadow: [
                                          BoxShadow(
                                            color: Colors.black.withValues(
                                              alpha: 0.035,
                                            ),
                                            blurRadius: 12,
                                            offset: const Offset(0, 5),
                                          ),
                                        ],
                                      ),
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          // Top Row: Invoice + Amount Pill
                                          Row(
                                            children: [
                                              Container(
                                                width: 40,
                                                height: 40,
                                                decoration: BoxDecoration(
                                                  color: const Color(
                                                    0xFF0F766E,
                                                  ).withValues(alpha: 0.1),
                                                  borderRadius:
                                                      BorderRadius.circular(12),
                                                ),
                                                child: const Icon(
                                                  Icons.receipt_rounded,
                                                  color: Color(0xFF0F766E),
                                                  size: 20,
                                                ),
                                              ),
                                              const SizedBox(width: 11),
                                              Expanded(
                                                child: Column(
                                                  crossAxisAlignment:
                                                      CrossAxisAlignment.start,
                                                  children: [
                                                    Text(
                                                      '${bill['invoice_no'] ?? 'Invoice'}',
                                                      style: const TextStyle(
                                                        fontWeight:
                                                            FontWeight.w900,
                                                        fontSize: 15,
                                                        color: Color(
                                                          0xFF0F172A,
                                                        ),
                                                      ),
                                                      maxLines: 1,
                                                      overflow:
                                                          TextOverflow.ellipsis,
                                                    ),
                                                    if (timeStr.isNotEmpty)
                                                      Text(
                                                        'Time: $timeStr',
                                                        style: TextStyle(
                                                          fontSize: 11.5,
                                                          color: Colors
                                                              .grey
                                                              .shade500,
                                                          fontWeight:
                                                              FontWeight.w600,
                                                        ),
                                                      ),
                                                  ],
                                                ),
                                              ),
                                              Container(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                      horizontal: 11,
                                                      vertical: 6,
                                                    ),
                                                decoration: BoxDecoration(
                                                  color: const Color(
                                                    0xFFECFDF5,
                                                  ),
                                                  borderRadius:
                                                      BorderRadius.circular(12),
                                                ),
                                                child: Text(
                                                  '₹${_toDouble(bill['total_amount']).toStringAsFixed(2)}',
                                                  style: const TextStyle(
                                                    fontSize: 15.5,
                                                    fontWeight: FontWeight.w900,
                                                    color: Color(0xFF059669),
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ),
                                          const SizedBox(height: 12),

                                          // Customer Info Chips
                                          Wrap(
                                            spacing: 6,
                                            runSpacing: 6,
                                            children: [
                                              _buildInfoChip(
                                                Icons.person_rounded,
                                                custName,
                                                const Color(0xFF1E293B),
                                              ),
                                              _buildInfoChip(
                                                Icons.phone_rounded,
                                                custMobile,
                                                const Color(0xFF2563EB),
                                              ),
                                            ],
                                          ),
                                          const SizedBox(height: 12),

                                          // Medicines Purchased Box
                                          Container(
                                            width: double.infinity,
                                            padding: const EdgeInsets.all(12),
                                            decoration: BoxDecoration(
                                              color: const Color(0xFFF8FAFC),
                                              borderRadius:
                                                  BorderRadius.circular(14),
                                              border: Border.all(
                                                color: Colors.grey.shade200,
                                              ),
                                            ),
                                            child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: [
                                                Row(
                                                  children: [
                                                    const Icon(
                                                      Icons.medication_rounded,
                                                      size: 15,
                                                      color: Color(0xFF0F766E),
                                                    ),
                                                    const SizedBox(width: 5),
                                                    Text(
                                                      'Medicines Purchased (${items.length})',
                                                      style: const TextStyle(
                                                        fontWeight:
                                                            FontWeight.w800,
                                                        fontSize: 12.5,
                                                        color: Color(
                                                          0xFF0F766E,
                                                        ),
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                                const SizedBox(height: 8),
                                                items.isEmpty
                                                    ? Text(
                                                        'Items details not recorded',
                                                        style: TextStyle(
                                                          fontSize: 12,
                                                          fontStyle:
                                                              FontStyle.italic,
                                                          color: Colors
                                                              .grey
                                                              .shade500,
                                                        ),
                                                      )
                                                    : Column(
                                                        children: items
                                                            .map<Widget>((
                                                              item,
                                                            ) {
                                                          return Padding(
                                                            padding:
                                                                const EdgeInsets.symmetric(
                                                                  vertical: 3.5,
                                                                ),
                                                            child: Row(
                                                              children: [
                                                                Expanded(
                                                                  child: Text(
                                                                    '• ${item['medicine_name'] ?? 'Unknown'}',
                                                                    style:
                                                                        const TextStyle(
                                                                          fontSize:
                                                                              13.5,
                                                                          fontWeight:
                                                                              FontWeight.w600,
                                                                          color:
                                                                              Color(0xFF1E293B),
                                                                        ),
                                                                    maxLines:
                                                                        1,
                                                                    overflow:
                                                                        TextOverflow.ellipsis,
                                                                  ),
                                                                ),
                                                                const SizedBox(
                                                                  width: 8,
                                                                ),
                                                                Container(
                                                                  padding:
                                                                      const EdgeInsets.symmetric(
                                                                        horizontal:
                                                                            8,
                                                                        vertical:
                                                                            2,
                                                                      ),
                                                                  decoration:
                                                                      BoxDecoration(
                                                                        color: Colors
                                                                            .white,
                                                                        borderRadius:
                                                                            BorderRadius.circular(8),
                                                                        border: Border.all(
                                                                          color: Colors.grey.shade200,
                                                                        ),
                                                                      ),
                                                                  child: Text(
                                                                    'Qty: ${item['quantity']}',
                                                                    style: TextStyle(
                                                                      fontSize:
                                                                          12,
                                                                      fontWeight:
                                                                          FontWeight.w800,
                                                                      color: Colors
                                                                          .grey
                                                                          .shade700,
                                                                    ),
                                                                  ),
                                                                ),
                                                              ],
                                                            ),
                                                          );
                                                        }).toList(),
                                                      ),
                                              ],
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  );
                                },
                              ),
                      ),
                    ),
                  ],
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
      duration: Duration(milliseconds: 380 + delayMs),
      curve: Curves.easeOutCubic,
      builder: (context, value, child) {
        return Opacity(
          opacity: value,
          child: Transform.translate(
            offset: Offset(0, 18 * (1 - value)),
            child: child,
          ),
        );
      },
      child: child,
    );
  }
}
