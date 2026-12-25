import 'package:flutter/material.dart';
import 'dart:convert';
import 'services/api_service.dart';

class NearExpiryScreen extends StatefulWidget {
  final int ownerId;

  const NearExpiryScreen({super.key, required this.ownerId});

  @override
  State<NearExpiryScreen> createState() => _NearExpiryScreenState();
}

class _NearExpiryScreenState extends State<NearExpiryScreen>
    with SingleTickerProviderStateMixin {
  List<dynamic> expiryList = [];
  List<dynamic> filteredList = [];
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
    fetchExpiryList();
  }

  @override
  void dispose() {
    searchController.dispose();
    _shimmerController.dispose();
    super.dispose();
  }

  void _filterList(String query) {
    setState(() {
      if (query.trim().isEmpty) {
        filteredList = List<dynamic>.from(expiryList);
      } else {
        final q = query.toLowerCase();
        filteredList = expiryList.where((med) {
          final name = (med['medicine_name'] ?? '').toString().toLowerCase();
          final batch = (med['batch_no'] ?? '').toString().toLowerCase();
          return name.contains(q) || batch.contains(q);
        }).toList();
      }
    });
  }

  Future<void> fetchExpiryList({bool fromRefresh = false}) async {
    if (fromRefresh) {
      setState(() => isRefreshing = true);
    }

    try {
      final response = await ApiService.get('/near-expiry/${widget.ownerId}');
      if (!mounted) return;
      if (response.statusCode == 200) {
        final decoded = json.decode(response.body);
        setState(() {
          expiryList = decoded['data'] ?? [];
          _filterList(searchController.text);
          isLoading = false;
          isRefreshing = false;
        });
      } else {
        setState(() {
          isLoading = false;
          isRefreshing = false;
        });
      }
    } catch (e) {
      debugPrint("Error: $e");
      if (mounted) {
        setState(() {
          isLoading = false;
          isRefreshing = false;
        });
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
          Icon(icon, size: 13, color: color),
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
              5,
              (_) => Container(
                height: 94,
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
        backgroundColor: const Color(0xFFBE123C),
        foregroundColor: Colors.white,
        title: const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Expiring Soon',
              style: TextStyle(fontWeight: FontWeight.w800, fontSize: 18.5),
            ),
            Text(
              'Near Expiry Priority Alerts',
              style: TextStyle(fontSize: 11.5, color: Colors.white70),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Refresh',
            onPressed: isRefreshing
                ? null
                : () => fetchExpiryList(fromRefresh: true),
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
          : expiryList.isEmpty
              ? RefreshIndicator(
                  color: const Color(0xFF059669),
                  onRefresh: () => fetchExpiryList(fromRefresh: true),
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
                                    0xFF10B981,
                                  ).withValues(alpha: 0.3),
                                  width: 6,
                                ),
                              ),
                              child: const Icon(
                                Icons.event_available_rounded,
                                color: Color(0xFF059669),
                                size: 46,
                              ),
                            ),
                            const SizedBox(height: 18),
                            const Text(
                              'All Stock is Safe! 🥳',
                              style: TextStyle(
                                fontSize: 21,
                                fontWeight: FontWeight.w900,
                                color: Color(0xFF0F172A),
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              'All good! No medicines expiring soon.',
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
                    // 1. Top Alert Banner + Search Bar
                    Container(
                      color: const Color(0xFFBE123C),
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                      child: Column(
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 12,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.15),
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(
                                color: Colors.white.withValues(alpha: 0.22),
                              ),
                            ),
                            child: Row(
                              children: [
                                Container(
                                  padding: const EdgeInsets.all(8),
                                  decoration: BoxDecoration(
                                    color: Colors.white.withValues(alpha: 0.2),
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: const Icon(
                                    Icons.schedule_rounded,
                                    color: Colors.white,
                                    size: 24,
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        '${expiryList.length} ${expiryList.length == 1 ? 'Medicine' : 'Medicines'} Expiring Soon',
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontWeight: FontWeight.w800,
                                          fontSize: 15.5,
                                        ),
                                      ),
                                      Text(
                                        'Prioritize selling or returning these batches first',
                                        style: TextStyle(
                                          color: Colors.white.withValues(
                                            alpha: 0.85,
                                          ),
                                          fontSize: 12,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 12),
                          // Search Input
                          Container(
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(14),
                            ),
                            child: TextField(
                              controller: searchController,
                              onChanged: _filterList,
                              decoration: InputDecoration(
                                hintText: 'Search by medicine name or batch...',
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
                                          _filterList('');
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

                    // 2. Near Expiry List
                    Expanded(
                      child: RefreshIndicator(
                        color: const Color(0xFFBE123C),
                        onRefresh: () => fetchExpiryList(fromRefresh: true),
                        child: filteredList.isEmpty
                            ? Center(
                                child: Text(
                                  'No matching medicines found.',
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
                                itemCount: filteredList.length,
                                itemBuilder: (context, index) {
                                  final medicine = filteredList[index];
                                  final String name =
                                      medicine['medicine_name']?.toString() ??
                                      'Unknown';
                                  final String batch =
                                      medicine['batch_no']?.toString() ?? 'N/A';
                                  final String qty =
                                      medicine['quantity']?.toString() ?? '0';
                                  final String expDate =
                                      medicine['expiry_date']?.toString() ??
                                      '-';

                                  return _StaggeredEntrance(
                                    delayMs: (index * 50).clamp(0, 350),
                                    child: Container(
                                      margin: const EdgeInsets.only(bottom: 12),
                                      padding: const EdgeInsets.all(14),
                                      decoration: BoxDecoration(
                                        color: Colors.white,
                                        borderRadius: BorderRadius.circular(18),
                                        border: Border.all(
                                          color: const Color(
                                            0xFFFDA4AF,
                                          ).withValues(alpha: 0.6),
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
                                      child: Row(
                                        children: [
                                          Container(
                                            width: 44,
                                            height: 44,
                                            decoration: BoxDecoration(
                                              color: const Color(0xFFFFF1F2),
                                              borderRadius:
                                                  BorderRadius.circular(13),
                                            ),
                                            child: const Icon(
                                              Icons.warning_amber_rounded,
                                              color: Color(0xFFE11D48),
                                              size: 24,
                                            ),
                                          ),
                                          const SizedBox(width: 12),
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: [
                                                Text(
                                                  name,
                                                  style: const TextStyle(
                                                    fontWeight: FontWeight.w800,
                                                    fontSize: 15.5,
                                                    color: Color(0xFF0F172A),
                                                  ),
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                ),
                                                const SizedBox(height: 7),
                                                Wrap(
                                                  spacing: 6,
                                                  runSpacing: 6,
                                                  children: [
                                                    _buildInfoChip(
                                                      Icons.tag_rounded,
                                                      'Batch: $batch',
                                                      const Color(0xFF475569),
                                                    ),
                                                    _buildInfoChip(
                                                      Icons.inventory_2_rounded,
                                                      'Stock: $qty',
                                                      const Color(0xFF0F766E),
                                                    ),
                                                  ],
                                                ),
                                              ],
                                            ),
                                          ),
                                          const SizedBox(width: 10),
                                          // Highlighted Expiry Box
                                          Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 11,
                                              vertical: 8,
                                            ),
                                            decoration: BoxDecoration(
                                              color: const Color(0xFFFFF1F2),
                                              borderRadius:
                                                  BorderRadius.circular(12),
                                              border: Border.all(
                                                color: const Color(0xFFFDA4AF),
                                              ),
                                            ),
                                            child: Column(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                const Text(
                                                  'EXPIRY',
                                                  style: TextStyle(
                                                    fontSize: 9.5,
                                                    fontWeight: FontWeight.w800,
                                                    letterSpacing: 0.6,
                                                    color: Color(0xFFBE123C),
                                                  ),
                                                ),
                                                const SizedBox(height: 2),
                                                Text(
                                                  expDate,
                                                  style: const TextStyle(
                                                    color: Color(0xFFE11D48),
                                                    fontWeight: FontWeight.w900,
                                                    fontSize: 14,
                                                  ),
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
