import 'package:flutter/material.dart';
import 'dart:convert';
import 'package:barcode_scan2/barcode_scan2.dart';
import 'package:printing/printing.dart';
import 'services/api_service.dart';
import 'pdf_generator.dart';

typedef ItemMap = Map<String, dynamic>;

class BillingScreen extends StatefulWidget {
  final int ownerId;

  const BillingScreen({super.key, required this.ownerId});

  @override
  State<BillingScreen> createState() => _BillingScreenState();
}

class _BillingScreenState extends State<BillingScreen> {
  List<ItemMap> allInventory = [];
  List<ItemMap> filteredInventory = [];
  List<ItemMap> cart = [];

  bool isLoading = true;
  bool isGeneratingBill = false;
  bool showCustomerDetails = false;
  String shopName = 'MEDICAL STORE';

  final TextEditingController nameController = TextEditingController();
  final TextEditingController mobileController = TextEditingController();
  final TextEditingController searchController = TextEditingController();
  final TextEditingController discountController = TextEditingController();

  double _toDouble(dynamic val) {
    if (val == null) return 0.0;
    return double.tryParse(val.toString()) ?? 0.0;
  }

  int _toInt(dynamic val) {
    if (val == null) return 0;
    return _toDouble(val).toInt();
  }

  @override
  void initState() {
    super.initState();
    fetchShopDetails();
    fetchInventoryForSale();
  }

  @override
  void dispose() {
    nameController.dispose();
    mobileController.dispose();
    searchController.dispose();
    discountController.dispose();
    super.dispose();
  }

