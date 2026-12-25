import 'package:flutter/material.dart';
import 'dart:convert';
import 'services/api_service.dart';

typedef ItemMap = Map<String, dynamic>;

class InventoryScreen extends StatefulWidget {
  final int ownerId;
  const InventoryScreen({super.key, required this.ownerId});

  @override
  State<InventoryScreen> createState() => _InventoryScreenState();
}

class _InventoryScreenState extends State<InventoryScreen>
    with SingleTickerProviderStateMixin {
  List<ItemMap> inventory = [];
  List<ItemMap> filteredInventory = [];
  bool isLoading = true;
  bool isRefreshing = false;
  String selectedFilter = 'All'; // All, In Stock, Low Stock, Out of Stock

  final TextEditingController searchController = TextEditingController();
  late AnimationController _shimmerController;

  @override
  void initState() {
    super.initState();
    _shimmerController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1100),
    )..repeat(reverse: true);
    fetchInventory();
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

  int _toInt(dynamic val) {
    if (val == null) return 0;
    return _toDouble(val).toInt();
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

  void _applyFilters() {
    final query = searchController.text.trim().toLowerCase();
    setState(() {
      filteredInventory = inventory.where((item) {
        final name = (item['medicine_name'] ?? '').toString().toLowerCase();
        final batch = (item['batch_no'] ?? '').toString().toLowerCase();
        final qty = _toDouble(item['quantity']);

        final matchesQuery =
            query.isEmpty || name.contains(query) || batch.contains(query);
        if (!matchesQuery) return false;

        switch (selectedFilter) {
          case 'In Stock':
            return qty > 5;
          case 'Low Stock':
            return qty > 0 && qty <= 5;
          case 'Out of Stock':
            return qty <= 0;
          default:
            return true;
        }
      }).toList();
    });
  }

  Future<void> fetchInventory({bool fromRefresh = false}) async {
    if (fromRefresh) {
      setState(() => isRefreshing = true);
    }

    try {
      final response = await ApiService.get('/inventory/${widget.ownerId}');
      if (response.statusCode == 200) {
        final parsedData = json.decode(response.body);
        if (parsedData['success'] == true && parsedData['data'] != null) {
          final List<dynamic> rawList = parsedData['data'];
          if (mounted) {
            setState(() {
              inventory =
                  rawList.map((item) => ItemMap.from(item as Map)).toList();
              isLoading = false;
              isRefreshing = false;
            });
            _applyFilters();
          }
          return;
        }
      }
    } catch (e) {
      debugPrint("Error fetching inventory: $e");
    }

    if (mounted) {
      setState(() {
        isLoading = false;
        isRefreshing = false;
      });
    }
  }

  void _showEditDialog(ItemMap item) {
    final TextEditingController tpsController = TextEditingController(
      text: item['tablets_per_strip']?.toString() ?? '1',
    );
    final medName = item['medicine_name']?.toString() ?? 'Unknown';

    showGeneralDialog(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Edit Pack Size',
      barrierColor: Colors.black54,
      transitionDuration: const Duration(milliseconds: 260),
      pageBuilder: (context, anim1, anim2) => const SizedBox.shrink(),
      transitionBuilder: (context, animation, secondaryAnimation, child) {
        final curved = CurvedAnimation(
          parent: animation,
          curve: Curves.easeOutBack,
        );
        return ScaleTransition(
          scale: curved,
          child: FadeTransition(
            opacity: animation,
            child: StatefulBuilder(
              builder: (dialogContext, setDialogState) {
                return AlertDialog(
                  backgroundColor: Colors.white,
                  surfaceTintColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(24),
                  ),
                  contentPadding: const EdgeInsets.fromLTRB(22, 22, 22, 18),
                  content: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: const Color(0xFF0D9488).withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: const Icon(
                              Icons.medication_rounded,
                              color: Color(0xFF0D9488),
                              size: 24,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'Edit Pack Size',
                                  style: TextStyle(
                                    fontSize: 18,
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
                      const SizedBox(height: 18),
                      TextField(
                        controller: tpsController,
                        keyboardType: TextInputType.number,
                        decoration: InputDecoration(
                          labelText: 'Tablets per Pack (1 पत्ते में गोलियां)',
                          filled: true,
                          fillColor: const Color(0xFFF8FAFC),
                          prefixIcon: const Icon(
                            Icons.grid_view_rounded,
                            color: Color(0xFFEA580C),
                          ),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                          focusedBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(14),
                            borderSide: const BorderSide(
                              color: Color(0xFF0D9488),
                              width: 1.8,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      // Quick Preset Chips
                      Row(
                        children: [
                          Text(
                            'Quick set:',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: Colors.grey.shade600,
                            ),
                          ),
                          const SizedBox(width: 8),
                          ...['1', '10', '15'].map((val) {
                            final isSelected = tpsController.text.trim() == val;
                            return Padding(
                              padding: const EdgeInsets.only(right: 8),
                              child: InkWell(
                                onTap: () {
                                  setDialogState(() {
                                    tpsController.text = val;
                                  });
                                },
                                borderRadius: BorderRadius.circular(8),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 6,
                                  ),
                                  decoration: BoxDecoration(
                                    color: isSelected
                                        ? const Color(0xFF0D9488)
                                        : Colors.grey.shade100,
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: Text(
                                    '$val Tabs',
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w800,
                                      color: isSelected
                                          ? Colors.white
                                          : Colors.grey.shade700,
                                    ),
                                  ),
                                ),
                              ),
                            );
                          }),
                        ],
                      ),
                      const SizedBox(height: 22),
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
                              onPressed: () => Navigator.pop(dialogContext),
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
                                backgroundColor: const Color(0xFF0F766E),
                                foregroundColor: Colors.white,
                                elevation: 0,
                                padding: const EdgeInsets.symmetric(
                                  vertical: 12,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                              ),
                              onPressed: () async {
                                Navigator.pop(dialogContext);
                                setState(() => isRefreshing = true);
                                try {
                                  final response = await ApiService.put(
                                    '/inventory/quick-edit/${item['inventory_id']}',
                                    {'tablets_per_strip': tpsController.text},
                                  );
                                  if (!mounted) return;
                                  if (response.statusCode == 200) {
                                    _showSnack(
                                      'Pack Size Updated Successfully! ✅',
                                    );
                                    fetchInventory(fromRefresh: true);
                                  } else {
                                    _showSnack(
                                      'Failed to update pack size',
                                      isError: true,
                                    );
                                    setState(() => isRefreshing = false);
                                  }
                                } catch (e) {
                                  if (mounted) {
                                    _showSnack(
                                      'Error updating pack size!',
                                      isError: true,
                                    );
                                    setState(() => isRefreshing = false);
                                  }
                                }
                              },
                              child: const Text(
                                'Save',
                                style: TextStyle(fontWeight: FontWeight.w800),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        );
      },
    );
  }

  Widget _buildInfoChip(IconData icon, String text, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.09),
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
          children: List.generate(
            6,
            (_) => Container(
              height: 105,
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
    final int outOfStockCount =
        inventory.where((item) => _toDouble(item['quantity']) <= 0).length;

    return Scaffold(
      backgroundColor: const Color(0xFFF1F5F9),
      appBar: AppBar(
        elevation: 0,
        backgroundColor: const Color(0xFF0F766E),
        foregroundColor: Colors.white,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'My Inventory',
              style: TextStyle(fontWeight: FontWeight.w800, fontSize: 18.5),
            ),
            Text(
              '${inventory.length} Total Items  •  $outOfStockCount Out of Stock',
              style: const TextStyle(fontSize: 11.5, color: Colors.white70),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Refresh Inventory',
            onPressed:
                isRefreshing ? null : () => fetchInventory(fromRefresh: true),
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
          // 1. Search Bar & Filter Pills
          Container(
            color: const Color(0xFF0F766E),
            padding: const EdgeInsets.fromLTRB(14, 4, 14, 14),
            child: Column(
              children: [
                Container(
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: TextField(
                    controller: searchController,
                    onChanged: (_) => _applyFilters(),
                    decoration: InputDecoration(
                      hintText: 'Search medicine name or batch...',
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
                                _applyFilters();
                              },
                            )
                          : null,
                      border: InputBorder.none,
                      contentPadding: const EdgeInsets.symmetric(vertical: 14),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      'All',
                      'In Stock',
                      'Low Stock',
                      'Out of Stock',
                    ].map((filter) {
                      final bool isSelected = selectedFilter == filter;
                      return Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: InkWell(
                          onTap: () {
                            selectedFilter = filter;
                            _applyFilters();
                          },
                          borderRadius: BorderRadius.circular(20),
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 200),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 6,
                            ),
                            decoration: BoxDecoration(
                              color: isSelected
                                  ? Colors.white
                                  : Colors.white.withValues(alpha: 0.16),
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: Text(
                              filter,
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w800,
                                color: isSelected
                                    ? const Color(0xFF0F766E)
                                    : Colors.white,
                              ),
                            ),
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                ),
              ],
            ),
          ),

          // 2. Inventory List
          Expanded(
            child: isLoading
                ? _buildSkeletonLoader()
                : RefreshIndicator(
                    color: const Color(0xFF0F766E),
                    onRefresh: () => fetchInventory(fromRefresh: true),
                    child: filteredInventory.isEmpty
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
                                      Icons.inventory_2_outlined,
                                      size: 56,
                                      color: Colors.grey.shade300,
                                    ),
                                    const SizedBox(height: 12),
                                    Text(
                                      inventory.isEmpty
                                          ? 'No inventory found.'
                                          : 'No medicines match your filter.',
                                      style: TextStyle(
                                        fontSize: 15.5,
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
                            itemCount: filteredInventory.length,
                            itemBuilder: (context, index) {
                              final item = filteredInventory[index];

                              double qty = _toDouble(item['quantity']);
                              double mrp = _toDouble(item['mrp']);
                              int tps = _toInt(item['tablets_per_strip']);
                              if (tps <= 0) tps = 1;

                              final bool isOut = qty <= 0;
                              final bool isLow = qty > 0 && qty <= 5;
                              final Color statusColor = isOut
                                  ? const Color(0xFFDC2626)
                                  : isLow
                                      ? const Color(0xFFEA580C)
                                      : const Color(0xFF059669);
                              final String statusText = isOut
                                  ? 'OUT OF STOCK'
                                  : isLow
                                      ? 'LOW STOCK'
                                      : 'IN STOCK';

                              return _StaggeredEntrance(
                                delayMs: (index * 45).clamp(0, 320),
                                child: Container(
                                  margin: const EdgeInsets.only(bottom: 12),
                                  padding: const EdgeInsets.all(14),
                                  decoration: BoxDecoration(
                                    color: Colors.white,
                                    borderRadius: BorderRadius.circular(18),
                                    border: Border.all(
                                      color: isOut
                                          ? const Color(
                                              0xFFFCA5A5,
                                            ).withValues(alpha: 0.6)
                                          : Colors.grey.shade100,
                                    ),
                                    boxShadow: [
                                      BoxShadow(
                                        color: Colors.black.withValues(alpha: 0.03),
                                        blurRadius: 10,
                                        offset: const Offset(0, 4),
                                      ),
                                    ],
                                  ),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Container(
                                            width: 44,
                                            height: 44,
                                            decoration: BoxDecoration(
                                              color: statusColor.withValues(alpha: 
                                                0.1,
                                              ),
                                              borderRadius:
                                                  BorderRadius.circular(13),
                                            ),
                                            child: Icon(
                                              Icons.medication_rounded,
                                              color: statusColor,
                                              size: 24,
                                            ),
                                          ),
                                          const SizedBox(width: 12),
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: [
                                                Row(
                                                  children: [
                                                    Expanded(
                                                      child: Text(
                                                        item['medicine_name']
                                                                ?.toString() ??
                                                            'Unknown',
                                                        style: const TextStyle(
                                                          fontWeight:
                                                              FontWeight.w800,
                                                          fontSize: 15.5,
                                                          color: Color(
                                                            0xFF0F172A,
                                                          ),
                                                        ),
                                                        maxLines: 1,
                                                        overflow: TextOverflow
                                                            .ellipsis,
                                                      ),
                                                    ),
                                                    const SizedBox(width: 6),
                                                    Container(
                                                      padding:
                                                          const EdgeInsets.symmetric(
                                                            horizontal: 7,
                                                            vertical: 3,
                                                          ),
                                                      decoration: BoxDecoration(
                                                        color: statusColor
                                                            .withValues(alpha: 0.1),
                                                        borderRadius:
                                                            BorderRadius.circular(
                                                              7,
                                                            ),
                                                      ),
                                                      child: Text(
                                                        statusText,
                                                        style: TextStyle(
                                                          fontSize: 9.5,
                                                          fontWeight:
                                                              FontWeight.w900,
                                                          color: statusColor,
                                                          letterSpacing: 0.4,
                                                        ),
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                                const SizedBox(height: 6),
                                                Row(
                                                  children: [
                                                    Text(
                                                      '₹${mrp.toStringAsFixed(2)}',
                                                      style: const TextStyle(
                                                        fontWeight:
                                                            FontWeight.w900,
                                                        fontSize: 16,
                                                        color: Color(
                                                          0xFF0F172A,
                                                        ),
                                                      ),
                                                    ),
                                                    Text(
                                                      ' / pack',
                                                      style: TextStyle(
                                                        fontSize: 12,
                                                        color: Colors
                                                            .grey
                                                            .shade500,
                                                      ),
                                                    ),
                                                    const Spacer(),
                                                    Text(
                                                      'Stock: ${qty.toStringAsFixed(qty % 1 == 0 ? 0 : 2)} Packs',
                                                      style: TextStyle(
                                                        fontWeight:
                                                            FontWeight.w800,
                                                        fontSize: 13,
                                                        color: statusColor,
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                              ],
                                            ),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 12),
                                      Divider(
                                        height: 1,
                                        color: Colors.grey.shade100,
                                      ),
                                      const SizedBox(height: 10),
                                      Row(
                                        children: [
                                          Expanded(
                                            child: Wrap(
                                              spacing: 6,
                                              runSpacing: 6,
                                              children: [
                                                _buildInfoChip(
                                                  Icons.grid_view_rounded,
                                                  '$tps Tabs/Pack',
                                                  const Color(0xFF2563EB),
                                                ),
                                                _buildInfoChip(
                                                  Icons.tag_rounded,
                                                  'Batch: ${item['batch_no'] ?? 'N/A'}',
                                                  const Color(0xFF475569),
                                                ),
                                              ],
                                            ),
                                          ),
                                          const SizedBox(width: 8),
                                          _AnimatedPressButton(
                                            onTap: () => _showEditDialog(item),
                                            child: Container(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                    horizontal: 12,
                                                    vertical: 7,
                                                  ),
                                              decoration: BoxDecoration(
                                                color: const Color(0xFFECFDF5),
                                                borderRadius:
                                                    BorderRadius.circular(10),
                                                border: Border.all(
                                                  color: const Color(
                                                    0xFF0D9488,
                                                  ).withValues(alpha: 0.4),
                                                ),
                                              ),
                                              child: const Row(
                                                mainAxisSize: MainAxisSize.min,
                                                children: [
                                                  Icon(
                                                    Icons.edit_rounded,
                                                    color: Color(0xFF0F766E),
                                                    size: 15,
                                                  ),
                                                  SizedBox(width: 4),
                                                  Text(
                                                    'Edit Pack',
                                                    style: TextStyle(
                                                      color: Color(0xFF0F766E),
                                                      fontWeight:
                                                          FontWeight.w800,
                                                      fontSize: 12,
                                                    ),
                                                  ),
                                                ],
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
