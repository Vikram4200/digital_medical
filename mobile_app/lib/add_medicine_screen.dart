import 'package:flutter/material.dart';
import 'dart:convert';
import 'package:barcode_scan2/barcode_scan2.dart';
import 'services/api_service.dart';

class AddMedicineScreen extends StatefulWidget {
  final int ownerId;
  const AddMedicineScreen({super.key, required this.ownerId});

  @override
  State<AddMedicineScreen> createState() => _AddMedicineScreenState();
}

class _AddMedicineScreenState extends State<AddMedicineScreen> {
  final TextEditingController barcodeController = TextEditingController();
  final TextEditingController batchController = TextEditingController();
  final TextEditingController qtyController = TextEditingController();
  final TextEditingController mrpController = TextEditingController();
  final TextEditingController expiryController = TextEditingController();
  final TextEditingController tabsPerPackController = TextEditingController(
    text: '1',
  );

  TextEditingController? nameController;
  int? selectedInventoryId;

  // Purani dawa ka data yaad rakhne ke liye variables
  String? originalBatch;
  String? originalMrp;
  String? originalExpiry;

  bool isLoading = false;
  List existingInventory = [];

  @override
  void initState() {
    super.initState();
    fetchInventory();
    qtyController.addListener(_onFormChanged);
    mrpController.addListener(_onFormChanged);
    batchController.addListener(_onFormChanged);
    expiryController.addListener(_onFormChanged);
  }

