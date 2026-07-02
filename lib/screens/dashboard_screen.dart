import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import '../mock_db.dart';
import '../widgets/cotejo_sheet.dart';
import '../widgets/no_keyboard_editable_text.dart';
import '../zebra_channel_manager.dart';

class DashboardScreen extends StatefulWidget {
  final Folio folio;

  const DashboardScreen({super.key, required this.folio});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  // Hidden Scanner Fields using NoKeyboardEditableText to block virtual keyboard completely
  final TextEditingController _scanController = TextEditingController();
  final FocusNode _scanFocusNode = FocusNode();
  Timer? _scanDebounceTimer;
  bool _isCotejoOpen = false;

  @override
  void initState() {
    super.initState();
    ZebraChannelManager.addListener(_handleBarcodeScan);
    
    // Auto-focus hidden scan field when dashboard loads
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _scanFocusNode.requestFocus();
      }
    });

    _scanFocusNode.addListener(_onScanFocusChange);
  }

  void _onScanFocusChange() {
    if (_scanFocusNode.hasFocus) {
      SystemChannels.textInput.invokeMethod('TextInput.hide');
    }
  }

  @override
  void dispose() {
    ZebraChannelManager.removeListener(_handleBarcodeScan);
    _scanFocusNode.removeListener(_onScanFocusChange);
    _scanController.dispose();
    _scanFocusNode.dispose();
    _scanDebounceTimer?.cancel();
    super.dispose();
  }

  void _handleScanInputChanged(String value) {
    _scanDebounceTimer?.cancel();
    if (value.isNotEmpty) {
      _scanDebounceTimer = Timer(const Duration(milliseconds: 150), () {
        _processScan(value);
      });
    }
  }

  void _handleScanInputSubmitted(String value) {
    _scanDebounceTimer?.cancel();
    _processScan(value);
  }

  void _processScan(String barcode) {
    final query = barcode.trim();
    if (query.isEmpty) return;
    _scanController.clear();
    _handleBarcodeScan(query);
  }

  void _onItemUpdated() {
    setState(() {});
  }

  void _handleBarcodeScan(String barcode) {
    final query = barcode.trim();
    if (query.isEmpty) return;

    if (_isCotejoOpen) {
      // Forward the scan event to the open CotejoSheet
      ZebraChannelManager.broadcastScan(query, exclude: _handleBarcodeScan);
      return;
    }

    try {
      final item = widget.folio.items.firstWhere(
        (i) => i.mspn.trim() == query,
      );
      
      // Found the item in this folio! Open CotejoSheet with count incremented by 1
      _openCotejoSheet(item, increment: true);
    } catch (_) {
      // Show warning SnackBar that scanned barcode is not in this Folio
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'El producto escaneado (MSPN: $query) no pertenece a esta referencia.',
            style: GoogleFonts.inter(
              fontWeight: FontWeight.bold,
              color: Colors.white,
            ),
          ),
          backgroundColor: const Color(0xFFFF3B30), // iOS System Red
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 3),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
        ),
      );
    }
  }

  void _openCotejoSheet(FolioItem item, {required bool increment}) {
    setState(() {
      _isCotejoOpen = true;
    });

    final initialCount = increment ? item.physicalQty + 1 : item.physicalQty;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => CotejoSheet(
        folioItem: item,
        physicalCount: initialCount,
        onSave: () {
          _onItemUpdated();
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                'Conteo guardado exitosamente.',
                style: GoogleFonts.inter(
                  fontWeight: FontWeight.bold,
                  color: Colors.white,
                ),
              ),
              backgroundColor: const Color(0xFF34C759), // iOS System Green
              behavior: SnackBarBehavior.floating,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
          );
        },
      ),
    ).then((_) {
      setState(() {
        _isCotejoOpen = false;
      });
      // Safely request scanner focus again when sheet modal is dismissed
      if (mounted) {
        _scanFocusNode.requestFocus();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    int totalTheoretical = 0;
    int totalPhysical = 0;

    for (var item in widget.folio.items) {
      totalTheoretical += item.theoreticalQty;
      totalPhysical += item.physicalQty;
    }

    final realPercentage = totalTheoretical == 0
        ? 0.0
        : (totalPhysical / totalTheoretical) * 100;

    return Scaffold(
      backgroundColor: const Color(0xFFF2F2F7), // Apple System Gray 6
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new, color: Color(0xFF007AFF), size: 20), // iOS style back arrow
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: Text(
          widget.folio.id,
          style: GoogleFonts.inter(
            color: Colors.black,
            fontWeight: FontWeight.w700,
            fontSize: 17,
          ),
        ),
        centerTitle: true,
        shape: const Border(
          bottom: BorderSide(
            color: Color(0xFFE5E5EA), // Apple thin separator
            width: 0.5,
          ),
        ),
      ),
      body: SafeArea(
        child: Stack(
          children: [
            // 1. Hidden Custom Input Field that captures all Zebra keystrokes safely inside layout bounds.
            // Utilizing NoKeyboardEditableText ensures virtual keyboard is blocked natively.
            Positioned(
              bottom: 0,
              right: 0,
              child: SizedBox(
                width: 1,
                height: 1,
                child: Opacity(
                  opacity: 0,
                  child: NoKeyboardEditableText(
                    focusNode: _scanFocusNode,
                    controller: _scanController,
                    autofocus: true,
                    showCursor: false,
                    keyboardType: TextInputType.text,
                    onChanged: _handleScanInputChanged,
                    onSubmitted: _handleScanInputSubmitted,
                    style: const TextStyle(color: Colors.transparent),
                    cursorColor: Colors.transparent,
                    backgroundCursorColor: Colors.transparent,
                  ),
                ),
              ),
            ),

            // 2. Visible UI
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Inset Grouped Header Card
                Container(
                  margin: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: const Color(0xFFE5E5EA), width: 0.5),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'REFERENCIA',
                        style: GoogleFonts.inter(
                          fontSize: 10,
                          fontWeight: FontWeight.w800,
                          color: const Color(0xFF8E8E93),
                          letterSpacing: 0.8,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        widget.folio.name,
                        style: GoogleFonts.inter(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: Colors.black,
                        ),
                      ),
                    ],
                  ),
                ),

                // Metrics Block
                Container(
                  margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: const Color(0xFFE5E5EA), width: 0.5),
                  ),
                  child: IntrinsicHeight(
                    child: Row(
                      children: [
                        // Teórico Col
                        Expanded(
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Text(
                                'TEÓRICO',
                                style: GoogleFonts.inter(
                                  fontSize: 9,
                                  fontWeight: FontWeight.w800,
                                  color: const Color(0xFF8E8E93),
                                  letterSpacing: 0.5,
                                ),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                '100%',
                                style: GoogleFonts.inter(
                                  fontSize: 24,
                                  fontWeight: FontWeight.w800,
                                  color: const Color(0xFF3A3A3C),
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                '$totalTheoretical uds en total',
                                style: GoogleFonts.inter(
                                  fontSize: 11,
                                  color: const Color(0xFF8E8E93),
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ],
                          ),
                        ),
                        
                        const VerticalDivider(
                          color: Color(0xFFE5E5EA),
                          thickness: 0.5,
                          width: 1,
                        ),

                        // Real Col
                        Expanded(
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Text(
                                'REAL',
                                style: GoogleFonts.inter(
                                  fontSize: 9,
                                  fontWeight: FontWeight.w800,
                                  color: const Color(0xFF007AFF),
                                  letterSpacing: 0.5,
                                ),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                '${realPercentage.toStringAsFixed(0)}%',
                                style: GoogleFonts.inter(
                                  fontSize: 24,
                                  fontWeight: FontWeight.w800,
                                  color: realPercentage == 100.0
                                      ? const Color(0xFF34C759)
                                      : const Color(0xFF007AFF),
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                '$totalPhysical de $totalTheoretical uds',
                                style: GoogleFonts.inter(
                                  fontSize: 11,
                                  color: const Color(0xFF8E8E93),
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 12),

                Padding(
                  padding: const EdgeInsets.only(left: 28.0, bottom: 6.0),
                  child: Text(
                    'PRODUCTOS EN ESTA REFERENCIA',
                    style: GoogleFonts.inter(
                      fontSize: 10,
                      fontWeight: FontWeight.w800,
                      color: const Color(0xFF8E8E93),
                      letterSpacing: 0.8,
                    ),
                  ),
                ),

                // Products List
                Expanded(
                  child: Container(
                    margin: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: const Color(0xFFE5E5EA), width: 0.5),
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(10),
                      child: ListView.builder(
                        physics: const BouncingScrollPhysics(),
                        itemCount: widget.folio.items.length,
                        itemBuilder: (context, index) {
                          final item = widget.folio.items[index];
                          final isMatched = item.physicalQty == item.theoreticalQty;

                          return Column(
                            children: [
                              Material(
                                color: Colors.transparent,
                                child: InkWell(
                                  onTap: () => _openCotejoSheet(item, increment: false),
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 15.0),
                                    child: Row(
                                      children: [
                                        // MSPN / Code
                                        Container(
                                          constraints: const BoxConstraints(minWidth: 72),
                                          child: Text(
                                            item.mspn,
                                            style: GoogleFonts.inter(
                                              fontSize: 13,
                                              fontWeight: FontWeight.w800,
                                              color: Colors.black,
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 8),

                                        // Description Column
                                        Expanded(
                                          child: Text(
                                            item.description,
                                            style: GoogleFonts.inter(
                                              fontSize: 13,
                                              fontWeight: FontWeight.w600,
                                              color: const Color(0xFF3A3A3C),
                                            ),
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ),
                                        const SizedBox(width: 12),

                                        // Quantity Pill Badge
                                        Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                          decoration: BoxDecoration(
                                            color: isMatched
                                                ? const Color(0xFFE4F9E9)
                                                : const Color(0xFFE5F1FF),
                                            borderRadius: BorderRadius.circular(6),
                                          ),
                                          child: Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Text(
                                                '${item.physicalQty}',
                                                style: GoogleFonts.inter(
                                                  fontSize: 12,
                                                  fontWeight: FontWeight.w800,
                                                  color: isMatched
                                                      ? const Color(0xFF34C759)
                                                      : const Color(0xFF007AFF),
                                                ),
                                              ),
                                              Text(
                                                ' / ${item.theoreticalQty}',
                                                style: GoogleFonts.inter(
                                                  fontSize: 10,
                                                  fontWeight: FontWeight.w700,
                                                  color: const Color(0xFF8E8E93),
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                        const SizedBox(width: 4),
                                        const Icon(
                                          Icons.arrow_forward_ios,
                                          color: Color(0xFFC7C7CC),
                                          size: 13,
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                              if (index < widget.folio.items.length - 1)
                                const Divider(
                                  color: Color(0xFFE5E5EA),
                                  height: 0.5,
                                  thickness: 0.5,
                                  indent: 16,
                                ),
                            ],
                          );
                        },
                      ),
                    ),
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