  void _showSnack(String message, {bool isError = false, bool isInfo = false}) {
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Row(
          children: [
            Icon(
              isError
                  ? Icons.error_outline_rounded
                  : isInfo
                      ? Icons.info_outline_rounded
                      : Icons.check_circle_rounded,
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
        backgroundColor: isError
            ? const Color(0xFFDC2626)
            : isInfo
                ? const Color(0xFF1E293B)
                : const Color(0xFF059669),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        margin: const EdgeInsets.all(14),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  Future<void> fetchShopDetails() async {
    try {
      final response = await ApiService.get('/owner-profile/${widget.ownerId}');
      if (response.statusCode == 200) {
        final parsed = json.decode(response.body);
        if (parsed != null && parsed['data'] != null && mounted) {
          setState(() {
            shopName =
                parsed['data']['shop_name']?.toString() ?? 'MEDICAL STORE';
          });
        }
      }
    } catch (e) {
      debugPrint('Error: $e');
    }
  }

  Future<void> fetchInventoryForSale() async {
    try {
      final response = await ApiService.get('/inventory/${widget.ownerId}');
      if (response.statusCode == 200) {
        final parsedData = json.decode(response.body);

        if (parsedData != null &&
            parsedData['success'] == true &&
            parsedData['data'] != null) {
          final List<dynamic> rawList = parsedData['data'];
          final List<ItemMap> safeList =
              rawList.map((item) => ItemMap.from(item as Map)).toList();

          if (mounted) {
            setState(() {
              allInventory = safeList
                  .where((item) => _toDouble(item['quantity']) > 0)
                  .toList();
              filteredInventory = List<ItemMap>.from(allInventory);
              isLoading = false;
            });
          }
          return;
        }
      }
    } catch (e) {
      debugPrint("Fetch Error: $e");
    }

    if (mounted) setState(() => isLoading = false);
  }

  void filterSearch(String query) {
    setState(() {
      if (query.trim().isEmpty) {
        filteredInventory = List<ItemMap>.from(allInventory);
      } else {
        filteredInventory = allInventory.where((item) {
          final nameMatch = (item['medicine_name'] ?? '')
              .toString()
              .toLowerCase()
              .contains(query.toLowerCase());
          final barcodeMatch = (item['barcode'] ?? '').toString() == query;
          return nameMatch || barcodeMatch;
        }).toList();
      }
    });
  }

  Future<void> scanBarcodeForSale() async {
    try {
      var result = await BarcodeScanner.scan();
      if (result.type == ResultType.Barcode && result.rawContent.isNotEmpty) {
        String barcodeScanRes = result.rawContent;
        searchController.text = barcodeScanRes;
        filterSearch(barcodeScanRes);
        processScannedBarcode(barcodeScanRes);
      }
    } catch (e) {
      if (mounted) _showSnack('Failed to open scanner', isError: true);
    }
  }

  void processScannedBarcode(String barcode) {
    try {
      final medicine = allInventory.firstWhere(
        (item) => (item['barcode'] ?? '').toString() == barcode,
      );
      addToCart(medicine);
      _showSnack('${medicine['medicine_name']} added to cart!');
      searchController.clear();
      filterSearch('');
    } catch (e) {
      _showSnack('Medicine not found in stock!', isError: true);
    }
  }

  void addToCart(ItemMap medicine) {
    setState(() {
      final index = cart.indexWhere(
        (item) => item['inventory_id'] == medicine['inventory_id'],
      );
      int tps = _toInt(medicine['tablets_per_strip']);
      if (tps <= 0) tps = 1;
      double stockQty = _toDouble(medicine['quantity']);

      if (index != -1) {
        int packs = _toInt(cart[index]['sell_packs']);
        int tabs = _toInt(cart[index]['sell_tablets']);

        if (packs + 1 + (tabs / tps) <= stockQty) {
          cart[index]['sell_packs'] = packs + 1;
        } else {
          _showSnack('Not enough stock!', isError: true);
        }
      } else {
        cart.add({
          'inventory_id': medicine['inventory_id'],
          'medicine_name': medicine['medicine_name']?.toString() ?? 'Unknown',
          'mrp': _toDouble(medicine['mrp']),
          'tablets_per_strip': tps,
          'expiry_date': medicine['expiry_date']?.toString() ?? '-',
          'sell_packs': 1,
          'sell_tablets': 0,
        });
      }
      searchController.clear();
      filterSearch('');
    });
  }

  double get totalAmount {
    double total = 0;
    for (var item in cart) {
      double mrp = _toDouble(item['mrp']);
      int tps = _toInt(item['tablets_per_strip']);
      if (tps <= 0) tps = 1;
      int packs = _toInt(item['sell_packs']);
      int tabs = _toInt(item['sell_tablets']);

      double pricePerTab = mrp / tps;
      total += (packs * mrp) + (tabs * pricePerTab);
    }
    return total;
  }

  Future<void> generateBill() async {
    if (cart.isEmpty) return;
    setState(() => isGeneratingBill = true);

    try {
      double discountPercent = double.tryParse(discountController.text) ?? 0.0;
      if (discountPercent < 0) discountPercent = 0.0;
      if (discountPercent > 100) discountPercent = 100.0;

      double discountVal = (totalAmount * discountPercent) / 100;
      double grandTotal = totalAmount - discountVal;

      List<ItemMap> formattedCart = cart.map((item) {
        int packs = _toInt(item['sell_packs']);
        int tabs = _toInt(item['sell_tablets']);
        int tps = _toInt(item['tablets_per_strip']);
        if (tps <= 0) tps = 1;

        double totalQty = packs + (tabs / tps);

        return {
          'inventory_id': item['inventory_id'],
          'medicine_name': item['medicine_name'],
          'mrp': _toDouble(item['mrp']),
          'expiry_date': item['expiry_date'],
          'sell_quantity': double.parse(totalQty.toStringAsFixed(3)),
          'packs': packs,
          'tabs': tabs,
        };
      }).toList();

      final response = await ApiService.post('/new-sale', {
        'owner_id': widget.ownerId,
        'customer_name': nameController.text,
        'customer_mobile': mobileController.text,
        'total_amount': grandTotal,
        'cart_items': formattedCart,
      });

      final data = json.decode(response.body);
      if (response.statusCode == 200) {
        String invoiceNo =
            data['invoice_no']?.toString() ??
            'INV-${DateTime.now().millisecondsSinceEpoch}';
        if (mounted) {
          _showSnack(data['message']?.toString() ?? 'Bill Generated!');
        }

        final pdfBytes = await PdfGenerator.generateInvoice(
          invoiceNo: invoiceNo,
          shopName: shopName,
          customerName: nameController.text,
          customerMobile: mobileController.text,
          cartItems: formattedCart,
          totalAmount: totalAmount,
          discountAmount: discountVal,
        );

        await Printing.layoutPdf(
          onLayout: (format) async => pdfBytes,
          name: '$invoiceNo.pdf',
        );

        if (mounted) Navigator.pop(context, true);
      } else {
        if (mounted) {
          _showSnack(
            data['error']?.toString() ?? 'Error generating bill',
            isError: true,
          );
        }
      }
    } catch (e) {
      if (mounted) _showSnack('Error: $e', isError: true);
    }
    if (mounted) setState(() => isGeneratingBill = false);
  }

  Widget _buildStepper({
    required String label,
    required int count,
    required Color bgColor,
    required Color accentColor,
    required VoidCallback onDecrement,
    required VoidCallback onIncrement,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 3),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: accentColor.withValues(alpha: 0.25)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          InkWell(
            onTap: onDecrement,
            borderRadius: BorderRadius.circular(8),
            child: Padding(
              padding: const EdgeInsets.all(6),
              child: Icon(Icons.remove_rounded, size: 17, color: accentColor),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6),
            child: Text(
              '$count $label',
              style: TextStyle(
                fontWeight: FontWeight.w800,
                fontSize: 12.5,
                color: accentColor,
              ),
            ),
          ),
          InkWell(
            onTap: onIncrement,
            borderRadius: BorderRadius.circular(8),
            child: Padding(
              padding: const EdgeInsets.all(6),
              child: Icon(Icons.add_rounded, size: 17, color: accentColor),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    double discountPercent = double.tryParse(discountController.text) ?? 0.0;
    if (discountPercent < 0) discountPercent = 0.0;
    if (discountPercent > 100) discountPercent = 100.0;

    double currentDiscountAmount = (totalAmount * discountPercent) / 100;
    double finalPayableAmount = totalAmount - currentDiscountAmount;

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
              'New Sale & Billing',
              style: TextStyle(fontWeight: FontWeight.w800, fontSize: 18),
            ),
            Text(
              shopName,
              style: const TextStyle(fontSize: 11.5, color: Colors.white70),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
        actions: [
          // Animated Cart Count Pill
          Container(
            margin: const EdgeInsets.only(right: 14, top: 10, bottom: 10),
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.18),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Row(
              children: [
                const Icon(
                  Icons.shopping_cart_rounded,
                  size: 17,
                  color: Colors.white,
                ),
                const SizedBox(width: 5),
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 220),
                  transitionBuilder: (child, anim) =>
                      ScaleTransition(scale: anim, child: child),
                  child: Text(
                    '${cart.length}',
                    key: ValueKey<int>(cart.length),
                    style: const TextStyle(
                      fontWeight: FontWeight.w900,
                      fontSize: 14,
                      color: Colors.white,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
      body: isLoading
          ? const Center(
              child: CircularProgressIndicator(color: Color(0xFF0F766E)),
            )
          : Column(
              children: [
                // 1. Floating Search & Barcode Bar
                Container(
                  color: const Color(0xFF0F766E),
                  padding: const EdgeInsets.fromLTRB(14, 4, 14, 14),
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
                            onChanged: filterSearch,
                            decoration: InputDecoration(
                              hintText: 'Search medicine or scan barcode...',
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
                              filterSearch('');
                            },
                          ),
                        Padding(
                          padding: const EdgeInsets.all(5),
                          child: InkWell(
                            onTap: scanBarcodeForSale,
                            borderRadius: BorderRadius.circular(12),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 9,
                              ),
                              decoration: BoxDecoration(
                                gradient: const LinearGradient(
                                  colors: [
                                    Color(0xFF0F766E),
                                    Color(0xFF14B8A6),
                                  ],
                                ),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: const Row(
                                children: [
                                  Icon(
                                    Icons.qr_code_scanner_rounded,
                                    color: Colors.white,
                                    size: 18,
                                  ),
                                  SizedBox(width: 5),
                                  Text(
                                    'Scan',
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontWeight: FontWeight.w700,
                                      fontSize: 12.5,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),

                // 2. Inventory Search Results List
                Expanded(
                  flex: 2,
                  child: filteredInventory.isEmpty
                      ? Center(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.medication_outlined,
                                size: 40,
                                color: Colors.grey.shade300,
                              ),
                              const SizedBox(height: 6),
                              Text(
                                'No medicines found in stock',
                                style: TextStyle(
                                  color: Colors.grey.shade500,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        )
                      : ListView.builder(
                          physics: const BouncingScrollPhysics(),
                          padding: const EdgeInsets.fromLTRB(12, 10, 12, 8),
                          itemCount: filteredInventory.length,
                          itemBuilder: (context, index) {
                            final med = filteredInventory[index];
                            final double displayStock = _toDouble(
                              med['quantity'],
                            );
                            final double displayMrp = _toDouble(med['mrp']);
                            final bool isLowStock = displayStock <= 5;

                            return Container(
                              margin: const EdgeInsets.only(bottom: 8),
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(16),
                                border: Border.all(color: Colors.grey.shade100),
                                boxShadow: [
                                  BoxShadow(
                                    color: Colors.black.withValues(alpha: 0.025),
                                    blurRadius: 8,
                                    offset: const Offset(0, 3),
                                  ),
                                ],
                              ),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                  vertical: 10,
                                ),
                                child: Row(
                                  children: [
                                    Container(
                                      width: 40,
                                      height: 40,
                                      decoration: BoxDecoration(
                                        color: const Color(
                                          0xFF0D9488,
                                        ).withValues(alpha: 0.1),
                                        borderRadius: BorderRadius.circular(12),
                                      ),
                                      child: const Icon(
                                        Icons.medication_rounded,
                                        color: Color(0xFF0D9488),
                                        size: 22,
                                      ),
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            med['medicine_name']?.toString() ??
                                                'Unknown',
                                            style: const TextStyle(
                                              fontWeight: FontWeight.w800,
                                              fontSize: 14.5,
                                              color: Color(0xFF0F172A),
                                            ),
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                          const SizedBox(height: 4),
                                          Row(
                                            children: [
                                              Container(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                      horizontal: 7,
                                                      vertical: 2,
                                                    ),
                                                decoration: BoxDecoration(
                                                  color: isLowStock
                                                      ? const Color(0xFFFFF7ED)
                                                      : const Color(0xFFECFDF5),
                                                  borderRadius:
                                                      BorderRadius.circular(6),
                                                ),
                                                child: Text(
                                                  'Stock: ${displayStock.toStringAsFixed(displayStock % 1 == 0 ? 0 : 1)}',
                                                  style: TextStyle(
                                                    fontSize: 11,
                                                    fontWeight: FontWeight.w700,
                                                    color: isLowStock
                                                        ? const Color(
                                                            0xFFEA580C,
                                                          )
                                                        : const Color(
                                                            0xFF059669,
                                                          ),
                                                  ),
                                                ),
                                              ),
                                              const SizedBox(width: 8),
                                              Text(
                                                '₹${displayMrp.toStringAsFixed(2)}',
                                                style: const TextStyle(
                                                  fontWeight: FontWeight.w800,
                                                  fontSize: 13.5,
                                                  color: Color(0xFF1E293B),
                                                ),
                                              ),
                                            ],
                                          ),
                                        ],
                                      ),
                                    ),
                                    _AnimatedPressButton(
                                      onTap: () => addToCart(med),
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 14,
                                          vertical: 8,
                                        ),
                                        decoration: BoxDecoration(
                                          color: const Color(0xFFECFDF5),
                                          borderRadius: BorderRadius.circular(
                                            10,
                                          ),
                                          border: Border.all(
                                            color: const Color(
                                              0xFF0D9488,
                                            ).withValues(alpha: 0.4),
                                          ),
                                        ),
                                        child: const Text(
                                          'ADD +',
                                          style: TextStyle(
                                            color: Color(0xFF0F766E),
                                            fontWeight: FontWeight.w900,
                                            fontSize: 12.5,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
                ),

                // 3. CART SECTION
                Expanded(
                  flex: 4,
                  child: Container(
                    decoration: BoxDecoration(
                      color: const Color(0xFFF8FAFC),
                      borderRadius: const BorderRadius.vertical(
                        top: Radius.circular(24),
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.08),
                          blurRadius: 16,
                          offset: const Offset(0, -4),
                        ),
                      ],
                    ),
                    child: Column(
                      children: [
                        // Cart Header Bar
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 12, 12, 6),
                          child: Row(
                            children: [
                              const Icon(
                                Icons.receipt_long_rounded,
                                color: Color(0xFF0F766E),
                                size: 20,
                              ),
                              const SizedBox(width: 8),
                              Text(
                                'Current Bill (${cart.length})',
                                style: const TextStyle(
                                  fontSize: 15.5,
                                  fontWeight: FontWeight.w800,
                                  color: Color(0xFF0F172A),
                                ),
                              ),
                              const Spacer(),
                              InkWell(
                                onTap: () => setState(
                                  () => showCustomerDetails =
                                      !showCustomerDetails,
                                ),
                                borderRadius: BorderRadius.circular(10),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 5,
                                  ),
                                  decoration: BoxDecoration(
                                    color: showCustomerDetails
                                        ? const Color(
                                            0xFF0F766E,
                                          ).withValues(alpha: 0.12)
                                        : Colors.grey.shade200,
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  child: Row(
                                    children: [
                                      Icon(
                                        Icons.person_outline_rounded,
                                        size: 15,
                                        color: showCustomerDetails
                                            ? const Color(0xFF0F766E)
                                            : Colors.grey.shade700,
                                      ),
                                      const SizedBox(width: 4),
                                      Text(
                                        'Customer & %',
                                        style: TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w700,
                                          color: showCustomerDetails
                                              ? const Color(0xFF0F766E)
                                              : Colors.grey.shade700,
                                        ),
                                      ),
                                      Icon(
                                        showCustomerDetails
                                            ? Icons.keyboard_arrow_up_rounded
                                            : Icons.keyboard_arrow_down_rounded,
                                        size: 16,
                                        color: showCustomerDetails
                                            ? const Color(0xFF0F766E)
                                            : Colors.grey.shade700,
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),

                        // Collapsible Customer & Discount Panel
                        AnimatedCrossFade(
                          duration: const Duration(milliseconds: 240),
                          crossFadeState: showCustomerDetails
                              ? CrossFadeState.showFirst
                              : CrossFadeState.showSecond,
                          secondChild: const SizedBox.shrink(),
                          firstChild: Container(
                            margin: const EdgeInsets.fromLTRB(14, 4, 14, 8),
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(color: Colors.grey.shade200),
                            ),
                            child: Column(
                              children: [
                                Row(
                                  children: [
                                    Expanded(
                                      child: TextField(
                                        controller: nameController,
                                        decoration: InputDecoration(
                                          labelText: 'Customer Name',
                                          isDense: true,
                                          filled: true,
                                          fillColor: const Color(0xFFF8FAFC),
                                          border: OutlineInputBorder(
                                            borderRadius: BorderRadius.circular(
                                              10,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: TextField(
                                        controller: mobileController,
                                        keyboardType: TextInputType.phone,
                                        decoration: InputDecoration(
                                          labelText: 'Mobile No.',
                                          isDense: true,
                                          filled: true,
                                          fillColor: const Color(0xFFF8FAFC),
                                          border: OutlineInputBorder(
                                            borderRadius: BorderRadius.circular(
                                              10,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 8),
                                Row(
                                  children: [
                                    Expanded(
                                      flex: 2,
                                      child: TextField(
                                        controller: discountController,
                                        keyboardType: TextInputType.number,
                                        onChanged: (_) => setState(() {}),
                                        decoration: InputDecoration(
                                          labelText: 'Discount (%)',
                                          suffixText: '%',
                                          isDense: true,
                                          filled: true,
                                          fillColor: const Color(0xFFFFF7ED),
                                          border: OutlineInputBorder(
                                            borderRadius: BorderRadius.circular(
                                              10,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      flex: 3,
                                      child: Row(
                                        mainAxisAlignment:
                                            MainAxisAlignment.spaceEvenly,
                                        children: ['5', '10', '15'].map((pct) {
                                          final isSelected =
                                              discountController.text.trim() ==
                                              pct;
                                          return InkWell(
                                            onTap: () {
                                              setState(() {
                                                discountController.text =
                                                    isSelected ? '' : pct;
                                              });
                                            },
                                            borderRadius: BorderRadius.circular(
                                              8,
                                            ),
                                            child: Container(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                    horizontal: 10,
                                                    vertical: 7,
                                                  ),
                                              decoration: BoxDecoration(
                                                color: isSelected
                                                    ? const Color(0xFF0F766E)
                                                    : Colors.grey.shade100,
                                                borderRadius:
                                                    BorderRadius.circular(8),
                                              ),
                                              child: Text(
                                                '$pct%',
                                                style: TextStyle(
                                                  fontSize: 12,
                                                  fontWeight: FontWeight.w800,
                                                  color: isSelected
                                                      ? Colors.white
                                                      : Colors.grey.shade700,
                                                ),
                                              ),
                                            ),
                                          );
                                        }).toList(),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ),

                        // Cart Items List
                        Expanded(
                          child: cart.isEmpty
                              ? Center(
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(
                                        Icons.shopping_cart_outlined,
                                        size: 46,
                                        color: Colors.grey.shade300,
                                      ),
                                      const SizedBox(height: 8),
                                      Text(
                                        'Your cart is empty',
                                        style: TextStyle(
                                          fontWeight: FontWeight.w700,
                                          color: Colors.grey.shade500,
                                        ),
                                      ),
                                      Text(
                                        'Tap ADD + or scan a barcode above',
                                        style: TextStyle(
                                          fontSize: 12,
                                          color: Colors.grey.shade400,
                                        ),
                                      ),
                                    ],
                                  ),
                                )
                              : ListView.builder(
                                  physics: const BouncingScrollPhysics(),
                                  padding: const EdgeInsets.fromLTRB(
                                    12,
                                    4,
                                    12,
                                    10,
                                  ),
                                  itemCount: cart.length,
                                  itemBuilder: (context, index) {
                                    final item = cart[index];
                                    int packs = _toInt(item['sell_packs']);
                                    int tabs = _toInt(item['sell_tablets']);
                                    int tps = _toInt(item['tablets_per_strip']);
                                    if (tps <= 0) tps = 1;
                                    double mrp = _toDouble(item['mrp']);

                                    double pricePerTab = mrp / tps;
                                    double itemTotal =
                                        (packs * mrp) + (tabs * pricePerTab);

                                    return Container(
                                      margin: const EdgeInsets.only(bottom: 10),
                                      padding: const EdgeInsets.all(12),
                                      decoration: BoxDecoration(
                                        color: Colors.white,
                                        borderRadius: BorderRadius.circular(16),
                                        border: Border.all(
                                          color: Colors.grey.shade100,
                                        ),
                                        boxShadow: [
                                          BoxShadow(
                                            color: Colors.black.withValues(alpha: 
                                              0.03,
                                            ),
                                            blurRadius: 8,
                                            offset: const Offset(0, 3),
                                          ),
                                        ],
                                      ),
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
                                                      '',
                                                  style: const TextStyle(
                                                    fontWeight: FontWeight.w800,
                                                    fontSize: 15,
                                                    color: Color(0xFF0F172A),
                                                  ),
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                ),
                                              ),
                                              Text(
                                                '₹${itemTotal.toStringAsFixed(2)}',
                                                style: const TextStyle(
                                                  fontWeight: FontWeight.w900,
                                                  fontSize: 15.5,
                                                  color: Color(0xFF1D4ED8),
                                                ),
                                              ),
                                              const SizedBox(width: 8),
                                              InkWell(
                                                onTap: () => setState(
                                                  () => cart.removeAt(index),
                                                ),
                                                borderRadius:
                                                    BorderRadius.circular(8),
                                                child: Padding(
                                                  padding: const EdgeInsets.all(
                                                    4,
                                                  ),
                                                  child: Icon(
                                                    Icons
                                                        .delete_outline_rounded,
                                                    color: Colors.red.shade400,
                                                    size: 20,
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ),
                                          Text(
                                            'MRP: ₹$mrp / pack  •  1 Pack = $tps tabs',
                                            style: TextStyle(
                                              color: Colors.grey.shade500,
                                              fontSize: 11.5,
                                            ),
                                          ),
                                          const SizedBox(height: 10),
                                          Row(
                                            mainAxisAlignment:
                                                MainAxisAlignment.spaceBetween,
                                            children: [
                                              // PACKS STEPPER
                                              _buildStepper(
                                                label: 'Packs',
                                                count: packs,
                                                bgColor: const Color(
                                                  0xFFECFDF5,
                                                ),
                                                accentColor: const Color(
                                                  0xFF0F766E,
                                                ),
                                                onDecrement: () {
                                                  setState(() {
                                                    if (packs > 0) {
                                                      item['sell_packs'] =
                                                          packs - 1;
                                                    }
                                                  });
                                                },
                                                onIncrement: () {
                                                  final invItem =
                                                      allInventory.firstWhere(
                                                        (inv) =>
                                                            inv['inventory_id'] ==
                                                            item['inventory_id'],
                                                      );
                                                  double stockQty = _toDouble(
                                                    invItem['quantity'],
                                                  );
                                                  if ((packs + 1) +
                                                          (tabs / tps) <=
                                                      stockQty) {
                                                    setState(
                                                      () => item['sell_packs'] =
                                                          packs + 1,
                                                    );
                                                  } else {
                                                    _showSnack(
                                                      'Not enough stock!',
                                                      isError: true,
                                                    );
                                                  }
                                                },
                                              ),

                                              // TABLETS STEPPER
                                              _buildStepper(
                                                label: 'Tabs',
                                                count: tabs,
                                                bgColor: const Color(
                                                  0xFFFFF7ED,
                                                ),
                                                accentColor: const Color(
                                                  0xFFEA580C,
                                                ),
                                                onDecrement: () {
                                                  setState(() {
                                                    if (tabs > 0) {
                                                      item['sell_tablets'] =
                                                          tabs - 1;
                                                    } else if (packs > 0) {
                                                      item['sell_packs'] =
                                                          packs - 1;
                                                      item['sell_tablets'] =
                                                          tps - 1;
                                                    }
                                                  });
                                                },
                                                onIncrement: () {
                                                  final invItem =
                                                      allInventory.firstWhere(
                                                        (inv) =>
                                                            inv['inventory_id'] ==
                                                            item['inventory_id'],
                                                      );
                                                  double stockQty = _toDouble(
                                                    invItem['quantity'],
                                                  );

                                                  if (tabs + 1 >= tps) {
                                                    if ((packs + 1) <=
                                                        stockQty) {
                                                      setState(() {
                                                        item['sell_packs'] =
                                                            packs + 1;
                                                        item['sell_tablets'] =
                                                            0;
                                                      });
                                                    } else {
                                                      _showSnack(
                                                        'Not enough stock!',
                                                        isError: true,
                                                      );
                                                    }
                                                  } else {
                                                    if (packs +
                                                            ((tabs + 1) /
                                                                tps) <=
                                                        stockQty) {
                                                      setState(
                                                        () =>
                                                            item['sell_tablets'] =
                                                                tabs + 1,
                                                      );
                                                    } else {
                                                      _showSnack(
                                                        'Not enough stock!',
                                                        isError: true,
                                                      );
                                                    }
                                                  }
                                                },
                                              ),
                                            ],
                                          ),
                                        ],
                                      ),
                                    );
                                  },
                                ),
                        ),

                        // Sticky Checkout Footer
                        Container(
                          padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            border: Border(
                              top: BorderSide(color: Colors.grey.shade200),
                            ),
                          ),
                          child: SafeArea(
                            top: false,
                            child: Row(
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      if (currentDiscountAmount > 0)
                                        Container(
                                          margin: const EdgeInsets.only(
                                            bottom: 3,
                                          ),
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 7,
                                            vertical: 2,
                                          ),
                                          decoration: BoxDecoration(
                                            color: const Color(0xFFECFDF5),
                                            borderRadius: BorderRadius.circular(
                                              6,
                                            ),
                                          ),
                                          child: Text(
                                            'Saved ₹${currentDiscountAmount.toStringAsFixed(2)} (${discountPercent.toStringAsFixed(0)}% OFF)',
                                            style: const TextStyle(
                                              fontSize: 11,
                                              color: Color(0xFF059669),
                                              fontWeight: FontWeight.w800,
                                            ),
                                          ),
                                        ),
                                      Text(
                                        '₹${finalPayableAmount.toStringAsFixed(2)}',
                                        style: const TextStyle(
                                          fontSize: 22,
                                          fontWeight: FontWeight.w900,
                                          color: Color(0xFF0F172A),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 12),
                                _AnimatedPressButton(
                                  onTap: (cart.isEmpty || isGeneratingBill)
                                      ? () {}
                                      : generateBill,
                                  child: Container(
                                    height: 50,
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 22,
                                    ),
                                    decoration: BoxDecoration(
                                      borderRadius: BorderRadius.circular(14),
                                      gradient: LinearGradient(
                                        colors:
                                            (cart.isEmpty || isGeneratingBill)
                                                ? [
                                                    Colors.grey.shade300,
                                                    Colors.grey.shade400,
                                                  ]
                                                : [
                                                    const Color(0xFF0F766E),
                                                    const Color(0xFF0D9488),
                                                  ],
                                      ),
                                      boxShadow: [
                                        if (cart.isNotEmpty &&
                                            !isGeneratingBill)
                                          BoxShadow(
                                            color: const Color(
                                              0xFF0D9488,
                                            ).withValues(alpha: 0.35),
                                            blurRadius: 12,
                                            offset: const Offset(0, 4),
                                          ),
                                      ],
                                    ),
                                    child: Center(
                                      child: isGeneratingBill
                                          ? const SizedBox(
                                              width: 22,
                                              height: 22,
                                              child: CircularProgressIndicator(
                                                color: Colors.white,
                                                strokeWidth: 2.5,
                                              ),
                                            )
                                          : const Row(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                Icon(
                                                  Icons.print_rounded,
                                                  color: Colors.white,
                                                  size: 19,
                                                ),
                                                SizedBox(width: 8),
                                                Text(
                                                  'Generate Bill',
                                                  style: TextStyle(
                                                    color: Colors.white,
                                                    fontSize: 15,
                                                    fontWeight: FontWeight.w800,
                                                  ),
                                                ),
                                              ],
                                            ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
    );
  }
}

// Smooth Press-Scale Micro-Interaction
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
