import 'package:flutter/material.dart';
import 'dart:convert';
import 'services/api_service.dart';

class ReturnsScreen extends StatefulWidget {
  final int ownerId;
  const ReturnsScreen({super.key, required this.ownerId});

  @override
  State<ReturnsScreen> createState() => _ReturnsScreenState();
}

class _ReturnsScreenState extends State<ReturnsScreen>
    with SingleTickerProviderStateMixin {
  List<dynamic> displayBills = [];
  bool isLoading = true;
  bool isRefreshing = false;
  bool isSearchMode = false;

  final TextEditingController searchController = TextEditingController();
  late AnimationController _shimmerController;

  @override
  void initState() {
    super.initState();
    _shimmerController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1100),
    )..repeat(reverse: true);
    fetchRecentBills();
  }

  @override
  void dispose() {
    searchController.dispose();
    _shimmerController.dispose();
    super.dispose();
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

  // 1. By default pichle 15 din ke bills load karega
  Future<void> fetchRecentBills({bool fromRefresh = false}) async {
    if (mounted) {
      setState(() {
        isSearchMode = false;
        if (fromRefresh) {
          isRefreshing = true;
        } else {
          isLoading = true;
        }
      });
    }
    try {
      final response = await ApiService.get('/recent-bills/${widget.ownerId}');
      if (response.statusCode == 200) {
        final parsed = json.decode(response.body);
        if (mounted) {
          setState(() {
            displayBills = parsed['data'] ?? [];
          });
        }
      }
    } catch (e) {
      debugPrint("Error fetching bills: $e");
    } finally {
      if (mounted) {
        setState(() {
          isLoading = false;
          isRefreshing = false;
        });
      }
    }
  }

  // 2. Name ya Mobile number se search karega
  Future<void> searchCustomerBills() async {
    final query = searchController.text.trim();
    FocusScope.of(context).unfocus();

    if (query.isEmpty) {
      fetchRecentBills();
      return;
    }

    if (mounted) {
      setState(() {
        isLoading = true;
        isSearchMode = true;
      });
    }
    try {
      final encodedQuery = Uri.encodeQueryComponent(query);
      final response = await ApiService.get(
        '/search-bills/${widget.ownerId}?query=$encodedQuery',
      );

      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        if (data['success'] == true && mounted) {
          setState(() => displayBills = data['data'] ?? []);
        }
      }
    } catch (e) {
      if (mounted) _showSnack('Search Error: $e', isError: true);
    } finally {
      if (mounted) setState(() => isLoading = false);
    }
  }

  // Discount kaat kar sahi refund amount nikalna
  double calculateRefundAmount(dynamic bill, double returnQty, double itemMrp) {
    double originalSubtotal = 0;
    List items = bill['items'] ?? [];

    for (var i in items) {
      double mrp = double.tryParse(i['mrp'].toString()) ?? 0;
      double qty = double.tryParse(i['quantity'].toString()) ?? 0;
      originalSubtotal += (mrp * qty);
    }

    double totalPaid = double.tryParse(bill['total_amount'].toString()) ?? 0;
    double returnItemValue = returnQty * itemMrp;

    if (originalSubtotal <= 0) return returnItemValue;
    double exactRefund = (returnItemValue / originalSubtotal) * totalPaid;

    return exactRefund;
  }

  Future<void> processReturn(dynamic bill, dynamic item) async {
    int invoiceId = bill['invoice_id'];
    int itemId = item['item_id'];
    String medName = item['medicine_name']?.toString() ?? 'Medicine';

    double maxQty = double.tryParse(item['quantity'].toString()) ?? 0.0;
    double mrp = double.tryParse(item['mrp'].toString()) ?? 0.0;
    int tps =
        item['tps'] != null ? int.tryParse(item['tps'].toString()) ?? 1 : 1;
    if (tps <= 0) tps = 1;

    int maxPacks = maxQty.toInt();
    int maxTabs = ((maxQty - maxPacks) * tps).round();

    int returnPacks = maxPacks;
    int returnTabs = maxTabs;

    final TextEditingController packsController =
        TextEditingController(text: returnPacks.toString());
    final TextEditingController tabsController =
        TextEditingController(text: returnTabs.toString());

    await showGeneralDialog(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Return Medicine',
      barrierColor: Colors.black54,
      transitionDuration: const Duration(milliseconds: 260),
      pageBuilder: (context, anim1, anim2) => const SizedBox.shrink(),
      transitionBuilder: (context, animation, secondaryAnimation, child) {
        final curved =
            CurvedAnimation(parent: animation, curve: Curves.easeOutBack);
        return ScaleTransition(
          scale: curved,
          child: FadeTransition(
            opacity: animation,
            child: StatefulBuilder(
              builder: (stCtx, setStateDialog) {
                double currentReturnQty = returnPacks + (returnTabs / tps);
                double exactRefund =
                    calculateRefundAmount(bill, currentReturnQty, mrp);
                bool isValidQty =
                    currentReturnQty > 0 && currentReturnQty <= maxQty + 0.001;

                return AlertDialog(
                  backgroundColor: Colors.white,
                  surfaceTintColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(24),
                  ),
                  contentPadding: const EdgeInsets.fromLTRB(22, 22, 22, 18),
                  content: SingleChildScrollView(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Header
                        Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: const Color(0xFFFEF2F2),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: const Icon(
                                Icons.assignment_return_rounded,
                                color: Color(0xFFDC2626),
                                size: 22,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text(
                                    'Return Medicine',
                                    style: TextStyle(
                                      fontSize: 17.5,
                                      fontWeight: FontWeight.w900,
                                      color: Color(0xFF0F172A),
                                    ),
                                  ),
                                  Text(
                                    medName,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 13,
                                      color: Colors.grey.shade600,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 14),

                        // Available Badge
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 8,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xFFF8FAFC),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: Colors.grey.shade200),
                          ),
                          child: Text(
                            'Available to return: $maxPacks Packs, $maxTabs Tabs',
                            style: const TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                              color: Color(0xFF475569),
                            ),
                          ),
                        ),
                        const SizedBox(height: 16),

                        // Packs & Tabs Inputs
                        Row(
                          children: [
                            Expanded(
                              child: TextField(
                                controller: packsController,
                                keyboardType: TextInputType.number,
                                decoration: InputDecoration(
                                  labelText: 'Packs',
                                  filled: true,
                                  fillColor: const Color(0xFFF8FAFC),
                                  border: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  focusedBorder: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(12),
                                    borderSide: const BorderSide(
                                      color: Color(0xFFDC2626),
                                      width: 1.6,
                                    ),
                                  ),
                                ),
                                onChanged: (val) {
                                  setStateDialog(() {
                                    returnPacks = int.tryParse(val) ?? 0;
                                  });
                                },
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: TextField(
                                controller: tabsController,
                                keyboardType: TextInputType.number,
                                decoration: InputDecoration(
                                  labelText: 'Tabs',
                                  filled: true,
                                  fillColor: const Color(0xFFF8FAFC),
                                  border: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  focusedBorder: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(12),
                                    borderSide: const BorderSide(
                                      color: Color(0xFFDC2626),
                                      width: 1.6,
                                    ),
                                  ),
                                ),
                                onChanged: (val) {
                                  setStateDialog(() {
                                    returnTabs = int.tryParse(val) ?? 0;
                                  });
                                },
                              ),
                            ),
                          ],
                        ),

                        if (!isValidQty) ...[
                          const SizedBox(height: 8),
                          const Text(
                            'Quantity must be greater than 0 and within max available.',
                            style: TextStyle(
                              color: Color(0xFFDC2626),
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                        const SizedBox(height: 18),

                        // Live Refund Box
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 12,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xFFECFDF5),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: const Color(
                                0xFF10B981,
                              ).withValues(alpha: 0.35),
                            ),
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              const Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'REFUND AMOUNT',
                                    style: TextStyle(
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.w800,
                                      letterSpacing: 0.6,
                                      color: Color(0xFF047857),
                                    ),
                                  ),
                                  Text(
                                    'Discount adjusted',
                                    style: TextStyle(
                                      fontSize: 11,
                                      color: Color(0xFF059669),
                                    ),
                                  ),
                                ],
                              ),
                              Text(
                                '₹${exactRefund.toStringAsFixed(2)}',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w900,
                                  fontSize: 20,
                                  color: Color(0xFF059669),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 20),

                        // Action Buttons
                        Row(
                          children: [
                            Expanded(
                              child: OutlinedButton(
                                style: OutlinedButton.styleFrom(
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 12,
                                  ),
                                  side: BorderSide(color: Colors.grey.shade300),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                ),
                                onPressed: () => Navigator.pop(stCtx),
                                child: Text(
                                  'Cancel',
                                  style: TextStyle(
                                    color: Colors.grey.shade700,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: ElevatedButton(
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: isValidQty
                                      ? const Color(0xFFDC2626)
                                      : Colors.grey.shade300,
                                  foregroundColor: Colors.white,
                                  elevation: 0,
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 12,
                                  ),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                ),
                                onPressed: !isValidQty
                                    ? null
                                    : () async {
                                        Navigator.pop(stCtx);
                                        if (mounted) {
                                          setState(() => isLoading = true);
                                        }

                                        try {
                                          final response = await ApiService.post(
                                            '/return-medicine',
                                            {
                                              'owner_id': widget.ownerId,
                                              'invoice_id': invoiceId,
                                              'item_id': itemId,
                                              'medicine_name': medName,
                                              'return_quantity': double.parse(
                                                currentReturnQty.toStringAsFixed(
                                                  3,
                                                ),
                                              ),
                                              'mrp': mrp,
                                              'refund_amount': exactRefund,
                                            },
                                          );
                                          final data = json.decode(response.body);
                                          if (!mounted) return;
                                          if (response.statusCode == 200) {
                                            _showSnack(
                                              data['message']?.toString() ??
                                                  'Return processed successfully!',
                                            );
                                            await fetchRecentBills();
                                          } else {
                                            _showSnack(
                                              data['error']?.toString() ??
                                                  'Return Failed',
                                              isError: true,
                                            );
                                          }
                                        } catch (e) {
                                          if (mounted) {
                                            _showSnack(
                                              'Error: $e',
                                              isError: true,
                                            );
                                          }
                                        } finally {
                                          if (mounted) {
                                            setState(() => isLoading = false);
                                          }
                                        }
                                      },
                                child: const Text(
                                  'Confirm Return',
                                  style: TextStyle(fontWeight: FontWeight.w800),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        );
      },
    );

    packsController.dispose();
    tabsController.dispose();
  }

  Widget _buildInfoChip(IconData icon, String text, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(7),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12, color: color),
          const SizedBox(width: 4),
          Text(
            text,
            style: TextStyle(
              fontSize: 11,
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
          padding: const EdgeInsets.all(14),
          children: List.generate(
            5,
            (_) => Container(
              height: 98,
              margin: const EdgeInsets.only(bottom: 12),
              decoration: BoxDecoration(
                color: shimmerColor,
                borderRadius: BorderRadius.circular(18),
              ),
            ),
          ),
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
        backgroundColor: const Color(0xFFB91C1C),
        foregroundColor: Colors.white,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Customers & Returns',
              style: TextStyle(fontWeight: FontWeight.w800, fontSize: 18.5),
            ),
            Text(
              isSearchMode
                  ? '${displayBills.length} Search Results'
                  : 'Recent 15 Days Bills (${displayBills.length})',
              style: const TextStyle(fontSize: 11.5, color: Colors.white70),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Refresh Bills',
            onPressed: isRefreshing
                ? null
                : () {
                    searchController.clear();
                    fetchRecentBills(fromRefresh: true);
                  },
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
      body: Column(
        children: [
          // 1. Floating Search Bar Header
          Container(
            color: const Color(0xFFB91C1C),
            padding: const EdgeInsets.fromLTRB(14, 4, 14, 16),
            child: Container(
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.1),
                    blurRadius: 10,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: Row(
                children: [
                  const SizedBox(width: 12),
                  Icon(Icons.search_rounded, color: Colors.grey.shade500),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      controller: searchController,
                      onSubmitted: (_) => searchCustomerBills(),
                      onChanged: (_) => setState(() {}),
                      decoration: InputDecoration(
                        hintText: 'Search customer name or mobile...',
                        hintStyle: TextStyle(
                          color: Colors.grey.shade400,
                          fontSize: 14,
                        ),
                        border: InputBorder.none,
                        isDense: true,
                        contentPadding: const EdgeInsets.symmetric(
                          vertical: 14,
                        ),
                      ),
                    ),
                  ),
                  if (searchController.text.isNotEmpty)
                    IconButton(
                      icon: Icon(
                        Icons.close_rounded,
                        size: 18,
                        color: Colors.grey.shade500,
                      ),
                      onPressed: () {
                        searchController.clear();
                        fetchRecentBills();
                      },
                    ),
                  Padding(
                    padding: const EdgeInsets.all(5),
                    child: _AnimatedPressButton(
                      onTap: searchCustomerBills,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 9,
                        ),
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(
                            colors: [Color(0xFFB91C1C), Color(0xFFDC2626)],
                          ),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: const Text(
                          'Search',
                          style: TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w800,
                            fontSize: 12.5,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),

          // 2. Bills List Section
          Expanded(
            child: isLoading
                ? _buildSkeletonLoader()
                : RefreshIndicator(
                    color: const Color(0xFFB91C1C),
                    onRefresh: () => fetchRecentBills(fromRefresh: true),
                    child: displayBills.isEmpty
                        ? ListView(
                            physics: const AlwaysScrollableScrollPhysics(),
                            children: [
                              SizedBox(
                                height:
                                    MediaQuery.of(context).size.height * 0.22,
                              ),
                              Center(
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      Icons.receipt_long_outlined,
                                      size: 56,
                                      color: Colors.grey.shade300,
                                    ),
                                    const SizedBox(height: 12),
                                    Text(
                                      'No bills found.',
                                      style: TextStyle(
                                        fontSize: 16,
                                        fontWeight: FontWeight.w700,
                                        color: Colors.grey.shade500,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          )
                        : ListView.builder(
                            physics: const AlwaysScrollableScrollPhysics(
                              parent: BouncingScrollPhysics(),
                            ),
                            padding: const EdgeInsets.fromLTRB(14, 14, 14, 24),
                            itemCount: displayBills.length,
                            itemBuilder: (context, index) {
                              final bill = displayBills[index];
                              final String rawDate =
                                  bill['sale_date']?.toString() ?? '';
                              final String dateStr = rawDate.length >= 10
                                  ? rawDate.substring(0, 10)
                                  : rawDate;
                              final List items = bill['items'] ?? [];
                              final String custName =
                                  (bill['customer_name']
                                              ?.toString()
                                              .trim()
                                              .isNotEmpty ??
                                          false)
                                      ? bill['customer_name'].toString()
                                      : 'Walk-in Customer';
                              final String custMobile =
                                  (bill['customer_mobile']
                                              ?.toString()
                                              .trim()
                                              .isNotEmpty ??
                                          false)
                                      ? bill['customer_mobile'].toString()
                                      : 'N/A';

                              return _StaggeredEntrance(
                                delayMs: (index * 45).clamp(0, 320),
                                child: Container(
                                  margin: const EdgeInsets.only(bottom: 12),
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
                                  child: Theme(
                                    data: Theme.of(context).copyWith(
                                      dividerColor: Colors.transparent,
                                    ),
                                    child: ExpansionTile(
                                      tilePadding: const EdgeInsets.symmetric(
                                        horizontal: 14,
                                        vertical: 6,
                                      ),
                                      childrenPadding:
                                          const EdgeInsets.fromLTRB(
                                            14,
                                            0,
                                            14,
                                            12,
                                          ),
                                      leading: Container(
                                        width: 44,
                                        height: 44,
                                        decoration: BoxDecoration(
                                          color: const Color(0xFFFEF2F2),
                                          borderRadius: BorderRadius.circular(
                                            13,
                                          ),
                                        ),
                                        child: const Icon(
                                          Icons.receipt_long_rounded,
                                          color: Color(0xFFDC2626),
                                          size: 22,
                                        ),
                                      ),
                                      title: Row(
                                        children: [
                                          Expanded(
                                            child: Text(
                                              custName,
                                              style: const TextStyle(
                                                fontWeight: FontWeight.w800,
                                                fontSize: 15,
                                                color: Color(0xFF0F172A),
                                              ),
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                          ),
                                          const SizedBox(width: 6),
                                          Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 9,
                                              vertical: 4,
                                            ),
                                            decoration: BoxDecoration(
                                              color: const Color(0xFFECFDF5),
                                              borderRadius:
                                                  BorderRadius.circular(10),
                                            ),
                                            child: Text(
                                              '₹${bill['total_amount']}',
                                              style: const TextStyle(
                                                fontSize: 13.5,
                                                fontWeight: FontWeight.w900,
                                                color: Color(0xFF059669),
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                      subtitle: Padding(
                                        padding: const EdgeInsets.only(top: 6),
                                        child: Wrap(
                                          spacing: 6,
                                          runSpacing: 5,
                                          children: [
                                            _buildInfoChip(
                                              Icons.tag_rounded,
                                              '${bill['invoice_no'] ?? '-'}',
                                              const Color(0xFF475569),
                                            ),
                                            if (dateStr.isNotEmpty)
                                              _buildInfoChip(
                                                Icons.calendar_today_rounded,
                                                dateStr,
                                                const Color(0xFF2563EB),
                                              ),
                                            _buildInfoChip(
                                              Icons.phone_rounded,
                                              custMobile,
                                              const Color(0xFF0F766E),
                                            ),
                                          ],
                                        ),
                                      ),
                                      children: [
                                        Divider(
                                          height: 1,
                                          color: Colors.grey.shade100,
                                        ),
                                        const SizedBox(height: 8),
                                        ...items.map<Widget>((item) {
                                          double qty = double.tryParse(
                                                item['quantity'].toString(),
                                              ) ??
                                              0.0;
                                          double mrp = double.tryParse(
                                                item['mrp'].toString(),
                                              ) ??
                                              0.0;
                                          int tps = item['tps'] != null
                                              ? int.tryParse(
                                                    item['tps'].toString(),
                                                  ) ??
                                                  1
                                              : 1;
                                          if (tps <= 0) tps = 1;

                                          int packs = qty.toInt();
                                          int tabs =
                                              ((qty - packs) * tps).round();

                                          String displayQty = '';
                                          if (packs > 0 && tabs > 0) {
                                            displayQty =
                                                '$packs Packs, $tabs Tabs';
                                          } else if (packs > 0) {
                                            displayQty = '$packs Packs';
                                          } else if (tabs > 0) {
                                            displayQty = '$tabs Tabs';
                                          } else {
                                            displayQty = '0 Packs';
                                          }

                                          return Container(
                                            margin: const EdgeInsets.only(
                                              bottom: 8,
                                            ),
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 12,
                                              vertical: 10,
                                            ),
                                            decoration: BoxDecoration(
                                              color: const Color(0xFFF8FAFC),
                                              borderRadius:
                                                  BorderRadius.circular(14),
                                              border: Border.all(
                                                color: Colors.grey.shade200,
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
                                                        item['medicine_name']
                                                                ?.toString() ??
                                                            '',
                                                        style: const TextStyle(
                                                          fontWeight:
                                                              FontWeight.w800,
                                                          fontSize: 14,
                                                          color: Color(
                                                            0xFF1E293B,
                                                          ),
                                                        ),
                                                      ),
                                                      const SizedBox(height: 3),
                                                      Text(
                                                        'Qty: $displayQty  •  MRP: ₹${mrp.toStringAsFixed(2)}',
                                                        style: TextStyle(
                                                          fontSize: 12,
                                                          color: Colors
                                                              .grey
                                                              .shade600,
                                                          fontWeight:
                                                              FontWeight.w600,
                                                        ),
                                                      ),
                                                    ],
                                                  ),
                                                ),
                                                const SizedBox(width: 8),
                                                _AnimatedPressButton(
                                                  onTap: () =>
                                                      processReturn(bill, item),
                                                  child: Container(
                                                    padding:
                                                        const EdgeInsets.symmetric(
                                                          horizontal: 12,
                                                          vertical: 7,
                                                        ),
                                                    decoration: BoxDecoration(
                                                      color: const Color(
                                                        0xFFFEF2F2,
                                                      ),
                                                      borderRadius:
                                                          BorderRadius.circular(
                                                            10,
                                                          ),
                                                      border: Border.all(
                                                        color: const Color(
                                                          0xFFFCA5A5,
                                                        ),
                                                      ),
                                                    ),
                                                    child: const Row(
                                                      mainAxisSize:
                                                          MainAxisSize.min,
                                                      children: [
                                                        Icon(
                                                          Icons
                                                              .keyboard_return_rounded,
                                                          size: 16,
                                                          color: Color(
                                                            0xFFDC2626,
                                                          ),
                                                        ),
                                                        SizedBox(width: 4),
                                                        Text(
                                                          'Return',
                                                          style: TextStyle(
                                                            color: Color(
                                                              0xFFDC2626,
                                                            ),
                                                            fontWeight:
                                                                FontWeight.w800,
                                                            fontSize: 12.5,
                                                          ),
                                                        ),
                                                      ],
                                                    ),
                                                  ),
                                                ),
                                              ],
                                            ),
                                          );
                                        }),
                                      ],
                                    ),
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

// Press-Scale Bounce Micro-Interaction
class _AnimatedPressButton extends StatefulWidget {
  final Widget child;
  final VoidCallback onTap;

  const _AnimatedPressButton({required this.child, required this.onTap});

  @override
  State<_AnimatedPressButton> createState() => _AnimatedPressButtonState();
}

class _AnimatedPressButtonState extends State<_AnimatedPressButton> {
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
        scale: _isPressed ? 0.95 : 1.0,
        duration: const Duration(milliseconds: 100),
        curve: Curves.easeOut,
        child: widget.child,
      ),
    );
  }
}
