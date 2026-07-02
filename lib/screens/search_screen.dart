import 'dart:async';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../mock_db.dart';
import '../widgets/no_keyboard_editable_text.dart';
import '../zebra_channel_manager.dart';
import 'dashboard_screen.dart';

class SearchScreen extends StatefulWidget {
  const SearchScreen({super.key});

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> with SingleTickerProviderStateMixin {
  // Hidden Scanner Fields using NoKeyboardEditableText to block virtual keyboard completely
  final TextEditingController _scanController = TextEditingController();
  final FocusNode _scanFocusNode = FocusNode();

  // Manual Backup Fields
  final TextEditingController _manualController = TextEditingController();
  final FocusNode _manualFocusNode = FocusNode();

  String? _errorMessage;
  bool _showManualInput = false;
  Timer? _scanDebounceTimer;

  late AnimationController _pulseController;
  late Animation<double> _pulseScaleAnimation;
  late Animation<double> _pulseOpacityAnimation;

  @override
  void initState() {
    super.initState();
    ZebraChannelManager.addListener(_processScan);
    
    // Focus the scan text field immediately to receive Zebra reader wedge input
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _scanFocusNode.requestFocus();
      }
    });

    // Scanner animation
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 2),
    )..repeat();

    _pulseScaleAnimation = Tween<double>(begin: 1.0, end: 1.6).animate(
      CurvedAnimation(parent: _pulseController, curve: Curves.easeOut),
    );

    _pulseOpacityAnimation = Tween<double>(begin: 0.6, end: 0.0).animate(
      CurvedAnimation(parent: _pulseController, curve: Curves.easeOut),
    );
  }

  @override
  void dispose() {
    ZebraChannelManager.removeListener(_processScan);
    _scanController.dispose();
    _scanFocusNode.dispose();
    _manualController.dispose();
    _manualFocusNode.dispose();
    _scanDebounceTimer?.cancel();
    _pulseController.dispose();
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

    _scanController.clear(); // Reset hidden text field for subsequent scans

    // Try finding the Folio containing this product MSPN
    final folio = MockDatabase.findFolioByProductMspn(query);

    if (folio != null) {
      setState(() {
        _errorMessage = null;
      });
      _navigateToDashboard(folio);
    } else {
      // Try to check if the value itself is a Folio ID (in case they scan a folio header barcode)
      final folioById = MockDatabase.findFolioById(query);
      if (folioById != null) {
        setState(() {
          _errorMessage = null;
        });
        _navigateToDashboard(folioById);
        return;
      }

      setState(() {
        _errorMessage = 'Código "$query" no registrado en ningún Folio';
      });
      
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Código no encontrado: $query',
            style: GoogleFonts.inter(fontWeight: FontWeight.bold, color: Colors.white),
          ),
          backgroundColor: const Color(0xFFFF3B30),
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 3),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
        ),
      );
    }
  }

  void _submitManualQuery() {
    final query = _manualController.text.trim();
    if (query.isEmpty) {
      setState(() {
        _errorMessage = 'Por favor, ingrese un código o folio';
      });
      return;
    }

    var folio = MockDatabase.findFolioByProductMspn(query);
    folio ??= MockDatabase.findFolioById(query);

    if (folio != null) {
      setState(() {
        _errorMessage = null;
        _manualController.clear();
        _showManualInput = false;
      });
      _navigateToDashboard(folio);
    } else {
      setState(() {
        _errorMessage = 'No se encontró Folio o Producto con "$query"';
      });
    }
  }

  void _navigateToDashboard(Folio folio) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (context) => DashboardScreen(folio: folio),
      ),
    ).then((_) {
      if (mounted) {
        setState(() {
          _showManualInput = false;
        });
        // Refocus the scan target when returning from dashboard
        _scanFocusNode.requestFocus();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF2F2F7), // Apple System Gray 6
      body: SafeArea(
        child: Center(
          child: Stack(
            children: [
              // 1. Hidden Custom Input Field that captures all Zebra keystrokes safely inside layout viewport.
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
              Center(
                child: SingleChildScrollView(
                  physics: const BouncingScrollPhysics(),
                  padding: const EdgeInsets.symmetric(horizontal: 24.0),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // Logo & Brand Header
                      Center(
                        child: Image.asset(
                          'icon.png',
                          width: 90,
                          height: 90,
                          fit: BoxFit.contain,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        'MULTILLANTAS NIETO',
                        textAlign: TextAlign.center,
                        style: GoogleFonts.inter(
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          color: const Color(0xFF8E8E93),
                          letterSpacing: 1.5,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Control de Existencias',
                        textAlign: TextAlign.center,
                        style: GoogleFonts.inter(
                          fontSize: 26,
                          fontWeight: FontWeight.bold,
                          color: Colors.black,
                        ),
                      ),
                      const SizedBox(height: 32),

                      // Main Scan Prompt Card
                      Container(
                        padding: const EdgeInsets.all(24),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(16),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withOpacity(0.03),
                              blurRadius: 15,
                              offset: const Offset(0, 6),
                            ),
                          ],
                          border: Border.all(
                            color: const Color(0xFFE5E5EA),
                            width: 0.8,
                          ),
                        ),
                        child: Column(
                          children: [
                            // Active status tag
                            Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Container(
                                  width: 8,
                                  height: 8,
                                  decoration: const BoxDecoration(
                                    color: Color(0xFF34C759),
                                    shape: BoxShape.circle,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  _showManualInput ? 'Entrada Manual Activa' : 'Lector Zebra TC21 Activo',
                                  style: GoogleFonts.inter(
                                    fontSize: 12,
                                    fontWeight: FontWeight.bold,
                                    color: _showManualInput ? const Color(0xFF8E8E93) : const Color(0xFF34C759),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 24),

                            // Pulse Radar Animation
                            SizedBox(
                              height: 120,
                              width: 120,
                              child: Stack(
                                alignment: Alignment.center,
                                children: [
                                  AnimatedBuilder(
                                    animation: _pulseController,
                                    builder: (context, child) {
                                      return Opacity(
                                        opacity: _showManualInput ? 0.2 : _pulseOpacityAnimation.value,
                                        child: Transform.scale(
                                          scale: _showManualInput ? 1.0 : _pulseScaleAnimation.value,
                                          child: Container(
                                            width: 80,
                                            height: 80,
                                            decoration: BoxDecoration(
                                              shape: BoxShape.circle,
                                              color: const Color(0xFF007AFF).withOpacity(0.15),
                                              border: Border.all(
                                                color: const Color(0xFF007AFF),
                                                width: 1.5,
                                              ),
                                            ),
                                          ),
                                        ),
                                      );
                                    },
                                  ),
                                  Container(
                                    width: 72,
                                    height: 72,
                                    decoration: BoxDecoration(
                                      color: const Color(0xFF007AFF).withOpacity(0.08),
                                      shape: BoxShape.circle,
                                    ),
                                    child: const Icon(
                                      Icons.view_week_rounded,
                                      color: Color(0xFF007AFF),
                                      size: 36,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 20),

                            Text(
                              _showManualInput ? 'Escribir Código' : 'Listo para Escanear',
                              style: GoogleFonts.inter(
                                fontSize: 18,
                                fontWeight: FontWeight.bold,
                                color: Colors.black,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              _showManualInput
                                  ? 'Ingrese la referencia o código MSPN mediante el teclado táctil.'
                                  : 'Presione el botón amarillo de su dispositivo Zebra y apunte al código del producto.',
                              textAlign: TextAlign.center,
                              style: GoogleFonts.inter(
                                fontSize: 13,
                                color: const Color(0xFF8E8E93),
                                height: 1.4,
                              ),
                            ),

                            if (_errorMessage != null) ...[
                              const SizedBox(height: 20),
                              Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFFFE5E5),
                                    borderRadius: BorderRadius.circular(10),
                                    border: Border.all(
                                      color: const Color(0xFFFFB3B3),
                                      width: 0.8,
                                    ),
                                  ),
                                  child: Row(
                                    children: [
                                      const Icon(
                                        Icons.error,
                                        color: Color(0xFFFF3B30),
                                        size: 18,
                                      ),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: Text(
                                          _errorMessage!,
                                          style: GoogleFonts.inter(
                                            color: const Color(0xFFFF3B30),
                                            fontSize: 12,
                                            fontWeight: FontWeight.bold,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],

                              const SizedBox(height: 16),
                              const Divider(color: Color(0xFFF2F2F7), height: 1),
                              const SizedBox(height: 12),

                              TextButton.icon(
                                onPressed: () {
                                  setState(() {
                                    _showManualInput = !_showManualInput;
                                  });
                                  if (_showManualInput) {
                                    _manualFocusNode.requestFocus();
                                  } else {
                                    _scanFocusNode.requestFocus();
                                  }
                                },
                                icon: Icon(
                                  _showManualInput ? Icons.view_week_rounded : Icons.keyboard_rounded,
                                  size: 16,
                                  color: const Color(0xFF8E8E93),
                                ),
                                label: Text(
                                  _showManualInput ? 'Regresar a escáner' : 'Ingresar código manual',
                                  style: GoogleFonts.inter(
                                    color: const Color(0xFF007AFF),
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),

                              if (_showManualInput) ...[
                                const SizedBox(height: 12),
                                TextField(
                                  controller: _manualController,
                                  focusNode: _manualFocusNode,
                                  maxLength: 15,
                                  keyboardType: TextInputType.text,
                                  textCapitalization: TextCapitalization.characters,
                                  style: GoogleFonts.inter(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w600,
                                    color: Colors.black,
                                  ),
                                  decoration: InputDecoration(
                                    hintText: 'Ej. 7501055310014 o 98000',
                                    hintStyle: GoogleFonts.inter(
                                      color: const Color(0xFFC7C7CC),
                                    ),
                                    counterText: '',
                                    contentPadding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                      vertical: 12,
                                    ),
                                    filled: true,
                                    fillColor: const Color(0xFFF2F2F7),
                                    enabledBorder: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(10),
                                      borderSide: const BorderSide(
                                        color: Color(0xFFE5E5EA),
                                        width: 0.8,
                                      ),
                                    ),
                                    focusedBorder: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(10),
                                      borderSide: const BorderSide(
                                        color: Color(0xFF007AFF),
                                        width: 1.5,
                                      ),
                                    ),
                                  ),
                                  onSubmitted: (_) => _submitManualQuery(),
                                ),
                                const SizedBox(height: 12),
                                ElevatedButton(
                                  onPressed: _submitManualQuery,
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: const Color(0xFF007AFF),
                                    foregroundColor: Colors.white,
                                    padding: const EdgeInsets.symmetric(vertical: 12),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                    elevation: 0,
                                  ),
                                  child: Text(
                                    'Buscar Referencia / Producto',
                                    style: GoogleFonts.inter(
                                      fontSize: 13,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),

                        // Demo hints
                        const SizedBox(height: 24),
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: Colors.white.withOpacity(0.5),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: const Color(0xFFE5E5EA), width: 0.5),
                          ),
                          child: Column(
                            children: [
                              Text(
                                'Demos/Folios disponibles para prueba:',
                                style: GoogleFonts.inter(
                                  fontSize: 10,
                                  color: const Color(0xFF8E8E93),
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                'Folios directos: "98000" o "999"\nCódigos de barras: "123456789012" o "7501055310014"',
                                textAlign: TextAlign.center,
                                style: GoogleFonts.inter(
                                  fontSize: 10,
                                  color: const Color(0xFF8E8E93),
                                  height: 1.3,
                                ),
                              ),
                            ],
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
      );
  }
}