  void _onFormChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    barcodeController.dispose();
    batchController.dispose();
    qtyController.dispose();
    mrpController.dispose();
    expiryController.dispose();
    tabsPerPackController.dispose();
    super.dispose();
  }

  bool get _isCreatingNewBatchFromExisting {
    if (originalBatch == null) return false;
    return batchController.text.trim() != originalBatch ||
        mrpController.text.trim() != originalMrp ||
        expiryController.text.trim() != originalExpiry;
  }

  double get _liveTotalValue {
    final qty = double.tryParse(qtyController.text.trim()) ?? 0.0;
    final mrp = double.tryParse(mrpController.text.trim()) ?? 0.0;
    return qty * mrp;
  }

  Future<void> fetchInventory() async {
    try {
      final response = await ApiService.get('/inventory/${widget.ownerId}');
      if (response.statusCode == 200) {
        final parsedData = json.decode(response.body);
        if (parsedData['success'] == true && parsedData['data'] != null) {
          if (mounted) {
            setState(() {
              existingInventory = List.from(parsedData['data']);
            });
          }
        }
      }
    } catch (e) {
      debugPrint("Error fetching inventory: $e");
    }
  }

  void _fillExistingData(Map med) {
    setState(() {
      selectedInventoryId = med['inventory_id'];
      nameController?.text = med['medicine_name']?.toString() ?? '';
      batchController.text = med['batch_no']?.toString() ?? '';
      mrpController.text = med['mrp']?.toString() ?? '';
      expiryController.text = med['expiry_date']?.toString() ?? '';
      barcodeController.text = med['barcode']?.toString() ?? '';
      tabsPerPackController.text = med['tablets_per_strip']?.toString() ?? '1';

      originalBatch = batchController.text.trim();
      originalMrp = mrpController.text.trim();
      originalExpiry = expiryController.text.trim();
    });
  }

  void _clearSelection() {
    setState(() {
      selectedInventoryId = null;
      originalBatch = null;
      originalMrp = null;
      originalExpiry = null;
      barcodeController.clear();
      nameController?.clear();
      batchController.clear();
      qtyController.clear();
      mrpController.clear();
      expiryController.clear();
      tabsPerPackController.text = '1';
    });
  }

  void _showSnack(String message, {bool isError = false}) {
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Row(
          children: [
            Icon(
              isError
                  ? Icons.error_outline_rounded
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
        backgroundColor:
            isError ? const Color(0xFFDC2626) : const Color(0xFF059669),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        margin: const EdgeInsets.all(16),
      ),
    );
  }

  Future<void> scanBarcode() async {
    try {
      var result = await BarcodeScanner.scan();
      if (result.type == ResultType.Barcode && result.rawContent.isNotEmpty) {
        barcodeController.text = result.rawContent;
        final existingMed = existingInventory
            .where((med) => med['barcode']?.toString() == result.rawContent)
            .toList();
        if (existingMed.isNotEmpty) {
          _fillExistingData(existingMed.first as Map);
          _showSnack('Existing medicine found & auto-filled!');
        } else {
          _showSnack('Barcode scanned: ${result.rawContent}');
        }
      }
    } catch (e) {
      if (mounted) _showSnack('Failed to get barcode.', isError: true);
    }
  }

  Future<void> saveMedicine() async {
    if (nameController?.text.trim().isEmpty ?? true) {
      _showSnack('Medicine Name is required!', isError: true);
      return;
    }
    if (qtyController.text.isEmpty || mrpController.text.isEmpty) {
      _showSnack('Quantity and MRP are required!', isError: true);
      return;
    }

    setState(() => isLoading = true);

    try {
      int finalTps = int.tryParse(tabsPerPackController.text.trim()) ?? 1;
      if (finalTps <= 0) finalTps = 1;

      if (originalBatch != null) {
        if (batchController.text.trim() != originalBatch ||
            mrpController.text.trim() != originalMrp ||
            expiryController.text.trim() != originalExpiry) {
          selectedInventoryId = null;
        }
      }

      final requestBody = {
        'owner_id': widget.ownerId,
        'inventory_id': selectedInventoryId,
        'barcode': barcodeController.text.trim(),
        'medicine_name': nameController!.text.trim(),
        'batch_no': batchController.text.trim(),
        'quantity': double.tryParse(qtyController.text.trim()) ?? 0.0,
        'mrp': double.tryParse(mrpController.text.trim()) ?? 0.0,
        'expiry_date': expiryController.text.trim(),
        'tablets_per_strip': finalTps,
      };

      debugPrint("📤 Sending to Backend: ${json.encode(requestBody)}");

      final response = await ApiService.post('/add-medicine', requestBody);

      final data = json.decode(response.body);
      if (!mounted) return;
      if (response.statusCode == 200) {
        _showSnack(data['message'] ?? 'Saved to inventory!');
        Navigator.pop(context, true);
      } else {
        _showSnack(data['error'] ?? 'Error saving medicine', isError: true);
      }
    } catch (e) {
      if (mounted) _showSnack('Error: $e', isError: true);
    }

    if (mounted) setState(() => isLoading = false);
  }

  InputDecoration _modernInputDecoration({
    required String label,
    String? hint,
    IconData? prefixIcon,
    Color iconColor = const Color(0xFF0D9488),
    Color? fillColor,
    Widget? suffixIcon,
  }) {
    return InputDecoration(
      labelText: label,
      hintText: hint,
      labelStyle: TextStyle(
        color: Colors.grey.shade700,
        fontWeight: FontWeight.w500,
        fontSize: 14,
      ),
      hintStyle: TextStyle(color: Colors.grey.shade400, fontSize: 13.5),
      filled: true,
      fillColor: fillColor ?? const Color(0xFFF8FAFC),
      prefixIcon: prefixIcon != null
          ? Icon(prefixIcon, color: iconColor, size: 20)
          : null,
      suffixIcon: suffixIcon,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: Colors.grey.shade200),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: Colors.grey.shade200),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: Color(0xFF0D9488), width: 1.8),
      ),
    );
  }

  Widget _buildSectionCard({
    required String title,
    required IconData icon,
    required Color accentColor,
    required int delayMs,
    required List<Widget> children,
  }) {
    return _StaggeredEntrance(
      delayMs: delayMs,
      child: Container(
        margin: const EdgeInsets.only(bottom: 16),
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: Colors.grey.shade100),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.035),
              blurRadius: 14,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: accentColor.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(icon, color: accentColor, size: 18),
                ),
                const SizedBox(width: 10),
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: Color(0xFF0F172A),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            ...children,
          ],
        ),
      ),
    );
  }

  Widget _buildModeStatusBanner() {
    final bool hasSelected =
        selectedInventoryId != null || originalBatch != null;
    if (!hasSelected) return const SizedBox.shrink();

    final bool isNewBatch = _isCreatingNewBatchFromExisting;
    final Color bgColor =
        isNewBatch ? const Color(0xFFFFF7ED) : const Color(0xFFECFDF5);
    final Color borderColor =
        isNewBatch ? const Color(0xFFFED7AA) : const Color(0xFFA7F3D0);
    final Color textColor =
        isNewBatch ? const Color(0xFFC2410C) : const Color(0xFF047857);

    return AnimatedContainer(
      duration: const Duration(milliseconds: 280),
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: borderColor),
      ),
      child: Row(
        children: [
          Icon(
            isNewBatch ? Icons.add_box_rounded : Icons.sync_rounded,
            color: textColor,
            size: 22,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  isNewBatch ? 'New Batch Detected' : 'Updating Existing Stock',
                  style: TextStyle(
                    color: textColor,
                    fontWeight: FontWeight.w800,
                    fontSize: 13.5,
                  ),
                ),
                Text(
                  isNewBatch
                      ? 'Batch/MRP/Expiry changed — will save as a separate entry.'
                      : 'Quantity will be added to this existing medicine batch.',
                  style: TextStyle(
                    color: textColor.withValues(alpha: 0.85),
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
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
              'Add / Update Stock',
              style: TextStyle(fontWeight: FontWeight.w800, fontSize: 18.5),
            ),
            Text(
              'Inventory Management',
              style: TextStyle(fontSize: 11.5, color: Colors.white70),
            ),
          ],
        ),
        actions: [
          TextButton.icon(
            onPressed: _clearSelection,
            icon: const Icon(
              Icons.restart_alt_rounded,
              color: Colors.white,
              size: 18,
            ),
            label: const Text(
              'Reset',
              style: TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: SingleChildScrollView(
              physics: const BouncingScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // 1. Quick Barcode Scanner Hero Banner
                  _StaggeredEntrance(
                    delayMs: 0,
                    child: _AnimatedPressCard(
                      onTap: scanBarcode,
                      child: Container(
                        margin: const EdgeInsets.only(bottom: 16),
                        padding: const EdgeInsets.all(18),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(20),
                          gradient: const LinearGradient(
                            colors: [
                              Color(0xFF0F766E),
                              Color(0xFF0D9488),
                              Color(0xFF14B8A6),
                            ],
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: const Color(0xFF0D9488).withValues(alpha: 0.32),
                              blurRadius: 16,
                              offset: const Offset(0, 8),
                            ),
                          ],
                        ),
                        child: Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: 0.2),
                                borderRadius: BorderRadius.circular(14),
                              ),
                              child: const Icon(
                                Icons.qr_code_scanner_rounded,
                                color: Colors.white,
                                size: 30,
                              ),
                            ),
                            const SizedBox(width: 14),
                            const Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Quick Barcode Scan',
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontSize: 16.5,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                  SizedBox(height: 3),
                                  Text(
                                    'Tap to scan & auto-fill existing medicine details',
                                    style: TextStyle(
                                      color: Colors.white70,
                                      fontSize: 12.5,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const Icon(
                              Icons.arrow_forward_ios_rounded,
                              color: Colors.white,
                              size: 16,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),

                  // Live Mode Banner
                  _buildModeStatusBanner(),

                  // 2. Product Identity Card
                  _buildSectionCard(
                    title: 'Product Details',
                    icon: Icons.medical_services_rounded,
                    accentColor: const Color(0xFF0D9488),
                    delayMs: 80,
                    children: [
                      TextField(
                        controller: barcodeController,
                        decoration: _modernInputDecoration(
                          label: 'Barcode (Optional)',
                          hint: 'Scan or enter barcode',
                          prefixIcon: Icons.qr_code_2_rounded,
                          suffixIcon: IconButton(
                            icon: const Icon(
                              Icons.qr_code_scanner_rounded,
                              color: Color(0xFF0D9488),
                            ),
                            onPressed: scanBarcode,
                          ),
                        ),
                      ),
                      const SizedBox(height: 14),
                      Autocomplete(
                        optionsBuilder: (TextEditingValue textEditingValue) {
                          final query = textEditingValue.text.toLowerCase();
                          return [
                            if (query.isNotEmpty)
                              for (final med in existingInventory)
                                if (med is Map &&
                                    (med['medicine_name'] ?? '')
                                        .toString()
                                        .toLowerCase()
                                        .contains(query))
                                  med,
                          ];
                        },
                        displayStringForOption: (Map option) =>
                            option['medicine_name'].toString(),
                        onSelected: (Map selection) =>
                            _fillExistingData(selection),
                        optionsViewBuilder: (context, onSelected, options) {
                          return Align(
                            alignment: Alignment.topLeft,
                            child: Material(
                              elevation: 8,
                              borderRadius: BorderRadius.circular(16),
                              color: Colors.white,
                              child: ConstrainedBox(
                                constraints: BoxConstraints(
                                  maxHeight: 240,
                                  maxWidth:
                                      MediaQuery.of(context).size.width - 68,
                                ),
                                child: ListView.separated(
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 6,
                                  ),
                                  shrinkWrap: true,
                                  itemCount: options.length,
                                  separatorBuilder: (_, _) => Divider(
                                    height: 1,
                                    color: Colors.grey.shade100,
                                  ),
                                  itemBuilder: (context, index) {
                                    final Map option = options.elementAt(index);
                                    return ListTile(
                                      dense: true,
                                      leading: CircleAvatar(
                                        radius: 16,
                                        backgroundColor: const Color(
                                          0xFF0D9488,
                                        ).withValues(alpha: 0.1),
                                        child: const Icon(
                                          Icons.medication_rounded,
                                          size: 16,
                                          color: Color(0xFF0D9488),
                                        ),
                                      ),
                                      title: Text(
                                        option['medicine_name'].toString(),
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w700,
                                          fontSize: 14,
                                        ),
                                      ),
                                      subtitle: Text(
                                        'Batch: ${option['batch_no'] ?? '-'}  •  MRP: ₹${option['mrp'] ?? '0'}',
                                        style: TextStyle(
                                          fontSize: 12,
                                          color: Colors.grey.shade600,
                                        ),
                                      ),
                                      onTap: () => onSelected(option),
                                    );
                                  },
                                ),
                              ),
                            ),
                          );
                        },
                        fieldViewBuilder:
                            (context, controller, focusNode, onFieldSubmitted) {
                          nameController = controller;
                          return TextField(
                            controller: controller,
                            focusNode: focusNode,
                            decoration: _modernInputDecoration(
                              label: 'Medicine Name *',
                              hint: 'Type to search or add new',
                              prefixIcon: Icons.search_rounded,
                            ),
                          );
                        },
                      ),
                    ],
                  ),

                  // 3. Stock & Pricing Card
                  _buildSectionCard(
                    title: 'Stock & Pricing',
                    icon: Icons.currency_rupee_rounded,
                    accentColor: const Color(0xFF2563EB),
                    delayMs: 160,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: TextField(
                              controller: qtyController,
                              keyboardType:
                                  const TextInputType.numberWithOptions(
                                    decimal: true,
                                  ),
                              decoration: _modernInputDecoration(
                                label: 'Quantity *',
                                hint: 'Packs/Strips',
                                prefixIcon: Icons.inventory_2_rounded,
                                iconColor: const Color(0xFF2563EB),
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: TextField(
                              controller: mrpController,
                              keyboardType:
                                  const TextInputType.numberWithOptions(
                                    decimal: true,
                                  ),
                              decoration: _modernInputDecoration(
                                label: 'MRP / Pack *',
                                hint: '₹0.00',
                                prefixIcon: Icons.currency_rupee_rounded,
                                iconColor: const Color(0xFF059669),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      TextField(
                        controller: tabsPerPackController,
                        keyboardType: TextInputType.number,
                        decoration: _modernInputDecoration(
                          label: 'Tablets per Pack / Strip',
                          hint: 'Default: 1',
                          prefixIcon: Icons.medication_rounded,
                          iconColor: const Color(0xFFEA580C),
                          fillColor: const Color(0xFFFFF7ED),
                        ),
                      ),
                    ],
                  ),

                  // 4. Batch & Expiry Card
                  _buildSectionCard(
                    title: 'Batch & Expiry',
                    icon: Icons.event_available_rounded,
                    accentColor: const Color(0xFF7C3AED),
                    delayMs: 240,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: TextField(
                              controller: batchController,
                              decoration: _modernInputDecoration(
                                label: 'Batch No.',
                                hint: 'e.g. B1204',
                                prefixIcon: Icons.tag_rounded,
                                iconColor: const Color(0xFF7C3AED),
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: TextField(
                              controller: expiryController,
                              decoration: _modernInputDecoration(
                                label: 'Expiry Date',
                                hint: 'MM/YYYY',
                                prefixIcon: Icons.calendar_month_rounded,
                                iconColor: const Color(0xFF7C3AED),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),

          // Sticky Bottom Bar
          Container(
            padding: const EdgeInsets.fromLTRB(18, 12, 18, 18),
            decoration: BoxDecoration(
              color: Colors.white,
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.08),
                  blurRadius: 16,
                  offset: const Offset(0, -4),
                ),
              ],
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(22),
              ),
            ),
            child: SafeArea(
              top: false,
              child: Row(
                children: [
                  Expanded(
                    flex: 4,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          'STOCK VALUE',
                          style: TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.8,
                            color: Colors.grey.shade500,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '₹${_liveTotalValue.toStringAsFixed(2)}',
                          style: const TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.w900,
                            color: Color(0xFF0F172A),
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    flex: 6,
                    child: _AnimatedPressCard(
                      onTap: isLoading ? () {} : saveMedicine,
                      child: Container(
                        height: 52,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(16),
                          gradient: LinearGradient(
                            colors: isLoading
                                ? [Colors.grey.shade400, Colors.grey.shade500]
                                : [
                                    const Color(0xFF0F766E),
                                    const Color(0xFF0D9488),
                                  ],
                          ),
                          boxShadow: [
                            if (!isLoading)
                              BoxShadow(
                                color: const Color(0xFF0D9488).withValues(alpha: 0.35),
                                blurRadius: 12,
                                offset: const Offset(0, 5),
                              ),
                          ],
                        ),
                        child: Center(
                          child: isLoading
                              ? const SizedBox(
                                  width: 22,
                                  height: 22,
                                  child: CircularProgressIndicator(
                                    color: Colors.white,
                                    strokeWidth: 2.5,
                                  ),
                                )
                              : const Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Icon(
                                      Icons.save_rounded,
                                      color: Colors.white,
                                      size: 20,
                                    ),
                                    SizedBox(width: 8),
                                    Text(
                                      'Save Stock',
                                      style: TextStyle(
                                        color: Colors.white,
                                        fontSize: 16,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                  ],
                                ),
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
        scale: _isPressed ? 0.97 : 1.0,
        duration: const Duration(milliseconds: 110),
        curve: Curves.easeOut,
        child: widget.child,
      ),
    );
  }
}
