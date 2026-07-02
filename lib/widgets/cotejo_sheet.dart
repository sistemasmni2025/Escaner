import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import '../mock_db.dart';
import '../widgets/no_keyboard_editable_text.dart';
import '../zebra_channel_manager.dart';

class CotejoSheet extends StatefulWidget {
  final FolioItem folioItem;
  final int physicalCount;
  final VoidCallback onSave;

  const CotejoSheet({
    super.key,
    required this.folioItem,
    required this.physicalCount,
    required this.onSave,
  });

  @override
  State<CotejoSheet> createState() => _CotejoSheetState();
}

class _CotejoSheetState extends State<CotejoSheet> {
  late int _physicalCount;

  // Hidden Scanner Fields
  final TextEditingController _scanController = TextEditingController();
  final FocusNode _scanFocusNode = FocusNode();
  Timer? _scanDebounceTimer;

  @override
  void initState() {
    super.initState();
    _physicalCount = widget.physicalCount;
    ZebraChannelManager.addListener(_onScanReceived);

    // Focus scanner field so Wedge characters are dispatched to this route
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
    ZebraChannelManager.removeListener(_onScanReceived);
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
        _onScanReceived(value);
        _scanController.clear();
      });
    }
  }

  void _handleScanInputSubmitted(String value) {
    _scanDebounceTimer?.cancel();
    _onScanReceived(value);
    _scanController.clear();
  }

  void _onScanReceived(String barcode) {
    final query = barcode.trim();
    if (query.isEmpty) return;

    if (query == widget.folioItem.mspn.trim()) {
      setState(() {
        _physicalCount++;
      });
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'El código escaneado ($query) no coincide con este producto.',
            style: GoogleFonts.inter(
              fontWeight: FontWeight.bold,
              color: Colors.white,
            ),
          ),
          backgroundColor: const Color(0xFFFF3B30), // iOS System Red
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 2),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final difference = _physicalCount - widget.folioItem.theoreticalQty;

    // Define colors and styles based on the status (System iOS colors)
    Color statusColor;
    String statusText;
    IconData statusIcon;
    Color statusBgColor;

    if (difference == 0) {
      statusColor = const Color(0xFF34C759); // iOS System Green
      statusBgColor = const Color(0xFFE4F9E9); // Very light green tint
      statusText = 'Inventario Cuadrado';
      statusIcon = Icons.check_circle_outline;
    } else if (difference < 0) {
      statusColor = const Color(0xFFFF9500); // iOS System Orange
      statusBgColor = const Color(0xFFFFF2E0); // Very light orange tint
      statusText = 'Faltante: ${difference.abs()} u';
      statusIcon = Icons.warning_amber_rounded;
    } else {
      statusColor = const Color(0xFF007AFF); // iOS System Blue
      statusBgColor = const Color(0xFFE5F1FF); // Very light blue tint
      statusText = 'Excedente: +$difference u';
      statusIcon = Icons.add_circle_outline_rounded;
    }

    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(14)), // Apple style modal radius
      ),
      padding: EdgeInsets.only(
        top: 12,
        left: 20,
        right: 20,
        bottom: MediaQuery.of(context).viewInsets.bottom + 24,
      ),
      child: Stack(
        children: [
          // Hidden TextField for keyboard wedge support inside modal sheet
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
          Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Drag handle
              Center(
                child: Container(
                  width: 36,
                  height: 5,
                  decoration: BoxDecoration(
                    color: const Color(0xFFE5E5EA), // Apple light gray separator
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
              ),
              const SizedBox(height: 20),

              // Product Header Card
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: const Color(0xFFF2F2F7), // Apple System Gray 6
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: const Color(0xFFE5E5EA), width: 0.5),
                ),
                child: Row(
                  children: [
                    // Icon
                    Container(
                      width: 36,
                      height: 36,
                      decoration: const BoxDecoration(
                        color: Colors.white,
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.inventory_2_outlined,
                        color: Color(0xFF8E8E93),
                        size: 18,
                      ),
                    ),
                    const SizedBox(width: 12),
                    
                    // Product Details
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            widget.folioItem.description,
                            style: GoogleFonts.inter(
                              fontSize: 14,
                              fontWeight: FontWeight.bold,
                              color: Colors.black,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'MSPN: ${widget.folioItem.mspn}',
                            style: GoogleFonts.inter(
                              fontSize: 11,
                              color: const Color(0xFF8E8E93),
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),

              // Quantities Match Grid
              Container(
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
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 14.0),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Text(
                                'TEÓRICO',
                                style: GoogleFonts.inter(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w800,
                                  color: const Color(0xFF8E8E93),
                                  letterSpacing: 0.5,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                crossAxisAlignment: CrossAxisAlignment.baseline,
                                textBaseline: TextBaseline.alphabetic,
                                children: [
                                  Text(
                                    '${widget.folioItem.theoreticalQty}',
                                    style: GoogleFonts.inter(
                                      fontSize: 24,
                                      fontWeight: FontWeight.w800,
                                      color: const Color(0xFF3A3A3C),
                                    ),
                                  ),
                                  const SizedBox(width: 2),
                                  Text(
                                    'uds',
                                    style: GoogleFonts.inter(
                                      fontSize: 11,
                                      color: const Color(0xFF8E8E93),
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                      
                      const VerticalDivider(
                        color: Color(0xFFE5E5EA),
                        thickness: 0.5,
                        width: 1,
                      ),

                      // Físico Col
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 14.0),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Text(
                                'FÍSICO',
                                style: GoogleFonts.inter(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w800,
                                  color: const Color(0xFF007AFF),
                                  letterSpacing: 0.5,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                crossAxisAlignment: CrossAxisAlignment.baseline,
                                textBaseline: TextBaseline.alphabetic,
                                children: [
                                  Text(
                                    '$_physicalCount',
                                    style: GoogleFonts.inter(
                                      fontSize: 24,
                                      fontWeight: FontWeight.w800,
                                      color: const Color(0xFF007AFF),
                                    ),
                                  ),
                                  const SizedBox(width: 2),
                                  Text(
                                    'uds',
                                    style: GoogleFonts.inter(
                                      fontSize: 11,
                                      color: const Color(0xFF8E8E93),
                                      fontWeight: FontWeight.w500,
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
                ),
              ),
              const SizedBox(height: 16),

              // Comparison status banner
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                decoration: BoxDecoration(
                  color: statusBgColor,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: statusColor.withOpacity(0.2), width: 0.5),
                ),
                child: Row(
                  children: [
                    Icon(statusIcon, color: statusColor, size: 18),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        statusText,
                        style: GoogleFonts.inter(
                          fontSize: 13,
                          fontWeight: FontWeight.bold,
                          color: statusColor,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),

              // Save Action Button
              ElevatedButton(
                onPressed: () {
                  widget.folioItem.physicalQty = _physicalCount;
                  widget.onSave();
                  Navigator.of(context).pop();
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF007AFF), // Apple Blue
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                  elevation: 0,
                ),
                child: Text(
                  'Guardar Conteo',
                  style: GoogleFonts.inter(
                    fontSize: 15,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
