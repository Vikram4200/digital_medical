import 'dart:typed_data';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

class PdfGenerator {
  static double _toDouble(dynamic val) {
    if (val == null) return 0.0;
    if (val is num) return val.toDouble();
    return double.tryParse(val.toString()) ?? 0.0;
  }

  static int _toInt(dynamic val) {
    if (val == null) return 0;
    if (val is num) return val.toInt();
    return int.tryParse(val.toString()) ?? _toDouble(val).toInt();
  }

  static Future<Uint8List> generateInvoice({
    required String invoiceNo,
    required String shopName,
    required String customerName,
    required String customerMobile,
    required List cartItems,
    required double totalAmount, // Subtotal
    required double discountAmount, // Discount in Rs
  }) async {
    final pdf = pw.Document();

    final double grandTotal =
        (totalAmount - discountAmount).clamp(0.0, double.infinity);
    final DateTime now = DateTime.now();
    final String formattedDate =
        '${now.day.toString().padLeft(2, '0')}-${now.month.toString().padLeft(2, '0')}-${now.year}';
    final String formattedTime =
        '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}';

    // Brand Colors (Matching App Theme)
    const PdfColor primaryTeal = PdfColor.fromInt(0xFF0F766E);
    const PdfColor lightTealBg = PdfColor.fromInt(0xFFF0FDFA);
    const PdfColor slateDark = PdfColor.fromInt(0xFF0F172A);
    const PdfColor slateMuted = PdfColor.fromInt(0xFF64748B);
    const PdfColor borderGrey = PdfColor.fromInt(0xFFE2E8F0);
    const PdfColor zebraRow = PdfColor.fromInt(0xFFF8FAFC);
    const PdfColor savingsGreen = PdfColor.fromInt(0xFF059669);

    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(28),
        footer: (pw.Context context) {
          return pw.Container(
            margin: const pw.EdgeInsets.only(top: 12),
            padding: const pw.EdgeInsets.only(top: 8),
            decoration: const pw.BoxDecoration(
              border: pw.Border(
                top: pw.BorderSide(color: borderGrey, width: 1),
              ),
            ),
            child: pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                pw.Text(
                  'Computer Generated Invoice  •  Thank you for your visit!',
                  style: const pw.TextStyle(fontSize: 9.5, color: slateMuted),
                ),
                pw.Text(
                  'Page ${context.pageNumber} of ${context.pagesCount}',
                  style: const pw.TextStyle(fontSize: 9.5, color: slateMuted),
                ),
              ],
            ),
          );
        },
        build: (pw.Context context) {
          return [
            // 1. Header Banner
            pw.Container(
              padding: const pw.EdgeInsets.symmetric(
                horizontal: 20,
                vertical: 18,
              ),
              decoration: const pw.BoxDecoration(
                color: primaryTeal,
                borderRadius: pw.BorderRadius.all(pw.Radius.circular(10)),
              ),
              child: pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                crossAxisAlignment: pw.CrossAxisAlignment.center,
                children: [
                  pw.Expanded(
                    child: pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.start,
                      children: [
                        pw.Text(
                          shopName.toUpperCase(),
                          style: pw.TextStyle(
                            fontSize: 22,
                            fontWeight: pw.FontWeight.bold,
                            color: PdfColors.white,
                            letterSpacing: 0.6,
                          ),
                        ),
                        pw.SizedBox(height: 4),
                        pw.Text(
                          'Pharmacy & Medical Store',
                          style: const pw.TextStyle(
                            fontSize: 11,
                            color: PdfColor.fromInt(0xFFCCFBF1),
                          ),
                        ),
                      ],
                    ),
                  ),
                  pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.end,
                    children: [
                      pw.Container(
                        padding: const pw.EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        decoration: const pw.BoxDecoration(
                          color: PdfColors.white,
                          borderRadius: pw.BorderRadius.all(
                            pw.Radius.circular(4),
                          ),
                        ),
                        child: pw.Text(
                          'TAX INVOICE',
                          style: pw.TextStyle(
                            fontSize: 10,
                            fontWeight: pw.FontWeight.bold,
                            color: primaryTeal,
                            letterSpacing: 0.8,
                          ),
                        ),
                      ),
                      pw.SizedBox(height: 6),
                      pw.Text(
                        '#$invoiceNo',
                        style: pw.TextStyle(
                          fontSize: 11.5,
                          fontWeight: pw.FontWeight.bold,
                          color: PdfColors.white,
                        ),
                      ),
                      pw.Text(
                        '$formattedDate  |  $formattedTime',
                        style: const pw.TextStyle(
                          fontSize: 9.5,
                          color: PdfColor.fromInt(0xFFCCFBF1),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),

            pw.SizedBox(height: 18),

            // 2. Customer Details & Bill Meta Box
            pw.Row(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                // Left: Billed To
                pw.Expanded(
                  flex: 3,
                  child: pw.Container(
                    padding: const pw.EdgeInsets.all(12),
                    decoration: pw.BoxDecoration(
                      color: zebraRow,
                      border: pw.Border.all(color: borderGrey),
                      borderRadius: const pw.BorderRadius.all(
                        pw.Radius.circular(8),
                      ),
                    ),
                    child: pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.start,
                      children: [
                        pw.Text(
                          'BILLED TO',
                          style: pw.TextStyle(
                            fontSize: 9,
                            fontWeight: pw.FontWeight.bold,
                            color: slateMuted,
                            letterSpacing: 0.8,
                          ),
                        ),
                        pw.SizedBox(height: 5),
                        pw.Text(
                          customerName.trim().isEmpty
                              ? 'Walk-in Customer'
                              : customerName.trim(),
                          style: pw.TextStyle(
                            fontSize: 13,
                            fontWeight: pw.FontWeight.bold,
                            color: slateDark,
                          ),
                        ),
                        if (customerMobile.trim().isNotEmpty) ...[
                          pw.SizedBox(height: 3),
                          pw.Text(
                            'Mobile: ${customerMobile.trim()}',
                            style: const pw.TextStyle(
                              fontSize: 11,
                              color: slateMuted,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
                pw.SizedBox(width: 12),
                // Right: Summary Meta
                pw.Expanded(
                  flex: 2,
                  child: pw.Container(
                    padding: const pw.EdgeInsets.all(12),
                    decoration: pw.BoxDecoration(
                      color: lightTealBg,
                      border: pw.Border.all(
                        color: const PdfColor.fromInt(0xFF99F6E4),
                      ),
                      borderRadius: const pw.BorderRadius.all(
                        pw.Radius.circular(8),
                      ),
                    ),
                    child: pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.start,
                      children: [
                        pw.Text(
                          'INVOICE SUMMARY',
                          style: pw.TextStyle(
                            fontSize: 9,
                            fontWeight: pw.FontWeight.bold,
                            color: primaryTeal,
                            letterSpacing: 0.8,
                          ),
                        ),
                        pw.SizedBox(height: 5),
                        pw.Row(
                          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                          children: [
                            pw.Text(
                              'Total Items:',
                              style: const pw.TextStyle(
                                fontSize: 10.5,
                                color: slateMuted,
                              ),
                            ),
                            pw.Text(
                              '${cartItems.length}',
                              style: pw.TextStyle(
                                fontSize: 11,
                                fontWeight: pw.FontWeight.bold,
                                color: slateDark,
                              ),
                            ),
                          ],
                        ),
                        pw.SizedBox(height: 3),
                        pw.Row(
                          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                          children: [
                            pw.Text(
                              'Status:',
                              style: const pw.TextStyle(
                                fontSize: 10.5,
                                color: slateMuted,
                              ),
                            ),
                            pw.Text(
                              'PAID',
                              style: pw.TextStyle(
                                fontSize: 10.5,
                                fontWeight: pw.FontWeight.bold,
                                color: savingsGreen,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),

            pw.SizedBox(height: 20),

            // 3. Zebra-Striped Medicine Table
            pw.TableHelper.fromTextArray(
              headers: [
                'S.No',
                'Medicine Name',
                'Expiry',
                'Packs',
                'Tabs',
                'MRP (Rs)',
                'Total (Rs)',
              ],
              headerStyle: pw.TextStyle(
                fontWeight: pw.FontWeight.bold,
                color: PdfColors.white,
                fontSize: 10,
              ),
              headerDecoration: const pw.BoxDecoration(
                color: primaryTeal,
                borderRadius: pw.BorderRadius.vertical(
                  top: pw.Radius.circular(6),
                ),
              ),
              cellStyle: const pw.TextStyle(fontSize: 10, color: slateDark),
              oddRowDecoration: const pw.BoxDecoration(color: zebraRow),
              border: pw.TableBorder.symmetric(
                inside: const pw.BorderSide(color: borderGrey, width: 0.5),
                outside: const pw.BorderSide(color: borderGrey, width: 0.8),
              ),
              cellPadding: const pw.EdgeInsets.symmetric(
                horizontal: 8,
                vertical: 7,
              ),
              columnWidths: {
                0: const pw.FlexColumnWidth(0.7),
                1: const pw.FlexColumnWidth(3.0),
                2: const pw.FlexColumnWidth(1.2),
                3: const pw.FlexColumnWidth(0.9),
                4: const pw.FlexColumnWidth(0.9),
                5: const pw.FlexColumnWidth(1.3),
                6: const pw.FlexColumnWidth(1.4),
              },
              cellAlignments: {
                0: pw.Alignment.center,
                1: pw.Alignment.centerLeft,
                2: pw.Alignment.center,
                3: pw.Alignment.center,
                4: pw.Alignment.center,
                5: pw.Alignment.centerRight,
                6: pw.Alignment.centerRight,
              },
              data: List<List<dynamic>>.generate(cartItems.length, (index) {
                final rawItem = cartItems[index];
                final Map<String, dynamic> item = rawItem is Map
                    ? Map<String, dynamic>.from(rawItem)
                    : <String, dynamic>{};

                final int packs = _toInt(item['packs']);
                final int tabs = _toInt(item['tabs']);
                final double mrp = _toDouble(item['mrp']);
                final double qty = _toDouble(item['sell_quantity']);
                final double itemTotal = qty * mrp;
                final String expDate = item['expiry_date']?.toString() ?? '-';

                return [
                  (index + 1).toString(),
                  item['medicine_name']?.toString() ?? 'Unknown',
                  expDate,
                  packs.toString(),
                  tabs.toString(),
                  mrp.toStringAsFixed(2),
                  itemTotal.toStringAsFixed(2),
                ];
              }),
            ),

            pw.SizedBox(height: 18),

            // 4. Right-Aligned Totals & Savings Card
            pw.Align(
              alignment: pw.Alignment.centerRight,
              child: pw.Container(
                width: 240,
                padding: const pw.EdgeInsets.all(14),
                decoration: pw.BoxDecoration(
                  color: zebraRow,
                  border: pw.Border.all(color: borderGrey),
                  borderRadius: const pw.BorderRadius.all(
                    pw.Radius.circular(10),
                  ),
                ),
                child: pw.Column(
                  children: [
                    pw.Row(
                      mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                      children: [
                        pw.Text(
                          'Subtotal',
                          style: const pw.TextStyle(
                            fontSize: 11,
                            color: slateMuted,
                          ),
                        ),
                        pw.Text(
                          'Rs. ${totalAmount.toStringAsFixed(2)}',
                          style: pw.TextStyle(
                            fontSize: 11.5,
                            fontWeight: pw.FontWeight.bold,
                            color: slateDark,
                          ),
                        ),
                      ],
                    ),
                    if (discountAmount > 0) ...[
                      pw.SizedBox(height: 6),
                      pw.Row(
                        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                        children: [
                          pw.Text(
                            'Discount / Saved',
                            style: const pw.TextStyle(
                              fontSize: 11,
                              color: savingsGreen,
                            ),
                          ),
                          pw.Text(
                            '- Rs. ${discountAmount.toStringAsFixed(2)}',
                            style: pw.TextStyle(
                              fontSize: 11.5,
                              fontWeight: pw.FontWeight.bold,
                              color: savingsGreen,
                            ),
                          ),
                        ],
                      ),
                    ],
                    pw.SizedBox(height: 10),
                    pw.Container(
                      padding: const pw.EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 8,
                      ),
                      decoration: const pw.BoxDecoration(
                        color: primaryTeal,
                        borderRadius: pw.BorderRadius.all(
                          pw.Radius.circular(6),
                        ),
                      ),
                      child: pw.Row(
                        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                        children: [
                          pw.Text(
                            'GRAND TOTAL',
                            style: pw.TextStyle(
                              fontSize: 11,
                              fontWeight: pw.FontWeight.bold,
                              color: PdfColors.white,
                            ),
                          ),
                          pw.Text(
                            'Rs. ${grandTotal.toStringAsFixed(2)}',
                            style: pw.TextStyle(
                              fontSize: 14,
                              fontWeight: pw.FontWeight.bold,
                              color: PdfColors.white,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),

            pw.SizedBox(height: 28),

            // 5. Warm Closing Message
            pw.Center(
              child: pw.Column(
                children: [
                  pw.Text(
                    'Thank you for your visit!',
                    style: pw.TextStyle(
                      fontSize: 12,
                      fontWeight: pw.FontWeight.bold,
                      color: primaryTeal,
                    ),
                  ),
                  pw.SizedBox(height: 3),
                  pw.Text(
                    'Get well soon.',
                    style: const pw.TextStyle(
                      fontSize: 10.5,
                      color: slateMuted,
                    ),
                  ),
                ],
              ),
            ),
          ];
        },
      ),
    );

    return pdf.save();
  }
}
